package com.giladtamam.zigdash

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * ZigDash Pro through Google Play Billing (docs/design/history-2.7.md), in
 * the Play build only: the foss build has a stub and no billing library.
 * The purchase and acknowledgement rules live in [PurchaseFlow]
 * (docs/design/pro-billing-fixes.md); this class wires them to Play.
 *
 * Channel "zigdash/billing", answers as in the plan's contract:
 *  - status -> unlocked | unlocked_unacked | pending | locked |
 *              unavailable[:code] | error[:code]
 *  - offer  -> what Play sells Pro for now: price, priceMicros, currency,
 *              and during a discount offer fullPriceMicros, percent, endMs
 *              and offerId (3.4.4); null when unknown
 *  - buy    -> a status answer, or cancelled | changed (the price shown is
 *              no longer what Play sells: nothing was launched) | busy
 *  - settle -> answers a buy that still waits from a fresh status
 *  - token  -> the purchase token of an owned Pro, "" if none
 * Kotlin to Dart: statusChanged (unlocked, unlocked_unacked, pending or
 * locked, once Play confirmed it) and ackFailed (a Play code name).
 *
 * Nothing is stored by ZigDash: Play's own purchase record is the truth, and
 * a purchase restores on a new device by asking Play again.
 */
class ProBilling private constructor(activity: Activity, messenger: BinaryMessenger) :
    PurchasesUpdatedListener, AutoCloseable {

    private val main = Handler(Looper.getMainLooper())
    private var activity: Activity? = activity
    private var closed = false
    private var channel: MethodChannel? = MethodChannel(messenger, CHANNEL)

    // The application's context: the client outlives no activity, but
    // never holds one either.
    private val client: BillingClient = BillingClient.newBuilder(activity.applicationContext)
        .setListener(this)
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder().enableOneTimeProducts().build()
        )
        .enableAutoServiceReconnection()
        .build()

    private val flow = PurchaseFlow(
        play = object : PlayBilling<ProductDetails> {
            override fun isReady() = client.isReady

            override fun startConnection(onSetup: (Int) -> Unit, onDisconnect: () -> Unit) =
                client.startConnection(object : BillingClientStateListener {
                    override fun onBillingSetupFinished(r: BillingResult) = onSetup(r.responseCode)
                    override fun onBillingServiceDisconnected() = onDisconnect()
                })

            override fun queryPurchases(done: (Int, List<OwnedPurchase>) -> Unit) =
                client.queryPurchasesAsync(
                    QueryPurchasesParams.newBuilder()
                        .setProductType(BillingClient.ProductType.INAPP).build()
                ) { r, purchases -> done(r.responseCode, own(purchases)) }

            override fun queryProduct(done: (Int, ProductDetails?) -> Unit) =
                product(done)

            override fun priceChanged(product: ProductDetails, offerId: String?, priceMicros: Long?): Boolean {
                val now = current(product)
                val nowId = if (now?.discountDisplayInfo != null) now.offerId else null
                return priceMicros != null &&
                    (now == null || now.priceAmountMicros != priceMicros || nowId != offerId)
            }

            override fun launch(product: ProductDetails): Int {
                val a = activity
                if (closed || a == null || a.isFinishing || a.isDestroyed) {
                    return PurchaseFlow.ACTIVITY_GONE
                }
                val one = BillingFlowParams.ProductDetailsParams.newBuilder()
                    .setProductDetails(product)
                // Play's new product model wants the token of the option
                // being bought; the old single-offer answer has none to give.
                val token = current(product)?.offerToken
                if (!product.oneTimePurchaseOfferDetailsList.isNullOrEmpty() &&
                    !token.isNullOrEmpty()
                ) {
                    one.setOfferToken(token)
                }
                val params = BillingFlowParams.newBuilder().setProductDetailsParamsList(
                    listOf(one.build())
                ).build()
                return try {
                    client.launchBillingFlow(a, params).responseCode
                } catch (_: Exception) {
                    PurchaseFlow.LAUNCH_FAILED
                }
            }

            override fun acknowledge(token: String, done: (Int) -> Unit) =
                client.acknowledgePurchase(
                    AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build()
                ) { r -> done(r.responseCode) }
        },
        post = { main.post(it) },
        schedule = { ms, block ->
            val r = Runnable(block)
            main.postDelayed(r, ms)
            ({ main.removeCallbacks(r) })
        },
        send = { method, value -> channel?.invokeMethod(method, value) },
    )

    init {
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> flow.status { reply(result, it) }
                "buy" -> flow.buy(
                    call.argument<String>("offerId"),
                    call.argument<Number>("priceMicros")?.toLong(),
                ) { reply(result, it) }
                "settle" -> {
                    flow.settle()
                    result.success(null)
                }
                "offer" -> offer { o -> main.post { reply(result, o) } }
                "token" -> token { t -> main.post { reply(result, t) } }
                else -> result.notImplemented()
            }
        }
    }

    /** Answers a Dart call; a channel torn down meanwhile is no crash. */
    private fun reply(result: MethodChannel.Result, value: Any?) {
        try {
            result.success(value)
        } catch (_: Exception) {
        }
    }

    private fun own(purchases: List<Purchase>?): List<OwnedPurchase> =
        purchases.orEmpty().filter { PRODUCT in it.products }
            .map { OwnedPurchase(it.purchaseToken, it.purchaseState, it.isAcknowledged) }

    private fun product(block: (Int, ProductDetails?) -> Unit) {
        val params = QueryProductDetailsParams.newBuilder().setProductList(
            listOf(
                QueryProductDetailsParams.Product.newBuilder()
                    .setProductId(PRODUCT)
                    .setProductType(BillingClient.ProductType.INAPP)
                    .build()
            )
        ).build()
        client.queryProductDetailsAsync(params) { r, details ->
            block(
                r.responseCode,
                if (r.responseCode == BillingClient.BillingResponseCode.OK)
                    details.productDetailsList.firstOrNull()
                else null,
            )
        }
    }

    /**
     * The way Pro is sold to this user right now: a discount offer whose
     * time window holds, else the plain buy option. A rental is not Pro.
     * Null when Play lists nothing this app can sell.
     */
    private fun current(details: ProductDetails): ProductDetails.OneTimePurchaseOfferDetails? {
        val all = details.oneTimePurchaseOfferDetailsList
            ?.filter { it.rentalDetails == null }
            .orEmpty()
        if (all.isEmpty()) return details.oneTimePurchaseOfferDetails
        val now = System.currentTimeMillis()
        val discounted = all.filter { o ->
            val w = o.validTimeWindow
            o.discountDisplayInfo != null && o.fullPriceMicros != null &&
                (w == null || (now >= (w.startTimeMillis ?: Long.MIN_VALUE) &&
                    now < (w.endTimeMillis ?: Long.MAX_VALUE)))
        }
        return discounted.minByOrNull { it.priceAmountMicros }
            ?: all.firstOrNull { it.discountDisplayInfo == null }
            ?: all.first()
    }

    /** Pro's price for this user, with the sale's details during one. */
    private fun offer(done: (Map<String, Any?>?) -> Unit) = flow.connected { code ->
        if (code != BillingClient.BillingResponseCode.OK) {
            done(null)
            return@connected
        }
        product { _, details ->
            val o = details?.let(::current)
            if (o == null) {
                done(null)
                return@product
            }
            val sale = o.discountDisplayInfo != null && o.fullPriceMicros != null
            done(
                mapOf(
                    "price" to o.formattedPrice,
                    "priceMicros" to o.priceAmountMicros,
                    "currency" to o.priceCurrencyCode,
                    "fullPriceMicros" to if (sale) o.fullPriceMicros else null,
                    "percent" to if (sale) o.discountDisplayInfo?.percentageDiscount else null,
                    "endMs" to if (sale) o.validTimeWindow?.endTimeMillis else null,
                    "offerId" to if (sale) o.offerId else null,
                )
            )
        }
    }

    /** The purchase token of an owned Pro, for the ZigDash relay (3.1); "" if none. */
    private fun token(done: (String) -> Unit) = flow.connected { code ->
        if (code != BillingClient.BillingResponseCode.OK) {
            done("")
            return@connected
        }
        client.queryPurchasesAsync(
            QueryPurchasesParams.newBuilder()
                .setProductType(BillingClient.ProductType.INAPP).build()
        ) { r, purchases ->
            val owned = purchases.firstOrNull {
                PRODUCT in it.products && it.purchaseState == Purchase.PurchaseState.PURCHASED
            }
            done(if (r.responseCode == BillingClient.BillingResponseCode.OK && owned != null) owned.purchaseToken else "")
        }
    }

    override fun onPurchasesUpdated(r: BillingResult, purchases: MutableList<Purchase>?) =
        flow.onPurchasesUpdated(r.responseCode, own(purchases))

    /**
     * The engine is going: timers stop, a waiting buy is answered `error`,
     * the channel is dropped and Play's connection ends.
     */
    override fun close() {
        if (closed) return
        closed = true
        flow.dispose()
        channel?.setMethodCallHandler(null)
        channel = null
        activity = null
        try {
            client.endConnection()
        } catch (_: Exception) {
        }
    }

    companion object {
        const val CHANNEL = "zigdash/billing"
        const val PRODUCT = "zigdash_pro"

        /** Wires Pro for this engine; close it when the engine goes. */
        fun register(activity: Activity, messenger: BinaryMessenger): AutoCloseable =
            ProBilling(activity, messenger)
    }
}
