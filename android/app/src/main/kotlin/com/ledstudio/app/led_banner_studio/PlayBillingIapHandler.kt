package com.ledstudio.app.led_banner_studio

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Google Play Billing Library v7 implementation for `com.ledstudio.app/iap`.
 */
class PlayBillingIapHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, PurchasesUpdatedListener {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())

    private val billingClient: BillingClient = BillingClient.newBuilder(activity)
        .setListener(this)
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder().enableOneTimeProducts().build(),
        )
        .build()

    private val pendingConnections = mutableListOf<ConnectionRequest>()
    private var isConnecting = false
    private var isDisposed = false
    private var pendingPurchaseResult: SingleShotResult? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "purchaseLifetimePro" -> purchaseLifetimePro(result)
            "restorePurchases" -> restorePurchases(result)
            else -> result.notImplemented()
        }
    }

    private fun purchaseLifetimePro(result: MethodChannel.Result) {
        val shot = SingleShotResult(mainHandler, result)
        runOnUiThread {
            if (isDisposed) {
                shot.error("unavailable", "IAP handler is disposed.", null)
                return@runOnUiThread
            }
            if (pendingPurchaseResult != null) {
                shot.error("cancelled", "A purchase is already in progress.", null)
                return@runOnUiThread
            }
            pendingPurchaseResult = shot

            withConnectedClient(
                onReady = {
                    queryAndLaunchBillingFlow(shot)
                },
                onUnavailable = { message ->
                    if (pendingPurchaseResult === shot) {
                        pendingPurchaseResult = null
                    }
                    shot.error("unavailable", message, null)
                },
            )
        }
    }

    private fun queryAndLaunchBillingFlow(shot: SingleShotResult) {
        if (isDisposed || pendingPurchaseResult !== shot ||
            activity.isFinishing || activity.isDestroyed
        ) {
            if (pendingPurchaseResult === shot) {
                pendingPurchaseResult = null
            }
            shot.error("unavailable", "Activity is unavailable for billing.", null)
            return
        }

        val productParams = QueryProductDetailsParams.Product.newBuilder()
            .setProductId(LIFETIME_PRO_PRODUCT_ID)
            .setProductType(BillingClient.ProductType.INAPP)
            .build()
        val queryParams = QueryProductDetailsParams.newBuilder()
            .setProductList(listOf(productParams))
            .build()

        billingClient.queryProductDetailsAsync(queryParams) { billingResult, productDetailsList ->
            runOnUiThread {
                handleProductDetailsResponse(shot, billingResult, productDetailsList)
            }
        }
    }

    private fun handleProductDetailsResponse(
        shot: SingleShotResult,
        billingResult: BillingResult,
        productDetailsList: List<com.android.billingclient.api.ProductDetails>,
    ) {
        if (isDisposed || pendingPurchaseResult !== shot) {
            return
        }
        if (billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
            pendingPurchaseResult = null
            shot.error(
                "unavailable",
                billingResult.debugMessage.ifBlank {
                    "Unable to query Google Play product details."
                },
                null,
            )
            return
        }

        val details = productDetailsList.firstOrNull {
            it.productId == LIFETIME_PRO_PRODUCT_ID
        } ?: productDetailsList.firstOrNull()

        if (details == null) {
            pendingPurchaseResult = null
            shot.error(
                "unavailable",
                "Lifetime Pro product is not configured in Google Play.",
                null,
            )
            return
        }

        if (activity.isFinishing || activity.isDestroyed) {
            pendingPurchaseResult = null
            shot.error("unavailable", "Activity is unavailable for billing.", null)
            return
        }

        val flowParams = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(
                listOf(
                    BillingFlowParams.ProductDetailsParams.newBuilder()
                        .setProductDetails(details)
                        .build(),
                ),
            )
            .build()

        val launchResult = billingClient.launchBillingFlow(activity, flowParams)
        if (launchResult.responseCode != BillingClient.BillingResponseCode.OK) {
            pendingPurchaseResult = null
            when (launchResult.responseCode) {
                BillingClient.BillingResponseCode.USER_CANCELED -> {
                    shot.error("cancelled", "Purchase was cancelled.", null)
                }
                BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> {
                    queryAndAcknowledgeOwnedLifetimePro(shot)
                }
                else -> {
                    shot.error(
                        mapErrorCode(launchResult.responseCode),
                        launchResult.debugMessage.ifBlank {
                            "Failed to launch Google Play Billing flow."
                        },
                        null,
                    )
                }
            }
        }
    }

    private fun restorePurchases(result: MethodChannel.Result) {
        val shot = SingleShotResult(mainHandler, result)
        runOnUiThread {
            if (isDisposed) {
                shot.error("unavailable", "IAP handler is disposed.", null)
                return@runOnUiThread
            }
            withConnectedClient(
                onReady = {
                    queryAndAcknowledgeOwnedLifetimePro(shot)
                },
                onUnavailable = { message ->
                    shot.error("unavailable", message, null)
                },
            )
        }
    }

    override fun onPurchasesUpdated(
        billingResult: BillingResult,
        purchases: MutableList<Purchase>?,
    ) {
        runOnUiThread {
            val shot = pendingPurchaseResult
            pendingPurchaseResult = null

            if (isDisposed) {
                shot?.error("cancelled", "IAP handler disposed before purchase completed.", null)
                return@runOnUiThread
            }

            when (billingResult.responseCode) {
                BillingClient.BillingResponseCode.OK -> {
                    val matchingPurchase = purchases.orEmpty().firstOrNull { purchase ->
                        purchase.products.contains(LIFETIME_PRO_PRODUCT_ID)
                    }
                    if (matchingPurchase == null) {
                        shot?.success(false)
                        return@runOnUiThread
                    }
                    when (matchingPurchase.purchaseState) {
                        Purchase.PurchaseState.PURCHASED -> {
                            acknowledgeIfNeeded(matchingPurchase) {
                                shot?.success(true)
                            }
                        }
                        Purchase.PurchaseState.PENDING -> {
                            shot?.success(false)
                        }
                        else -> {
                            shot?.success(false)
                        }
                    }
                }
                BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> {
                    queryAndAcknowledgeOwnedLifetimePro(shot)
                }
                BillingClient.BillingResponseCode.USER_CANCELED -> {
                    shot?.error("cancelled", "Purchase was cancelled.", null)
                }
                else -> {
                    shot?.error(
                        mapErrorCode(billingResult.responseCode),
                        billingResult.debugMessage.ifBlank {
                            "Google Play purchase failed."
                        },
                        null,
                    )
                }
            }
        }
    }

    private fun queryAndAcknowledgeOwnedLifetimePro(shot: SingleShotResult?) {
        if (isDisposed) {
            shot?.error("unavailable", "IAP handler is disposed.", null)
            return
        }

        val params = QueryPurchasesParams.newBuilder()
            .setProductType(BillingClient.ProductType.INAPP)
            .build()

        billingClient.queryPurchasesAsync(params) { billingResult, purchases ->
            runOnUiThread {
                if (isDisposed) {
                    shot?.error("unavailable", "IAP handler is disposed.", null)
                    return@runOnUiThread
                }

                if (billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
                    shot?.error(
                        mapErrorCode(billingResult.responseCode),
                        billingResult.debugMessage.ifBlank {
                            "Failed to query Google Play purchases."
                        },
                        null,
                    )
                    return@runOnUiThread
                }

                val ownedPurchase = purchases.firstOrNull { purchase ->
                    purchase.purchaseState == Purchase.PurchaseState.PURCHASED &&
                        purchase.products.contains(LIFETIME_PRO_PRODUCT_ID)
                }

                if (ownedPurchase == null) {
                    shot?.success(false)
                } else {
                    acknowledgeIfNeeded(ownedPurchase) {
                        shot?.success(true)
                    }
                }
            }
        }
    }

    private fun acknowledgeIfNeeded(purchase: Purchase, onComplete: () -> Unit) {
        if (purchase.isAcknowledged || isDisposed) {
            onComplete()
            return
        }

        val params = AcknowledgePurchaseParams.newBuilder()
            .setPurchaseToken(purchase.purchaseToken)
            .build()

        billingClient.acknowledgePurchase(params) { _ ->
            runOnUiThread {
                onComplete()
            }
        }
    }

    private fun withConnectedClient(
        onReady: () -> Unit,
        onUnavailable: (String) -> Unit,
    ) {
        runOnUiThread {
            if (isDisposed) {
                onUnavailable("IAP handler is disposed.")
                return@runOnUiThread
            }
            if (billingClient.isReady) {
                onReady()
                return@runOnUiThread
            }

            pendingConnections.add(ConnectionRequest(onReady, onUnavailable))
            if (isConnecting) {
                return@runOnUiThread
            }

            isConnecting = true
            billingClient.startConnection(
                object : BillingClientStateListener {
                    override fun onBillingSetupFinished(billingResult: BillingResult) {
                        runOnUiThread {
                            handleBillingSetupFinished(billingResult)
                        }
                    }

                    override fun onBillingServiceDisconnected() {
                        runOnUiThread {
                            handleBillingServiceDisconnected()
                        }
                    }
                },
            )
        }
    }

    private fun handleBillingSetupFinished(billingResult: BillingResult) {
        isConnecting = false
        val queued = pendingConnections.toList()
        pendingConnections.clear()

        if (isDisposed) {
            queued.forEach { it.onUnavailable("IAP handler is disposed.") }
            return
        }

        if (billingResult.responseCode == BillingClient.BillingResponseCode.OK) {
            queued.forEach { it.onReady() }
        } else {
            val message = billingResult.debugMessage.ifBlank {
                "Google Play Billing is unavailable (code ${billingResult.responseCode})."
            }
            queued.forEach { it.onUnavailable(message) }
        }
    }

    private fun handleBillingServiceDisconnected() {
        isConnecting = false
        if (pendingConnections.isNotEmpty()) {
            val queued = pendingConnections.toList()
            pendingConnections.clear()
            queued.forEach {
                it.onUnavailable("Google Play Billing service disconnected.")
            }
        }
    }

    private fun mapErrorCode(responseCode: Int): String = when (responseCode) {
        BillingClient.BillingResponseCode.USER_CANCELED -> "cancelled"
        BillingClient.BillingResponseCode.BILLING_UNAVAILABLE,
        BillingClient.BillingResponseCode.SERVICE_UNAVAILABLE,
        BillingClient.BillingResponseCode.FEATURE_NOT_SUPPORTED,
        BillingClient.BillingResponseCode.SERVICE_DISCONNECTED,
        BillingClient.BillingResponseCode.NETWORK_ERROR -> "unavailable"
        else -> "purchase_failed"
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

        val activePurchase = pendingPurchaseResult
        pendingPurchaseResult = null
        activePurchase?.error("cancelled", "IAP handler disposed before purchase completed.", null)

        val queued = pendingConnections.toList()
        pendingConnections.clear()
        queued.forEach { it.onUnavailable("IAP handler is disposed.") }

        isConnecting = false
        billingClient.endConnection()
    }

    private data class ConnectionRequest(
        val onReady: () -> Unit,
        val onUnavailable: (String) -> Unit,
    )

    private class SingleShotResult(
        private val mainHandler: Handler,
        delegate: MethodChannel.Result,
    ) {
        private var pending: MethodChannel.Result? = delegate
        private val completed = AtomicBoolean(false)

        fun success(value: Any?) {
            if (!completed.compareAndSet(false, true)) return
            postToMain {
                pending?.success(value)
                pending = null
            }
        }

        fun error(code: String, message: String?, details: Any? = null) {
            if (!completed.compareAndSet(false, true)) return
            postToMain {
                pending?.error(code, message, details)
                pending = null
            }
        }

        private fun postToMain(block: () -> Unit) {
            if (Looper.myLooper() == Looper.getMainLooper()) {
                block()
            } else {
                mainHandler.post(block)
            }
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.ledstudio.app/iap"
        private const val LIFETIME_PRO_PRODUCT_ID = "com.ledstudio.app.lifetime_pro"
    }
}
