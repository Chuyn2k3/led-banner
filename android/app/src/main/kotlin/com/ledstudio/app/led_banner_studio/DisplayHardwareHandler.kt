package com.ledstudio.app.led_banner_studio

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Handles stage fullscreen brightness boost and screen wake-lock via
 * `com.ledstudio.app/display_hardware`.
 */
class DisplayHardwareHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var savedBrightness: Float? = null
    private var isBoosted = false
    private var isDisposed = false

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "enterStageMaxBrightnessAndWakelock" -> enterStageMaxBrightnessAndWakelock(result)
            "restoreBrightnessAndReleaseWakelock" -> restoreBrightnessAndReleaseWakelock(result)
            "openAppSettings" -> openAppSettings(result)
            else -> result.notImplemented()
        }
    }

    private fun enterStageMaxBrightnessAndWakelock(result: MethodChannel.Result) {
        runOnUiThread {
            if (isDisposed || activity.isFinishing || activity.isDestroyed) {
                result.success(null)
                return@runOnUiThread
            }
            val window = activity.window
            val params = window.attributes
            if (!isBoosted) {
                savedBrightness = params.screenBrightness
                isBoosted = true
            }
            params.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_FULL
            window.attributes = params
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            result.success(null)
        }
    }

    private fun restoreBrightnessAndReleaseWakelock(result: MethodChannel.Result) {
        runOnUiThread {
            restoreOnMainThread()
            result.success(null)
        }
    }

    private fun openAppSettings(result: MethodChannel.Result) {
        runOnUiThread {
            runCatching {
                val intent = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${activity.packageName}"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                activity.startActivity(intent)
            }
            result.success(null)
        }
    }

    private fun restoreOnMainThread() {
        val window = activity.window ?: return
        if (isBoosted) {
            val params = window.attributes
            params.screenBrightness =
                savedBrightness ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            window.attributes = params
        }
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        savedBrightness = null
        isBoosted = false
    }

    private fun runOnUiThread(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }

    fun dispose() {
        if (isDisposed) return
        isDisposed = true
        channel.setMethodCallHandler(null)
        runOnUiThread {
            restoreOnMainThread()
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.ledstudio.app/display_hardware"
    }
}
