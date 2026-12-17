package com.ledstudio.app.led_banner_studio

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.Dialog
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.ImageFormat
import android.graphics.drawable.GradientDrawable
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.media.Image
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.view.Gravity
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.ViewGroup
import android.view.Window
import android.widget.FrameLayout
import android.widget.ImageButton
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.zxing.BinaryBitmap
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Native Camera2 + ZXing QR scanner over `com.ledstudio.app/qr_scanner`
 * and `com.ledstudio.app/qr_scanner_stream`.
 */
class QrScannerHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    PluginRegistry.RequestPermissionsResultListener {

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val qrReader = QRCodeReader()

    private val isScanning = AtomicBoolean(false)
    private val sessionGeneration = AtomicInteger(0)

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var isDisposed = false

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPermissionGeneration = 0

    private var pendingStartResult: MethodChannel.Result? = null
    private var pendingStartGeneration = 0

    private var cameraThread: HandlerThread? = null
    private var cameraHandler: Handler? = null

    @Volatile
    private var cameraDevice: CameraDevice? = null

    @Volatile
    private var captureSession: CameraCaptureSession? = null

    @Volatile
    private var imageReader: ImageReader? = null

    @Volatile
    private var previewSurface: Surface? = null

    private var scannerDialog: Dialog? = null
    private var sessionStartedForGen = false
    private var yBuffer: ByteArray? = null
    private var lastEmittedText: String? = null
    private var lastEmitElapsedMs = 0L
    private var lastDecodeMs = 0L

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startQrScan" -> startQrScan(result)
            "stopQrScan" -> {
                stopQrScanInternal()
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
        stopQrScanInternal()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_CAMERA) {
            return false
        }
        val pending = pendingPermissionResult ?: return true
        val generation = pendingPermissionGeneration
        pendingPermissionResult = null

        if (isDisposed) {
            pending.error(
                "camera_unavailable",
                "QR scanner handler was released.",
                null,
            )
            return true
        }

