package com.ledstudio.app.led_banner_studio

import android.app.Activity
import android.content.Intent
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.file.AtomicMoveNotSupportedException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max

/**
 * Hardware H.264/MP4 offscreen encoder and FileProvider share-sheet bridge
 * for `com.ledstudio.app/video_export`.
 */
class VideoExportHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private class ExportSession(
        val id: String,
        val width: Int,
        val height: Int,
        val fps: Int,
        val colorFormat: Int,
        val partFile: File,
        val finalFile: File,
        val codec: MediaCodec,
        val muxer: MediaMuxer,
    ) {
        val bufferInfo = MediaCodec.BufferInfo()
        val yuvScratch = ByteArray(width * height * 3 / 2)
        val cancelled = AtomicBoolean(false)
        var frameIndex: Long = 0L
        var trackIndex: Int = -1
        var muxerStarted: Boolean = false
        var resourcesReleased: Boolean = false
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val exportExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "led-video-export")
    }
    private val sessions = ConcurrentHashMap<String, ExportSession>()
    private val cancelledSessionIds = ConcurrentHashMap.newKeySet<String>()

    @Volatile
    private var isDisposed = false

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (isDisposed) {
            result.error("encoder_unavailable", "Video export handler was disposed.", null)
            return
        }
        when (call.method) {
            "beginSession" -> handleBeginSession(call, result)
            "appendRgbaFrame" -> handleAppendRgbaFrame(call, result)
            "finishSession" -> handleFinishSession(call, result)
            "cancelSession" -> handleCancelSession(call, result)
            "shareVideoFile" -> handleShareVideoFile(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleBeginSession(call: MethodCall, result: MethodChannel.Result) {
        val width = call.argument<Int>("width") ?: 0
        val height = call.argument<Int>("height") ?: 0
        val fps = call.argument<Int>("fps") ?: 0
        val outputFileName = call.argument<String>("outputFileName")?.trim().orEmpty()

        if (width <= 0 || height <= 0 || width % 2 != 0 || height % 2 != 0 ||
            fps <= 0 || outputFileName.isEmpty()
        ) {
            result.error(
                "encoder_unavailable",
                "Invalid beginSession arguments (width=$width, height=$height, fps=$fps).",
                null,
            )
            return
        }

        exportExecutor.execute {
            if (isDisposed) {
                postError(result, "encoder_unavailable", "Video export handler released.")
                return@execute
            }

            if (!hasSufficientStorage()) {
                postError(
                    result,
                    "storage_insufficient",
                    "Insufficient free disk space to start MP4 export.",
                )
                return@execute
            }

            val exportsDir = File(activity.applicationContext.cacheDir, EXPORTS_DIR_NAME)
            if (!exportsDir.exists() && !exportsDir.mkdirs()) {
                postError(result, "encoder_unavailable", "Failed to create export directory.")
                return@execute
            }
            pruneStaleExportFiles(exportsDir)

            val sanitizedName = sanitizeFileName(outputFileName)
            val partFile = File(exportsDir, "$sanitizedName.part")
            val finalFile = File(exportsDir, sanitizedName)
            if (partFile.exists()) {
                partFile.delete()
            }

            var codec: MediaCodec? = null
            var muxer: MediaMuxer? = null
            try {
                val createdCodec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
                codec = createdCodec
                val colorFormat = selectColorFormat(createdCodec)
                val bitrate = max(MIN_BITRATE_BPS, width * height * 3)
                val format = MediaFormat.createVideoFormat(
                    MediaFormat.MIMETYPE_VIDEO_AVC,
                    width,
                    height,
                ).apply {
                    setInteger(MediaFormat.KEY_COLOR_FORMAT, colorFormat)
                    setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
                    setInteger(MediaFormat.KEY_FRAME_RATE, fps)
                    setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, I_FRAME_INTERVAL_SEC)
                }
                createdCodec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                createdCodec.start()

                val createdMuxer = MediaMuxer(
                    partFile.absolutePath,
                    MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4,
                )
                muxer = createdMuxer

                val sessionId = UUID.randomUUID().toString()
                val session = ExportSession(
                    id = sessionId,
                    width = width,
                    height = height,
                    fps = fps,
                    colorFormat = colorFormat,
                    partFile = partFile,
                    finalFile = finalFile,
                    codec = createdCodec,
                    muxer = createdMuxer,
                )
                sessions[sessionId] = session
                postSuccess(result, sessionId)
            } catch (t: Throwable) {
                runCatching { codec?.stop() }
                runCatching { codec?.release() }
                runCatching { muxer?.release() }
                partFile.delete()
                postError(
                    result,
                    mapThrowableCode(t),
                    "Failed to start video export session: ${t.localizedMessage}",
                )
            }
        }
    }

    private fun handleAppendRgbaFrame(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        val rgbaBytes = call.argument<ByteArray>("rgbaBytes")
        if (sessionId == null || rgbaBytes == null) {
            result.error("encoder_unavailable", "Invalid appendRgbaFrame arguments.", null)
            return
        }

        val session = sessions[sessionId]
        if (session == null) {
            val code = if (cancelledSessionIds.contains(sessionId)) {
                "cancelled"
            } else {
                "encoder_unavailable"
            }
            result.error(code, "Export session is not active.", null)
            return
        }

        val expectedSize = session.width * session.height * 4
        if (rgbaBytes.size != expectedSize) {
            result.error(
                "encoder_unavailable",
                "RGBA buffer size mismatch: expected $expectedSize, got ${rgbaBytes.size}.",
                null,
            )
            return
        }

        exportExecutor.execute {
            if (isDisposed || session.cancelled.get()) {
                postError(result, "cancelled", "Export session was cancelled.")
                return@execute
            }

            try {
                val inputIndex = dequeueInputBufferWithDrain(session)
                if (inputIndex < 0) {
                    if (session.cancelled.get()) {
                        postError(result, "cancelled", "Export session was cancelled.")
                    } else {
                        postError(
                            result,
                            "encoder_unavailable",
                            "Video encoder timed out waiting for an input buffer.",
                        )
                    }
                    return@execute
                }

                val bytesWritten = fillInputBufferFromRgba(session, inputIndex, rgbaBytes)
                val ptsUs = session.frameIndex * 1_000_000L / session.fps
                session.codec.queueInputBuffer(inputIndex, 0, bytesWritten, ptsUs, 0)
                session.frameIndex++
                drainEncoder(session, endOfStream = false)
                postSuccess(result, null)
            } catch (t: Throwable) {
                if (session.cancelled.get()) {
                    postError(result, "cancelled", "Export session was cancelled.")
                } else {
                    postError(
                        result,
                        mapThrowableCode(t),
                        "Failed encoding video frame: ${t.localizedMessage}",
                    )
                }
            }
        }
    }

    private fun handleFinishSession(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        if (sessionId == null) {
            result.error("encoder_unavailable", "Missing sessionId.", null)
            return
        }

        val session = sessions[sessionId]
        if (session == null) {
            val code = if (cancelledSessionIds.contains(sessionId)) {
                "cancelled"
            } else {
                "encoder_unavailable"
            }
            result.error(code, "Export session is not active.", null)
            return
        }

        exportExecutor.execute {
            sessions.remove(sessionId)
            if (isDisposed || session.cancelled.get()) {
                cancelledSessionIds.add(sessionId)
                releaseSessionResources(session)
                session.partFile.delete()
                postError(result, "cancelled", "Export session was cancelled.")
                return@execute
            }

            try {
                val inputIndex = dequeueInputBufferWithDrain(session)
                if (inputIndex < 0) {
                    releaseSessionResources(session)
                    session.partFile.delete()
                    postError(
                        result,
                        "encoder_unavailable",
                        "Video encoder timed out signalling end-of-stream.",
                    )
                    return@execute
                }

                val ptsUs = session.frameIndex * 1_000_000L / session.fps
                session.codec.queueInputBuffer(
                    inputIndex,
                    0,
                    0,
                    ptsUs,
                    MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                )
                drainEncoder(session, endOfStream = true)
                releaseSessionResources(session)

                if (session.cancelled.get()) {
                    cancelledSessionIds.add(sessionId)
                    session.partFile.delete()
                    postError(result, "cancelled", "Export session was cancelled.")
                    return@execute
                }

                movePartToFinal(session.partFile, session.finalFile)
                postSuccess(result, session.finalFile.absolutePath)
            } catch (t: Throwable) {
                releaseSessionResources(session)
                session.partFile.delete()
                postError(
                    result,
                    mapThrowableCode(t),
                    "Failed to finalize MP4 file: ${t.localizedMessage}",
                )
            }
        }
    }

    private fun handleCancelSession(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        if (sessionId == null) {
            result.success(null)
            return
        }
        cancelledSessionIds.add(sessionId)
        val session = sessions.remove(sessionId)
        if (session == null) {
            result.success(null)
            return
        }
        session.cancelled.set(true)
        exportExecutor.execute {
            releaseSessionResources(session)
            session.partFile.delete()
            postSuccess(result, null)
        }
    }

    private fun handleShareVideoFile(call: MethodCall, result: MethodChannel.Result) {
        val filePath = call.argument<String>("filePath")
        if (filePath.isNullOrBlank()) {
            result.error("encoder_unavailable", "Missing filePath.", null)
            return
        }
        val file = File(filePath)
        if (!file.exists() || !file.isFile) {
            result.error("encoder_unavailable", "Exported video file does not exist.", null)
            return
        }

        mainHandler.post {
            if (isDisposed || activity.isFinishing || activity.isDestroyed) {
                result.error("encoder_unavailable", "Activity is unavailable for sharing.", null)
                return@post
            }
            try {
                val authority = "${activity.packageName}.fileprovider"
                val contentUri = FileProvider.getUriForFile(activity, authority, file)
                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "video/mp4"
                    putExtra(Intent.EXTRA_STREAM, contentUri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                val chooser = Intent.createChooser(sendIntent, null)
                activity.startActivity(chooser)
                result.success(null)
            } catch (t: Throwable) {
                result.error(
                    "encoder_unavailable",
                    "Failed to open share sheet: ${t.localizedMessage}",
                    null,
                )
            }
        }
    }

    private fun dequeueInputBufferWithDrain(session: ExportSession): Int {
        val deadlineNs = System.nanoTime() + INPUT_TIMEOUT_NS
        while (System.nanoTime() < deadlineNs && !session.cancelled.get() && !isDisposed) {
            val index = session.codec.dequeueInputBuffer(BUFFER_POLL_US)
            if (index >= 0) {
                return index
            }
            drainEncoder(session, endOfStream = false)
        }
        return -1
    }

    @Suppress("DEPRECATION")
    private fun fillInputBufferFromRgba(
        session: ExportSession,
        inputIndex: Int,
        rgba: ByteArray,
    ): Int {
        val width = session.width
        val height = session.height
        val ySize = width * height
        val expectedYuvSize = ySize * 3 / 2

        if (session.colorFormat == MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible) {
            val image = session.codec.getInputImage(inputIndex)
            if (image != null) {
                writeRgbaToYuvImage(rgba, width, height, image)
                val capacity = session.codec.getInputBuffer(inputIndex)?.capacity()
                    ?: expectedYuvSize
                return minOf(expectedYuvSize, capacity)
            }
        }

        val inputBuffer = session.codec.getInputBuffer(inputIndex)
            ?: throw IllegalStateException("MediaCodec returned null input buffer.")
        inputBuffer.clear()
        val semiPlanar =
            session.colorFormat == MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar
        writeRgbaToYuvBuffer(
            rgba = rgba,
            width = width,
            height = height,
            scratch = session.yuvScratch,
            dst = inputBuffer,
            semiPlanar = semiPlanar,
        )
        return expectedYuvSize
    }

    private fun writeRgbaToYuvBuffer(
        rgba: ByteArray,
        width: Int,
        height: Int,
        scratch: ByteArray,
        dst: ByteBuffer,
        semiPlanar: Boolean,
    ) {
        val frameSize = width * height
        val uOffset = frameSize
        val vOffset = frameSize + frameSize / 4

        var rgbaIndex = 0
        for (j in 0 until height) {
            val yRowOffset = j * width
            val uvRow = j shr 1
            for (i in 0 until width) {
                val r = rgba[rgbaIndex].toInt() and 0xFF
                val g = rgba[rgbaIndex + 1].toInt() and 0xFF
                val b = rgba[rgbaIndex + 2].toInt() and 0xFF
                rgbaIndex += 4

                val y = (((66 * r + 129 * g + 25 * b + 128) shr 8) + 16).coerceIn(0, 255)
                scratch[yRowOffset + i] = y.toByte()

                if ((j and 1) == 0 && (i and 1) == 0) {
                    val u = (((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128).coerceIn(0, 255)
                    val v = (((112 * r - 94 * g - 18 * b + 128) shr 8) + 128).coerceIn(0, 255)
                    val uvCol = i shr 1
                    if (semiPlanar) {
                        val uvIndex = frameSize + uvRow * width + uvCol * 2
                        scratch[uvIndex] = u.toByte()
                        scratch[uvIndex + 1] = v.toByte()
                    } else {
                        val uvIndex = uvRow * (width shr 1) + uvCol
                        scratch[uOffset + uvIndex] = u.toByte()
                        scratch[vOffset + uvIndex] = v.toByte()
                    }
                }
            }
        }
        val yuvSize = frameSize * 3 / 2
        dst.position(0)
        dst.put(scratch, 0, yuvSize)
        dst.position(0)
        dst.limit(yuvSize)
    }

    private fun writeRgbaToYuvImage(
        rgba: ByteArray,
        width: Int,
        height: Int,
        image: android.media.Image,
    ) {
        val yPlane = image.planes[0]
        val uPlane = image.planes[1]
        val vPlane = image.planes[2]

        val yBuf = yPlane.buffer
        val uBuf = uPlane.buffer
        val vBuf = vPlane.buffer

        val yRowStride = yPlane.rowStride
        val yPixelStride = yPlane.pixelStride
        val uRowStride = uPlane.rowStride
        val uPixelStride = uPlane.pixelStride
        val vRowStride = vPlane.rowStride
        val vPixelStride = vPlane.pixelStride

        var rgbaIndex = 0
        for (j in 0 until height) {
            val yRowBase = j * yRowStride
            val uvRow = j shr 1
            for (i in 0 until width) {
                val r = rgba[rgbaIndex].toInt() and 0xFF
                val g = rgba[rgbaIndex + 1].toInt() and 0xFF
                val b = rgba[rgbaIndex + 2].toInt() and 0xFF
                rgbaIndex += 4

                val y = (((66 * r + 129 * g + 25 * b + 128) shr 8) + 16).coerceIn(0, 255)
                yBuf.put(yRowBase + i * yPixelStride, y.toByte())

                if ((j and 1) == 0 && (i and 1) == 0) {
                    val u = (((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128).coerceIn(0, 255)
                    val v = (((112 * r - 94 * g - 18 * b + 128) shr 8) + 128).coerceIn(0, 255)
                    val uvCol = i shr 1
                    uBuf.put(uvRow * uRowStride + uvCol * uPixelStride, u.toByte())
                    vBuf.put(uvRow * vRowStride + uvCol * vPixelStride, v.toByte())
                }
            }
        }
    }

    private fun drainEncoder(session: ExportSession, endOfStream: Boolean) {
        val bufferInfo = session.bufferInfo
        val deadlineNs = System.nanoTime() + EOS_DRAIN_TIMEOUT_NS
        while (true) {
            val status = session.codec.dequeueOutputBuffer(
                bufferInfo,
                if (endOfStream) BUFFER_POLL_US else 0L,
            )
            when {
                status == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream || System.nanoTime() >= deadlineNs || session.cancelled.get()) {
                        break
                    }
                }

                status == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    check(!session.muxerStarted) { "MediaCodec output format changed twice." }
                    val newFormat = session.codec.outputFormat
                    session.trackIndex = session.muxer.addTrack(newFormat)
                    session.muxer.start()
                    session.muxerStarted = true
                }

                status >= 0 -> {
                    val encodedData = session.codec.getOutputBuffer(status)
                        ?: throw IllegalStateException("Null output buffer at index $status.")
                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                        bufferInfo.size = 0
                    }
                    if (bufferInfo.size > 0) {
                        check(session.muxerStarted) { "MediaMuxer was not started before frame." }
                        encodedData.position(bufferInfo.offset)
                        encodedData.limit(bufferInfo.offset + bufferInfo.size)
                        session.muxer.writeSampleData(session.trackIndex, encodedData, bufferInfo)
                    }
                    session.codec.releaseOutputBuffer(status, false)
                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        break
                    }
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun selectColorFormat(codec: MediaCodec): Int {
        val capabilities = codec.codecInfo.getCapabilitiesForType(MediaFormat.MIMETYPE_VIDEO_AVC)
        val formats = capabilities.colorFormats
        if (formats.contains(MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar)) {
            return MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar
        }
        if (formats.contains(MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar)) {
            return MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar
        }
        return MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
    }

    private fun releaseSessionResources(session: ExportSession) {
        if (session.resourcesReleased) return
        session.resourcesReleased = true
        runCatching { session.codec.stop() }
        runCatching { session.codec.release() }
        if (session.muxerStarted) {
            runCatching { session.muxer.stop() }
        }
        runCatching { session.muxer.release() }
    }

    private fun movePartToFinal(partFile: File, finalFile: File) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                Files.move(
                    partFile.toPath(),
                    finalFile.toPath(),
                    StandardCopyOption.REPLACE_EXISTING,
                    StandardCopyOption.ATOMIC_MOVE,
                )
            } catch (_: AtomicMoveNotSupportedException) {
                Files.move(
                    partFile.toPath(),
                    finalFile.toPath(),
                    StandardCopyOption.REPLACE_EXISTING,
                )
            }
            return
        }
        if (finalFile.exists() && !finalFile.delete()) {
            throw IOException("Failed to overwrite existing export file ${finalFile.name}.")
        }
        if (!partFile.renameTo(finalFile)) {
            throw IOException("Failed to finalize export file ${finalFile.name}.")
        }
    }

    private fun pruneStaleExportFiles(exportsDir: File) {
        val cutoffMs = System.currentTimeMillis() - STALE_EXPORT_MAX_AGE_MS
        val files = exportsDir.listFiles() ?: return
        for (file in files) {
            if (file.isFile && file.lastModified() < cutoffMs) {
                runCatching { file.delete() }
            }
        }
    }

    private fun hasSufficientStorage(): Boolean {
        val cacheDir = activity.applicationContext.cacheDir
        return try {
            val stat = StatFs(cacheDir.absolutePath)
            stat.availableBytes >= MIN_REQUIRED_FREE_BYTES
        } catch (_: Throwable) {
            true
        }
    }

    private fun mapThrowableCode(throwable: Throwable): String {
        val msg = throwable.message?.lowercase(Locale.US).orEmpty()
        if (throwable is IOException && (msg.contains("enospc") || msg.contains("no space"))) {
            return "storage_insufficient"
        }
        return "encoder_unavailable"
    }

    private fun sanitizeFileName(raw: String): String {
        val lastSegment = File(raw).name
        var base = lastSegment
        if (base.lowercase(Locale.US).endsWith(".part")) {
            base = base.dropLast(5)
        }
        if (base.lowercase(Locale.US).endsWith(".mp4")) {
            base = base.dropLast(4)
        }
        val sb = StringBuilder(base.length)
        for (ch in base) {
            val ok = ch in 'a'..'z' ||
                ch in 'A'..'Z' ||
                ch in '0'..'9' ||
                ch == '.' ||
                ch == '_' ||
                ch == '-'
            sb.append(if (ok) ch else '_')
        }
        var sanitized = sb.toString().replace("..", "_")
        while (sanitized.startsWith('.')) {
            sanitized = sanitized.drop(1)
        }
        if (sanitized.isEmpty()) {
            sanitized = "led_banner_export"
        }
        return "$sanitized.mp4"
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { result.success(value) }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post { result.error(code, message, null) }
    }

    fun dispose() {
        if (isDisposed) return
        isDisposed = true
        channel.setMethodCallHandler(null)

        val active = sessions.values.toList()
        sessions.clear()
        for (session in active) {
            session.cancelled.set(true)
            cancelledSessionIds.add(session.id)
        }
        exportExecutor.execute {
            for (session in active) {
                releaseSessionResources(session)
                session.partFile.delete()
            }
        }
        exportExecutor.shutdown()
    }

    companion object {
        private const val CHANNEL_NAME = "com.ledstudio.app/video_export"
        private const val EXPORTS_DIR_NAME = "exports"
        private const val MIN_REQUIRED_FREE_BYTES = 50L * 1024L * 1024L
        private const val MIN_BITRATE_BPS = 2_500_000
        private const val I_FRAME_INTERVAL_SEC = 1
        private const val BUFFER_POLL_US = 10_000L
        private const val INPUT_TIMEOUT_NS = 5_000_000_000L
        private const val EOS_DRAIN_TIMEOUT_NS = 5_000_000_000L
        private const val STALE_EXPORT_MAX_AGE_MS = 24L * 60L * 60L * 1000L
    }
}
