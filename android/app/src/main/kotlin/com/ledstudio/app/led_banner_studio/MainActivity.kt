package com.ledstudio.app.led_banner_studio

import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var displayHardwareHandler: DisplayHardwareHandler? = null
    private var audioPcmHandler: AudioPcmHandler? = null
    private var bleSyncHandler: BleSyncHandler? = null
    private var qrScannerHandler: QrScannerHandler? = null
    private var videoExportHandler: VideoExportHandler? = null
    private var iapHandler: PlayBillingIapHandler? = null
    private var adsHandler: AdsHandler? = null
    private var hardwareInputHandler: HardwareInputHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        disposeHandlers()

        val messenger = flutterEngine.dartExecutor.binaryMessenger
        displayHardwareHandler = DisplayHardwareHandler(this, messenger)
        audioPcmHandler = AudioPcmHandler(this, messenger)
        bleSyncHandler = BleSyncHandler(this, messenger)
        qrScannerHandler = QrScannerHandler(this, messenger)
        videoExportHandler = VideoExportHandler(this, messenger)
        iapHandler = PlayBillingIapHandler(this, messenger)
        adsHandler = AdsHandler(messenger)
        hardwareInputHandler = HardwareInputHandler(this, messenger)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (hardwareInputHandler?.handleKeyDown(keyCode) == true) {
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (audioPcmHandler?.onRequestPermissionsResult(requestCode, permissions, grantResults) == true) {
            return
        }
        if (bleSyncHandler?.onRequestPermissionsResult(requestCode, permissions, grantResults) == true) {
            return
        }
        if (qrScannerHandler?.onRequestPermissionsResult(requestCode, permissions, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        disposeHandlers()
        super.onDestroy()
    }

    private fun disposeHandlers() {
        displayHardwareHandler?.dispose()
        displayHardwareHandler = null

        audioPcmHandler?.dispose()
        audioPcmHandler = null

        bleSyncHandler?.dispose()
        bleSyncHandler = null

        qrScannerHandler?.dispose()
        qrScannerHandler = null

        videoExportHandler?.dispose()
        videoExportHandler = null

        iapHandler?.dispose()
        iapHandler = null

        adsHandler?.dispose()
        adsHandler = null

        hardwareInputHandler?.dispose()
        hardwareInputHandler = null
    }
}
