package com.ledstudio.app.led_banner_studio

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Clean unavailable stub for Google Play Billing (`com.ledstudio.app/iap`)
 * until Play Billing SDK is provisioned.
 */
class IapHandler(
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "purchaseLifetimePro", "restorePurchases" -> {
                result.error(
                    "unavailable",
                    "In-app purchases are not configured in this Android build.",
                    null,
                )
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        private const val CHANNEL_NAME = "com.ledstudio.app/iap"
    }
}

/**
 * Clean no-fill stub for rewarded ads (`com.ledstudio.app/ads`)
 * until AdMob SDK is provisioned.
 */
class AdsHandler(
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initialize" -> result.success(null)
            "preloadRewardedAd" -> result.success(false)
            "showRewardedAd" -> result.success("no_fill")
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        private const val CHANNEL_NAME = "com.ledstudio.app/ads"
    }
}