        if (generation != sessionGeneration.get()) {
            pending.error(
                "camera_unavailable",
                "Camera scan request was cancelled.",
                null,
            )
            return true
        }

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            pending.error(
                "camera_permission_denied",
                "Camera permission was denied.",
                null,
            )
            return true
        }

        val manager = activity.getSystemService(Context.CAMERA_SERVICE) as? CameraManager
        val cameraId = manager?.let { findBackCameraId(it) }
        if (manager == null || cameraId == null) {
            pending.error(
                "camera_unavailable",
                "No back-facing camera hardware is available.",
                null,
            )
            return true
        }

        beginCapture(pending, generation, manager, cameraId)
        return true
    }

    private fun startQrScan(result: MethodChannel.Result) {
        if (isDisposed) {
            result.error(
                "camera_unavailable",
                "QR scanner handler was released.",
                null,
            )
            return
        }

        if (isScanning.get()) {
            result.success(null)
            return
        }

        cancelPendingPermission()
        cancelPendingStart()
        val generation = sessionGeneration.incrementAndGet()

        val manager = activity.getSystemService(Context.CAMERA_SERVICE) as? CameraManager
        val cameraId = manager?.let { findBackCameraId(it) }
        if (manager == null || cameraId == null) {
            result.error(
                "camera_unavailable",
                "No back-facing camera hardware is available.",
                null,
            )
            return
        }

        val hasPermission = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.CAMERA,
        ) == PackageManager.PERMISSION_GRANTED

        if (hasPermission) {
            beginCapture(result, generation, manager, cameraId)
            return
        }

        if (activity.isFinishing || activity.isDestroyed) {
            result.error(
                "camera_permission_denied",
                "Camera permission is required.",
                null,
            )
            return
        }

        pendingPermissionResult = result
        pendingPermissionGeneration = generation
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.CAMERA),
            REQUEST_CODE_CAMERA,
        )
    }

    private fun findBackCameraId(manager: CameraManager): String? {
        return runCatching {
            manager.cameraIdList.firstOrNull { id ->
                val characteristics = manager.getCameraCharacteristics(id)
                characteristics.get(CameraCharacteristics.LENS_FACING) ==
                    CameraCharacteristics.LENS_FACING_BACK
            }
        }.getOrNull()
    }

    private fun cancelPendingPermission() {
        val pending = pendingPermissionResult ?: return
        pendingPermissionResult = null
        pending.error(
            "camera_unavailable",
            "Camera scan request was cancelled.",
            null,
        )
    }

    private fun cancelPendingStart() {
        val pending = pendingStartResult ?: return
        pendingStartResult = null
        pending.error(
            "camera_unavailable",
            "Camera scan request was cancelled.",
            null,
        )
    }

    private fun completeStartSuccess(generation: Int) {
        val pending = pendingStartResult ?: return
        if (pendingStartGeneration != generation) return
        pendingStartResult = null
        pending.success(null)
    }

    private fun completeStartError(
        generation: Int,
        code: String,
        message: String,
    ) {
        val pending = pendingStartResult ?: return
        if (pendingStartGeneration != generation) return
        pendingStartResult = null
        pending.error(code, message, null)
    }

    @SuppressLint("MissingPermission")
    private fun beginCapture(
        result: MethodChannel.Result,
        generation: Int,
        manager: CameraManager,
        cameraId: String,
    ) {
        if (generation != sessionGeneration.get() ||
            isDisposed ||
            activity.isFinishing ||
            activity.isDestroyed
        ) {
            result.error(
                "camera_unavailable",
                "Camera scan request was cancelled.",
                null,
            )
            return
        }

        releaseCameraResources()

        val thread = HandlerThread("led-qr-scanner").apply { start() }
        val handler = Handler(thread.looper)
        cameraThread = thread
        cameraHandler = handler

        val reader = ImageReader.newInstance(
            SCAN_WIDTH,
            SCAN_HEIGHT,
            ImageFormat.YUV_420_888,
            2,
        )
        reader.setOnImageAvailableListener(
            { r ->
                val image = r.acquireLatestImage() ?: return@setOnImageAvailableListener
                try {
                    if (!isScanning.get() ||
                        isDisposed ||
                        generation != sessionGeneration.get()
                    ) {
                        return@setOnImageAvailableListener
                    }
                    val nowMs = SystemClock.uptimeMillis()
                    if ((nowMs - lastDecodeMs) < MIN_DECODE_INTERVAL_MS) {
                        return@setOnImageAvailableListener
                    }
                    lastDecodeMs = nowMs
                    decodeImage(image, generation)
                } finally {
                    image.close()
                }
            },
            handler,
        )
        imageReader = reader

        val dialog = buildScannerDialog(generation, handler)
        scannerDialog = dialog
        pendingStartResult = result
        pendingStartGeneration = generation
        sessionStartedForGen = false
        lastEmittedText = null
        lastEmitElapsedMs = 0L
        lastDecodeMs = 0L
        isScanning.set(true)

        dialog.show()

        try {
            manager.openCamera(
                cameraId,
                object : CameraDevice.StateCallback() {
                    override fun onOpened(device: CameraDevice) {
                        if (isDisposed ||
                            !isScanning.get() ||
                            generation != sessionGeneration.get()
                        ) {
                            runCatching { device.close() }
                            return
                        }
                        cameraDevice = device
                        tryStartCaptureSession(generation)
                    }

                    override fun onDisconnected(device: CameraDevice) {
                        runCatching { device.close() }
                        if (cameraDevice === device) {
                            cameraDevice = null
                        }
                        mainHandler.post {
                            completeStartError(
                                generation,
                                "camera_unavailable",
                                "Camera disconnected.",
                            )
                            if (generation == sessionGeneration.get()) {
                                stopQrScanInternal()
                            }
                        }
                    }

                    override fun onError(device: CameraDevice, error: Int) {
                        runCatching { device.close() }
                        if (cameraDevice === device) {
                            cameraDevice = null
                        }
                        mainHandler.post {
                            completeStartError(
                                generation,
                                "camera_unavailable",
                                "Camera failed with error $error.",
                            )
                            if (generation == sessionGeneration.get()) {
                                stopQrScanInternal()
                            }
                        }
                    }
                },
                handler,
            )
        } catch (se: SecurityException) {
            completeStartError(
                generation,
                "camera_permission_denied",
                "Camera permission was denied: ${se.localizedMessage}",
            )
            stopQrScanInternal()
        } catch (cae: CameraAccessException) {
            completeStartError(
                generation,
                "camera_unavailable",
                "Unable to access camera: ${cae.localizedMessage}",
            )
            stopQrScanInternal()
        } catch (t: Throwable) {
            completeStartError(
                generation,
                "camera_unavailable",
                "Unable to open camera: ${t.localizedMessage}",
            )
            stopQrScanInternal()
        }
    }

    private fun buildScannerDialog(generation: Int, handler: Handler): Dialog {
        val dialog = Dialog(activity, android.R.style.Theme_Black_NoTitleBar_Fullscreen)
        dialog.requestWindowFeature(Window.FEATURE_NO_TITLE)

        val root = FrameLayout(activity).apply {
            setBackgroundColor(Color.BLACK)
        }

        val surfaceView = SurfaceView(activity)
        surfaceView.holder.setFixedSize(SCAN_WIDTH, SCAN_HEIGHT)
        surfaceView.holder.addCallback(
            object : SurfaceHolder.Callback {
                override fun surfaceCreated(holder: SurfaceHolder) {
                    previewSurface = holder.surface
                    handler.post { tryStartCaptureSession(generation) }
                }

                override fun surfaceChanged(
                    holder: SurfaceHolder,
                    format: Int,
                    width: Int,
                    height: Int,
                ) {
                    previewSurface = holder.surface
                    handler.post { tryStartCaptureSession(generation) }
                }

                override fun surfaceDestroyed(holder: SurfaceHolder) {
                    if (previewSurface === holder.surface) {
                        previewSurface = null
                    }
                }
            },
        )
        root.addView(
            surfaceView,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )

        val density = activity.resources.displayMetrics.density
        val buttonSizePx = (48 * density).toInt()
        val marginPx = (16 * density).toInt()
        val cancelBg = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.argb(166, 0, 0, 0))
            setStroke((1 * density).toInt().coerceAtLeast(1), Color.argb(64, 255, 255, 255))
        }
        val cancelButton = ImageButton(activity).apply {
            background = cancelBg
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setColorFilter(Color.WHITE)
            contentDescription = "Cancel"
            setOnClickListener { stopQrScanInternal() }
        }
        val buttonParams = FrameLayout.LayoutParams(
            buttonSizePx,
            buttonSizePx,
            Gravity.TOP or Gravity.END,
        ).apply {
            topMargin = marginPx
            marginEnd = marginPx
        }
        root.addView(cancelButton, buttonParams)

        dialog.setContentView(root)
        dialog.window?.setLayout(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT,
        )
        dialog.setOnCancelListener { stopQrScanInternal() }
        return dialog
    }

    @Suppress("DEPRECATION")
    private fun tryStartCaptureSession(generation: Int) {
        if (sessionStartedForGen ||
            isDisposed ||
            !isScanning.get() ||
            generation != sessionGeneration.get()
        ) {
            return
        }
        val device = cameraDevice ?: return
        val preview = previewSurface ?: return
        if (!preview.isValid) return
        val reader = imageReader ?: return
        val readerSurface = reader.surface
        if (!readerSurface.isValid) return

        sessionStartedForGen = true
        try {
            device.createCaptureSession(
                listOf(preview, readerSurface),
                object : CameraCaptureSession.StateCallback() {
                    override fun onConfigured(session: CameraCaptureSession) {
                        if (isDisposed ||
                            !isScanning.get() ||
                            generation != sessionGeneration.get()
                        ) {
                            runCatching { session.close() }
                            return
                        }
                        captureSession = session
                        try {
                            val builder =
                                device.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
                            builder.addTarget(preview)
                            builder.addTarget(readerSurface)
                            builder.set(
                                CaptureRequest.CONTROL_AF_MODE,
                                CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE,
                            )
                            session.setRepeatingRequest(
                                builder.build(),
                                null,
                                cameraHandler,
                            )
                            mainHandler.post { completeStartSuccess(generation) }
                        } catch (t: Throwable) {
                            mainHandler.post {
                                completeStartError(
                                    generation,
                                    "camera_unavailable",
                                    "Failed to start camera preview: ${t.localizedMessage}",
                                )
                                if (generation == sessionGeneration.get()) {
                                    stopQrScanInternal()
                                }
                            }
                        }
                    }

                    override fun onConfigureFailed(session: CameraCaptureSession) {
                        runCatching { session.close() }
                        mainHandler.post {
                            completeStartError(
                                generation,
                                "camera_unavailable",
                                "Failed to configure camera session.",
                            )
                            if (generation == sessionGeneration.get()) {
                                stopQrScanInternal()
                            }
                        }
                    }
                },
                cameraHandler,
            )
        } catch (t: Throwable) {
            mainHandler.post {
                completeStartError(
                    generation,
                    "camera_unavailable",
                    "Failed to create camera capture session: ${t.localizedMessage}",
                )
                if (generation == sessionGeneration.get()) {
                    stopQrScanInternal()
                }
            }
        }
    }

    private fun decodeImage(image: Image, generation: Int) {
        val planes = image.planes
        if (planes.isEmpty()) return

        val yPlane = planes[0]
        val buffer = yPlane.buffer
        val width = image.width
        val height = image.height
        val rowStride = yPlane.rowStride
        val pixelStride = yPlane.pixelStride
        val requiredSize = width * height

        var bytes = yBuffer
        if (bytes == null || bytes.size != requiredSize) {
            bytes = ByteArray(requiredSize)
            yBuffer = bytes
        }

        buffer.rewind()
        if (pixelStride == 1 && rowStride == width) {
            buffer.get(bytes, 0, requiredSize)
        } else {
            var dstOffset = 0
            for (row in 0 until height) {
                val rowStart = row * rowStride
                if (pixelStride == 1) {
                    buffer.position(rowStart)
                    buffer.get(bytes, dstOffset, width)
                    dstOffset += width
                } else {
                    for (col in 0 until width) {
                        bytes[dstOffset++] = buffer.get(rowStart + col * pixelStride)
                    }
                }
            }
        }

        val source = PlanarYUVLuminanceSource(
            bytes,
            width,
            height,
            0,
            0,
            width,
            height,
            false,
        )
        val bitmap = BinaryBitmap(HybridBinarizer(source))
        val decoded = try {
            qrReader.decode(bitmap)
        } catch (_: ReaderException) {
            null
        } finally {
            qrReader.reset()
        }

        val text = decoded?.text
        if (!text.isNullOrEmpty()) {
            val nowMs = SystemClock.elapsedRealtime()
            if (text != lastEmittedText || (nowMs - lastEmitElapsedMs) >= 50L) {
                lastEmittedText = text
                lastEmitElapsedMs = nowMs
                mainHandler.post {
                    if (isScanning.get() &&
                        !isDisposed &&
                        generation == sessionGeneration.get()
                    ) {
                        eventSink?.success(text)
                    }
                }
            }
        }
    }

    private fun stopQrScanInternal() {
        cancelPendingPermission()
        cancelPendingStart()
        sessionGeneration.incrementAndGet()
        isScanning.set(false)
        sessionStartedForGen = false
        lastEmittedText = null
        lastEmitElapsedMs = 0L
        lastDecodeMs = 0L
        releaseCameraResources()
    }

    private fun releaseCameraResources() {
        val dialog = scannerDialog
        scannerDialog = null
        if (dialog != null) {
            if (Looper.myLooper() == Looper.getMainLooper()) {
                runCatching {
                    if (dialog.isShowing) {
                        dialog.dismiss()
                    }
                }
            } else {
                mainHandler.post {
                    runCatching {
                        if (dialog.isShowing) {
                            dialog.dismiss()
                        }
                    }
                }
            }
        }

        previewSurface = null

        val session = captureSession
        captureSession = null
        if (session != null) {
            runCatching { session.stopRepeating() }
            runCatching { session.close() }
        }

        val device = cameraDevice
        cameraDevice = null
        if (device != null) {
            runCatching { device.close() }
        }

        val reader = imageReader
        imageReader = null
        if (reader != null) {
            runCatching { reader.close() }
        }

        val thread = cameraThread
        cameraThread = null
        cameraHandler = null
        if (thread != null) {
            runCatching {
                thread.quitSafely()
                thread.join(300)
            }
        }
    }

    fun dispose() {
        if (isDisposed) return
        isDisposed = true
        eventSink = null
        stopQrScanInternal()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    companion object {
        private const val METHOD_CHANNEL_NAME = "com.ledstudio.app/qr_scanner"
        private const val EVENT_CHANNEL_NAME = "com.ledstudio.app/qr_scanner_stream"
        private const val REQUEST_CODE_CAMERA = 4104
        private const val SCAN_WIDTH = 640
        private const val SCAN_HEIGHT = 480
        private const val MIN_DECODE_INTERVAL_MS = 125L
    }
}
