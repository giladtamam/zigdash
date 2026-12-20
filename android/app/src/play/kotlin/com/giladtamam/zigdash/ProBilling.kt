package com.giladtamam.zigdash

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.InAppMessageParams
import com.android.billingclient.api.InAppMessageResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * ZigDash Plus and today's Pro through Google Play Billing
 * (docs/design/pro-subscription.md), in the Play build only: the foss build
 * has a stub and no billing library. The purchase and acknowledgement rules
 * live in [PurchaseFlow] (docs/design/pro-billing-fixes.md); this class
 * wires them to Play.
 *
 * Two products give everything: `zigdash_pro` (one-time, no longer sold,
 * owned for good) and the subscription `zigdash_plus` with the base plans
 * `month` and `year`. Only Plus is sold; the owner wins when both are held.
 *
 * Channel "zigdash/billing", answers as in the plans' contract:
 *  - status -> unlocked | unlocked_unacked | pending | locked |
 *              unavailable[:code] | error[:code]; the one-time purchases
 *              are asked first, then the subscription, and a failed query
 *              is `error`, never `locked`
 *  - plan   -> owner | plus | none | error
 *  - offer  -> {month: {...}, year: {...}}, each base plan Play sells this
 *              account: price, priceMicros, currency, period (ISO 8601) and
 *              trialDays when this account may still take the free trial;
 *              a plan Play doesn't list is absent; null when unknown
 *  - buy    -> {plan: month | year}: a status answer, or cancelled | busy
 *  - settle -> answers a buy that still waits from a fresh status
 *  - token    -> the owner's purchase token, else the subscription's, "" if none
 *  - purchase -> {token, product} for the same winning purchase, null if none
 *  - messages -> Play's own "fix your payment" message, for everyone who
 *              is not an owner (called when the app comes back)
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
            // A subscription's first payment may wait too.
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
                purchases(BillingClient.ProductType.INAPP, PurchaseFlow.PRO, done)

            override fun querySubscriptions(done: (Int, List<OwnedPurchase>) -> Unit) =
                purchases(BillingClient.ProductType.SUBS, PurchaseFlow.PLUS, done)

            override fun queryProduct(done: (Int, ProductDetails?) -> Unit) =
                product(done)

            override fun launch(product: ProductDetails, plan: String): Int {
                val a = activity
                if (closed || a == null || a.isFinishing || a.isDestroyed) {
                    return PurchaseFlow.ACTIVITY_GONE
                }
                val offer = PurchaseFlow.choose(offers(product, plan))
                    ?: return PurchaseFlow.ITEM_UNAVAILABLE
                val params = BillingFlowParams.newBuilder().setProductDetailsParamsList(
                    listOf(
                        BillingFlowParams.ProductDetailsParams.newBuilder()
                            .setProductDetails(product)
                            .setOfferToken(offer.token)
                            .build()
                    )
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

            override fun showMessages(changed: () -> Unit) {
                val a = activity
                if (closed || a == null || a.isFinishing || a.isDestroyed) return
                try {
                    client.showInAppMessages(
                        a,
                        InAppMessageParams.newBuilder()
                            .addInAppMessageCategoryToShow(
                                InAppMessageParams.InAppMessageCategoryId.TRANSACTIONAL
                            ).build(),
                    ) { r ->
                        if (r.responseCode ==
                            InAppMessageResult.InAppMessageResponseCode.SUBSCRIPTION_STATUS_UPDATED
                        ) {
                            changed()
                        }
                    }
                } catch (_: Exception) {
                }
            }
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
                "plan" -> flow.plan { reply(result, it) }
                "buy" -> flow.buy(call.argument<String>("plan")) { reply(result, it) }
                "messages" -> {
                    flow.messages()
                    result.success(null)
                }
                "settle" -> {
                    flow.settle()
                    result.success(null)
                }
                "offer" -> offer { o -> main.post { reply(result, o) } }
                "token" -> flow.token { reply(result, it) }
                "purchase" -> flow.purchase { p ->
                    reply(result, if (p == null) null else mapOf("token" to p.token, "product" to p.product))
                }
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

    /** Our two products' purchases, each named by its product. */
    private fun own(purchases: List<Purchase>?): List<OwnedPurchase> =
        purchases.orEmpty().mapNotNull { p ->
            val product = PRODUCTS.firstOrNull { it in p.products } ?: return@mapNotNull null
            OwnedPurchase(p.purchaseToken, p.purchaseState, p.isAcknowledged, product)
        }

    private fun purchases(type: String, product: String, done: (Int, List<OwnedPurchase>) -> Unit) =
        client.queryPurchasesAsync(
            QueryPurchasesParams.newBuilder().setProductType(type).build()
        ) { r, purchases -> done(r.responseCode, own(purchases).filter { it.product == product }) }

    /** The Plus product: the only one sold. */
    private fun product(block: (Int, ProductDetails?) -> Unit) {
        val params = QueryProductDetailsParams.newBuilder().setProductList(
            listOf(
                QueryProductDetailsParams.Product.newBuilder()
                    .setProductId(PurchaseFlow.PLUS)
                    .setProductType(BillingClient.ProductType.SUBS)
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

    /** What Play lists for base plan [plan] to this account. */
    private fun offers(details: ProductDetails, plan: String): List<PlanOffer> =
        details.subscriptionOfferDetails.orEmpty().filter { it.basePlanId == plan }.map { o ->
            PlanOffer(
                o.offerToken,
                o.offerId,
                o.pricingPhases.pricingPhaseList.map {
                    PlanPhase(
                        it.priceAmountMicros, it.billingPeriod, it.billingCycleCount,
                        it.formattedPrice, it.priceCurrencyCode,
                    )
                },
            )
        }

    /** The two base plans as Play sells them to this account now. */
    private fun offer(done: (Map<String, Any?>?) -> Unit) = flow.connected { code ->
        if (code != BillingClient.BillingResponseCode.OK) {
            done(null)
            return@connected
        }
        product { _, details ->
            if (details == null) {
                done(null)
                return@product
            }
            val plans = PurchaseFlow.PLANS.mapNotNull { plan ->
                val o = PurchaseFlow.choose(offers(details, plan)) ?: return@mapNotNull null
                val price = PurchaseFlow.recurring(o) ?: return@mapNotNull null
                plan to mapOf(
                    "price" to price.formattedPrice,
                    "priceMicros" to price.priceMicros,
                    "currency" to price.currency,
                    "period" to price.period,
                    "trialDays" to PurchaseFlow.trialDays(o),
                )
            }.toMap()
            done(plans.ifEmpty { null })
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
        val PRODUCTS = listOf(PurchaseFlow.PRO, PurchaseFlow.PLUS)

        /** Wires Pro for this engine; close it when the engine goes. */
        fun register(activity: Activity, messenger: BinaryMessenger): AutoCloseable =
            ProBilling(activity, messenger)
    }
}
