package com.ledstudio.app.led_banner_studio

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max

/**
 * Streams 16 kHz mono 16-bit PCM frames strictly in RAM over
 * `com.ledstudio.app/audio_pcm` and `com.ledstudio.app/audio_pcm_stream`.
 */
class AudioPcmHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    PluginRegistry.RequestPermissionsResultListener {

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())

    private val isRunning = AtomicBoolean(false)

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var activeRecord: AudioRecord? = null

    @Volatile
    private var captureThread: Thread? = null

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var isDisposed = false

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startPcmStream" -> startPcmStream(result)
            "stopPcmStream" -> {
                stopCapture()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        stopCapture()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_RECORD_AUDIO) {
            return false
        }
        val pending = pendingPermissionResult ?: return true
        pendingPermissionResult = null

        if (isDisposed) {
            pending.error(
                "audio_input_unavailable",
                "Audio handler was released.",
                null,
            )
            return true
        }

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            pending.error(
                "permission_denied",
                "Microphone permission was denied.",
                null,
            )
            return true
        }

        beginCapture(pending)
        return true
    }

    private fun startPcmStream(result: MethodChannel.Result) {
        if (isDisposed) {
            result.error(
                "audio_input_unavailable",
                "Audio handler was released.",
                null,
            )
            return
        }

        val hasPermission = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED

        if (hasPermission) {
            beginCapture(result)
            return
        }

        if (activity.isFinishing || activity.isDestroyed) {
            result.error(
                "permission_denied",
                "Microphone permission is required.",
                null,
            )
            return
        }

        pendingPermissionResult?.error(
            "audio_input_unavailable",
            "Superseded by a newer microphone request.",
            null,
        )
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.RECORD_AUDIO),
            REQUEST_CODE_RECORD_AUDIO,
        )
    }

    @SuppressLint("MissingPermission")
    private fun beginCapture(result: MethodChannel.Result) {
        if (isRunning.get()) {
            result.success(null)
            return
        }

        // Wait briefly for any prior reader thread to finish releasing AudioRecord.
        captureThread?.let { previous ->
            if (previous.isAlive) {
                runCatching { previous.join(300) }
            }
        }

        val minBufferBytes = AudioRecord.getMinBufferSize(
            SAMPLE_RATE_HZ,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBufferBytes <= 0) {
            result.error(
                "audio_input_unavailable",
                "Audio hardware does not support 16 kHz mono PCM input.",
                null,
            )
            return
        }

        val bufferSizeBytes = max(minBufferBytes, CHUNK_SIZE_SAMPLES * 2 * 4)
        val record = try {
            AudioRecord(
                MediaRecorder.AudioSource.MIC,
                SAMPLE_RATE_HZ,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                bufferSizeBytes,
            )
        } catch (se: SecurityException) {
            result.error(
                "permission_denied",
                "Microphone permission was denied: ${se.localizedMessage}",
                null,
            )
            return
        } catch (t: Throwable) {
            result.error(
                "audio_input_unavailable",
                "Unable to initialize AudioRecord: ${t.localizedMessage}",
                null,
            )
            return
        }

        if (record.state != AudioRecord.STATE_INITIALIZED) {
            runCatching { record.release() }
            result.error(
                "audio_input_unavailable",
                "AudioRecord failed to initialize.",
                null,
            )
            return
        }

        try {
            record.startRecording()
        } catch (se: SecurityException) {
            runCatching { record.release() }
            result.error(
                "permission_denied",
                "Microphone permission was denied: ${se.localizedMessage}",
                null,
            )
            return
        } catch (t: Throwable) {
            runCatching { record.release() }
            result.error(
                "audio_input_unavailable",
                "Failed to start AudioRecord: ${t.localizedMessage}",
                null,
            )
            return
        }

        if (record.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            runCatching { record.stop() }
            runCatching { record.release() }
            result.error(
                "audio_input_unavailable",
                "AudioRecord did not enter recording state.",
                null,
            )
            return
        }

        activeRecord = record
        isRunning.set(true)

        val thread = Thread(
            {
                val chunkBuffer = ShortArray(CHUNK_SIZE_SAMPLES)
                var filled = 0
                try {
                    while (isRunning.get() && !isDisposed) {
                        val readCount = record.read(
                            chunkBuffer,
                            filled,
                            CHUNK_SIZE_SAMPLES - filled,
                        )
                        if (readCount < 0) {
                            break
                        }
                        if (readCount == 0) {
                            continue
                        }
                        filled += readCount
                        if (filled == CHUNK_SIZE_SAMPLES) {
                            val normalized = ArrayList<Double>(CHUNK_SIZE_SAMPLES)
                            for (i in 0 until CHUNK_SIZE_SAMPLES) {
                                val sample = chunkBuffer[i] / 32768.0
                                normalized.add(sample.coerceIn(-1.0, 1.0))
                            }
                            filled = 0
                            mainHandler.post {
                                if (isRunning.get() && !isDisposed) {
                                    eventSink?.success(normalized)
                                }
                            }
                        }
                    }
                } finally {
                    isRunning.set(false)
                    runCatching { record.stop() }
                    runCatching { record.release() }
                    if (activeRecord === record) {
                        activeRecord = null
                    }
                }
            },
            "led-audio-pcm-capture",
        )
        captureThread = thread
        thread.start()
        result.success(null)
    }

    private fun stopCapture() {
        isRunning.set(false)
        activeRecord?.let { record ->
            runCatching { record.stop() }
        }
    }

    fun dispose() {
        if (isDisposed) return
        isDisposed = true
        pendingPermissionResult?.error(
            "audio_input_unavailable",
            "Audio handler was released.",
            null,
        )
        pendingPermissionResult = null
        eventSink = null
        stopCapture()
        captureThread?.let { thread ->
            if (thread.isAlive) {
                runCatching { thread.join(300) }
            }
        }
        captureThread = null
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    companion object {
        private const val METHOD_CHANNEL_NAME = "com.ledstudio.app/audio_pcm"
        private const val EVENT_CHANNEL_NAME = "com.ledstudio.app/audio_pcm_stream"
        private const val REQUEST_CODE_RECORD_AUDIO = 4101
        private const val SAMPLE_RATE_HZ = 16_000
        private const val CHUNK_SIZE_SAMPLES = 512
    }
}
