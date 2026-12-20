package com.giladtamam.zigdash

/**
 * A purchase as Play reports it (Play's own state codes): today's one-time
 * Pro ([PurchaseFlow.PRO]) or a ZigDash Plus subscription ([PurchaseFlow.PLUS]).
 */
data class OwnedPurchase(
    val token: String,
    val state: Int,
    val acknowledged: Boolean,
    val product: String = PurchaseFlow.PRO,
)

/** One pricing phase of a subscription offer, as Play lists it. */
data class PlanPhase(
    val priceMicros: Long,
    /** ISO 8601: `P1M`, `P1Y`, `P1W`, `P7D`. */
    val period: String,
    val cycles: Int,
    val formattedPrice: String,
    val currency: String,
)

/** One way Play sells a base plan to this account; [offerId] is null for the plain base plan. */
data class PlanOffer(val token: String, val offerId: String?, val phases: List<PlanPhase>)

/**
 * The Play Billing calls [PurchaseFlow] makes, with plain Int codes. The
 * Play build wires them to `BillingClient` (src/play/.../ProBilling.kt);
 * the JVM tests use a fake. Callbacks may come on any thread: the flow
 * posts each one to the main thread before it reads its state.
 */
interface PlayBilling<P> {
    fun isReady(): Boolean
    fun startConnection(onSetup: (Int) -> Unit, onDisconnect: () -> Unit)

    /** Today's one-time Pro (`zigdash_pro`, INAPP) purchases only. */
    fun queryPurchases(done: (Int, List<OwnedPurchase>) -> Unit)

    /** ZigDash Plus (`zigdash_plus`, SUBS) purchases only. */
    fun querySubscriptions(done: (Int, List<OwnedPurchase>) -> Unit)

    /** The Plus product (the only one sold), or null when Play lists none. */
    fun queryProduct(done: (Int, P?) -> Unit)

    /**
     * Opens Play's sheet for base plan [plan] (`month` or `year`) with the
     * offer token [PurchaseFlow.choose] picks; Play's code,
     * [PurchaseFlow.ITEM_UNAVAILABLE] when Play lists no such plan, or
     * [PurchaseFlow.ACTIVITY_GONE] / [PurchaseFlow.LAUNCH_FAILED].
     */
    fun launch(product: P, plan: String): Int
    fun acknowledge(token: String, done: (Int) -> Unit)

    /**
     * Play's own transactional message ("fix your payment"); Play shows
     * nothing when there is nothing to fix. [changed] is called when Play
     * says the subscription's status changed through it.
     */
    fun showMessages(changed: () -> Unit)
}

/**
 * The purchase and acknowledgement state machine
 * (docs/design/pro-billing-fixes.md, items 2–6 and 8) for the two ways to
 * hold everything (docs/design/pro-subscription.md): today's one-time Pro,
 * which is no longer sold and whose owner always wins, and the ZigDash Plus
 * subscription, the only thing [buy] sells. Pure: no Android and
 * no billing library, so both flavours build it and its JVM tests.
 *
 * Everything runs on one thread ([post] is the main thread's post, timers
 * from [schedule] fire there too): one purchase at a time, one connection
 * attempt at a time, and the acknowledgements in flight. Answers are the
 * words of the contract (`unlocked`, `unlocked_unacked`, `pending`,
 * `locked`, `unavailable[:code]`, `error[:code]`, `cancelled`, `busy`); [send] carries `statusChanged` and `ackFailed` to Dart.
 */
class PurchaseFlow<P>(
    private val play: PlayBilling<P>,
    private val post: (() -> Unit) -> Unit,
    private val schedule: (Long, () -> Unit) -> (() -> Unit),
    private val send: (String, String) -> Unit,
) {
    private var disposed = false

    // Timers still waiting, so closing can cancel them all.
    private val timers = mutableMapOf<Int, () -> Unit>()
    private var timerNo = 0

    private fun later(ms: Long, block: () -> Unit): () -> Unit {
        val id = ++timerNo
        val cancel = schedule(ms) {
            if (timers.remove(id) != null && !disposed) block()
        }
        timers[id] = cancel
        return {
            timers.remove(id)?.invoke()
        }
    }

    /** A Play callback, on the main thread, and never after closing. */
    private fun onMain(block: () -> Unit) = post { if (!disposed) block() }

    // --- One connection -------------------------------------------------

    private var attempt = 0
    private var connecting = false
    private val waiting = mutableListOf<(Int) -> Unit>()
    private var connectLimit: (() -> Unit)? = null

    /**
     * Runs [block] with Play's setup code ([OK] when connected). Callers
     * queue behind one `startConnection`; an attempt silent for
     * [CONNECT_LIMIT_MS] answers [NO_CONNECTION], and the next caller starts
     * a new numbered attempt. A late answer from an older attempt is ignored.
     */
    fun connected(block: (Int) -> Unit) {
        if (disposed) return
        if (play.isReady()) {
            block(OK)
            return
        }
        waiting += block
        if (connecting) return
        connecting = true
        val n = ++attempt
        connectLimit = later(CONNECT_LIMIT_MS) { endAttempt(n, NO_CONNECTION) }
        start(n)
    }

    private fun start(n: Int) = play.startConnection(
        onSetup = { code -> onMain { setupFinished(n, code) } },
        onDisconnect = { onMain { endAttempt(n, SERVICE_DISCONNECTED) } },
    )

    /**
     * Billing 8 answers DEVELOPER_ERROR ("already in the process of
     * connecting") when its own automatic reconnection is under way: look
     * again shortly, within the same attempt and its time limit.
     */
    private fun setupFinished(n: Int, code: Int) {
        if (code != DEVELOPER_ERROR || n != attempt || !connecting) {
            endAttempt(n, code)
            return
        }
        later(CONNECTING_AGAIN_MS) {
            if (n != attempt || !connecting) return@later
            if (play.isReady()) endAttempt(n, OK) else start(n)
        }
    }

    private fun endAttempt(n: Int, code: Int) {
        if (n != attempt || !connecting) return
        connecting = false
        connectLimit?.invoke()
        connectLimit = null
        val callers = waiting.toList()
        waiting.clear()
        callers.forEach { it(code) }
    }

    // --- Status ---------------------------------------------------------

    /**
     * What this account holds: Play's code, then the one-time Pro purchases
     * and the Plus ones. The one-time query comes first, and its failure ends
     * it: an owner must never read as "nothing held" because Play hiccuped.
     * With an owned Pro the subscriptions aren't asked at all ([plus] empty).
     */
    private fun held(done: (code: Int, pro: List<OwnedPurchase>, plus: List<OwnedPurchase>) -> Unit) =
        play.queryPurchases { qc, pro ->
            onMain {
                if (qc != OK || pro.any { it.state == PURCHASED }) {
                    done(qc, if (qc == OK) pro else emptyList(), emptyList())
                    return@onMain
                }
                play.querySubscriptions { sc, plus ->
                    onMain { done(sc, pro, if (sc == OK) plus else emptyList()) }
                }
            }
        }

    /**
     * Owned (acknowledged or not), pending, for sale, or why not. A failed
     * purchase query is `error` (or `unavailable`), never `locked`.
     */
    fun status(done: (String) -> Unit) = connected { code ->
        if (code != OK) {
            done(failure(code))
            return@connected
        }
        held { qc, pro, plus ->
            if (qc != OK) {
                done(failure(qc))
                return@held
            }
            // The owner's purchase first: it wins when both are held.
            val all = pro + plus
            val bought = all.filter { it.state == PURCHASED }
            when {
                bought.isNotEmpty() -> {
                    bought.drop(1).forEach { acknowledge(it) {} }
                    acknowledge(bought.first(), done)
                }
                all.any { it.state == PENDING } -> done(A_PENDING)
                else -> play.queryProduct { pc, p ->
                    onMain { done(productFailure(pc, p) ?: A_LOCKED) }
                }
            }
        }
    }

    /**
     * How everything is held: `owner` (today's Pro, for good), `plus` (the
     * subscription), `none`, or `error` when Play couldn't be asked. Owner
     * wins when both are held.
     */
    fun plan(done: (String) -> Unit) = connected { code ->
        if (code != OK) {
            done(P_ERROR)
            return@connected
        }
        held { qc, pro, plus ->
            done(
                when {
                    qc != OK -> P_ERROR
                    pro.any { it.state == PURCHASED } -> P_OWNER
                    plus.any { it.state == PURCHASED } -> P_PLUS
                    else -> P_NONE
                }
            )
        }
    }

    /**
     * The owner's purchase, else the subscription's, with its product id;
     * null when none or unknown.
     */
    fun purchase(done: (OwnedPurchase?) -> Unit) = connected { code ->
        if (code != OK) {
            done(null)
            return@connected
        }
        held { qc, pro, plus ->
            val p = if (qc != OK) null else
                pro.firstOrNull { it.state == PURCHASED } ?: plus.firstOrNull { it.state == PURCHASED }
            done(p)
        }
    }

    /** The owner's purchase token, else the subscription's; "" when none or unknown. */
    fun token(done: (String) -> Unit) = purchase { done(it?.token ?: "") }

    /**
     * The app came back: Play's own payment message, for everyone who is not
     * an owner (a plan on hold is no longer listed as a purchase, so this is
     * not only for subscribers). Nothing when the one-time query fails.
     */
    fun messages() = connected { code ->
        if (code != OK) return@connected
        play.queryPurchases { qc, pro ->
            onMain {
                if (qc != OK || pro.any { it.state == PURCHASED }) return@onMain
                play.showMessages {
                    onMain {
                        status { s -> if (plain(s) in STATUS_CHANGED) send(STATUS_CHANGED_METHOD, s) }
                    }
                }
            }
        }
    }

    // --- One purchase ---------------------------------------------------

    private class Buy(val n: Int, val reply: (String) -> Unit) {
        var limit: (() -> Unit)? = null
        var launched = false

        /** The purchase is being resolved (acknowledgement or status running). */
        var resolving = false
    }

    private var buy: Buy? = null
    private var buyNo = 0

    /** Whether a purchase is open. */
    val buying: Boolean get() = buy != null

    /**
     * Opens Play's sheet for the Plus base plan [plan] (`month` or `year`).
     * Answers once, through [finishBuy]: `busy` while another purchase is
     * open, `error:timeout` when connecting and asking Play take over
     * [BUY_LIMIT_MS]. Play is asked what is held first: someone who already
     * holds Pro or Plus gets that status and no sheet, and when Play can't
     * say, nothing is sold.
     */
    fun buy(plan: String?, reply: (String) -> Unit) {
        if (disposed) {
            reply(error(ACTIVITY_GONE))
            return
        }
        if (buy != null) {
            reply(A_BUSY)
            return
        }
        if (plan !in PLANS) {
            reply(failure(ITEM_UNAVAILABLE))
            return
        }
        val b = Buy(++buyNo, reply)
        buy = b
        b.limit = later(BUY_LIMIT_MS) { if (!b.launched) finishBuy(b, error(TIMEOUT)) }
        connected { code ->
            if (!waits(b.n)) return@connected
            if (code != OK) {
                finishBuy(b, failure(code))
                return@connected
            }
            held { qc, pro, plus ->
                if (!waits(b.n)) return@held
                if (qc != OK) {
                    finishBuy(b, failure(qc))
                    return@held
                }
                if ((pro + plus).any { it.state == PURCHASED || it.state == PENDING }) {
                    // Already held or waiting: its status, and no sheet.
                    status { s -> finishBuy(b, s) }
                    return@held
                }
                play.queryProduct { pc, p ->
                    onMain {
                        // A buy already settled never opens a sheet.
                        if (!waits(b.n)) return@onMain
                        val failed = productFailure(pc, p)
                        if (failed != null) {
                            finishBuy(b, failed)
                            return@onMain
                        }
                        b.limit?.invoke()
                        b.limit = null
                        b.launched = true
                        val rc = play.launch(p!!, plan!!)
                        if (rc != OK) afterPurchase(rc, emptyList())
                    }
                }
            }
        }
    }

    private fun waits(n: Int) = buy?.n == n

    /** Answers [b] once and frees the purchase; a second call does nothing. */
    private fun finishBuy(b: Buy, answer: String) {
        if (buy !== b) return
        buy = null
        b.limit?.invoke()
        b.limit = null
        b.reply(answer)
    }

    /** Play's `onPurchasesUpdated`, with Pro's and Plus's purchases only. */
    fun onPurchasesUpdated(code: Int, purchases: List<OwnedPurchase>) =
        onMain { afterPurchase(code, purchases) }

    private fun afterPurchase(code: Int, list: List<OwnedPurchase>) {
        val b = buy
        fun deliver(answer: String) {
            if (b != null && buy === b) {
                finishBuy(b, answer)
            } else if (plain(answer) in STATUS_CHANGED) {
                // No buy waits: only what Play confirmed goes on.
                send(STATUS_CHANGED_METHOD, answer)
            }
        }
        // Status, capped while a buy waits on it: settle stands down while
        // the purchase is resolved, so this must always end.
        fun fromStatus(map: (String) -> String) {
            b?.resolving = true
            val cap = if (b != null) later(SETTLE_LIMIT_MS) { finishBuy(b, error(TIMEOUT)) } else null
            status { s ->
                cap?.invoke()
                deliver(map(s))
            }
        }
        val bought = list.firstOrNull { it.state == PURCHASED }
        when {
            code == OK && bought != null -> {
                b?.resolving = true
                acknowledge(bought, ::deliver)
            }
            code == OK && list.any { it.state == PENDING } -> deliver(A_PENDING)
            code == USER_CANCELED -> deliver(A_CANCELLED)
            // Owned or pending: status tells them apart. A `locked` here is
            // Play disagreeing with itself: nothing is removed.
            code == ITEM_ALREADY_OWNED ->
                fromStatus { s -> if (s == A_LOCKED) error(ITEM_ALREADY_OWNED) else s }
            code == OK -> fromStatus { it }
            else -> deliver(failure(code))
        }
    }

    /**
     * Dart came back without an answer: a buy that still waits and isn't
     * being resolved is answered from a fresh status, or `error:timeout`
     * after [SETTLE_LIMIT_MS].
     */
    fun settle() {
        val b = buy ?: return
        if (b.resolving) return
        b.resolving = true
        val cap = later(SETTLE_LIMIT_MS) { finishBuy(b, error(TIMEOUT)) }
        status { s ->
            cap()
            if (buy === b) {
                finishBuy(b, s)
            } else if (plain(s) in STATUS_CHANGED) {
                // The cap answered first: what Play confirmed still goes on.
                send(STATUS_CHANGED_METHOD, s)
            }
        }
    }

    // --- Acknowledgement ------------------------------------------------

    private class Ack(val token: String, var waiters: MutableList<(String) -> Unit>?) {
        var tries = 0
        var open: Int? = null
        var attempts = 0
        var cap: (() -> Unit)? = null
        var retry: (() -> Unit)? = null
    }

    private val acks = mutableMapOf<String, Ack>()
    private val acked = mutableSetOf<String>()
    private val ackFailedSent = mutableSetOf<String>()

    /**
     * Acknowledges [p] (Play refunds a purchase not acknowledged in three
     * days). [done] gets `unlocked` once Play confirms, or `unlocked_unacked`
     * on a failure or after [ACK_LIMIT_MS], whichever comes first; passing
     * failures are retried after [ACK_RETRY_MS] alone.
     */
    fun acknowledge(p: OwnedPurchase, done: (String) -> Unit) {
        if (p.acknowledged || p.token in acked) {
            done(A_UNLOCKED)
            return
        }
        val a = acks[p.token]
        if (a != null) {
            val w = a.waiters
            if (w != null) w += done else done(A_UNLOCKED_UNACKED)
            return
        }
        val fresh = Ack(p.token, mutableListOf(done))
        acks[p.token] = fresh
        sendAck(fresh)
    }

    private fun sendAck(a: Ack) {
        val n = ++a.attempts
        a.open = n
        a.cap = later(ACK_LIMIT_MS) { ackAnswered(a, n, TIMEOUT) }
        connected { code ->
            if (code != OK) {
                // A failed connection is always tried again.
                ackAnswered(a, n, if (ackRetried(code)) code else NO_CONNECTION)
                return@connected
            }
            play.acknowledge(a.token) { c -> onMain { ackAnswered(a, n, c) } }
        }
    }

    private fun ackAnswered(a: Ack, n: Int, code: Int) {
        if (code == OK) {
            // Late or not, Play said yes.
            if (!acked.add(a.token)) return
            if (acks[a.token] === a) acks.remove(a.token)
            a.cap?.invoke()
            a.retry?.invoke()
            a.open = null
            val w = a.waiters
            a.waiters = null
            if (w != null) w.forEach { it(A_UNLOCKED) } else send(STATUS_CHANGED_METHOD, A_UNLOCKED)
            return
        }
        if (acks[a.token] !== a || a.open != n) return
        a.open = null
        a.cap?.invoke()
        a.cap = null
        val w = a.waiters
        a.waiters = null
        w?.forEach { it(A_UNLOCKED_UNACKED) }
        if (ackRetried(code) && a.tries < ACK_RETRY_MS.size) {
            a.retry = later(ACK_RETRY_MS[a.tries++]) {
                a.retry = null
                if (acks[a.token] === a) sendAck(a)
            }
        } else {
            acks.remove(a.token)
            if (ackFailedSent.add(a.token)) send(ACK_FAILED_METHOD, codeName(code))
        }
    }

    // --- Closing --------------------------------------------------------

    /** Cancels every timer, answers a waiting buy `error`, and stops. */
    fun dispose() {
        if (disposed) return
        val b = buy
        timers.values.toList().forEach { it() }
        timers.clear()
        buy = null
        waiting.clear()
        connecting = false
        acks.clear()
        disposed = true
        b?.reply(error(ACTIVITY_GONE))
    }

    companion object {
        // Play's BillingResponseCode values (checked by BillingCodesTest).
        const val SERVICE_TIMEOUT = -3
        const val FEATURE_NOT_SUPPORTED = -2
        const val SERVICE_DISCONNECTED = -1
        const val OK = 0
        const val USER_CANCELED = 1
        const val SERVICE_UNAVAILABLE = 2
        const val BILLING_UNAVAILABLE = 3
        const val ITEM_UNAVAILABLE = 4
        const val DEVELOPER_ERROR = 5
        const val ERROR = 6
        const val ITEM_ALREADY_OWNED = 7
        const val ITEM_NOT_OWNED = 8
        const val NETWORK_ERROR = 12

        // Play's Purchase.PurchaseState values.
        const val PURCHASED = 1
        const val PENDING = 2

        // Our own codes, never Play's.
        const val NO_CONNECTION = -1001
        const val LAUNCH_FAILED = -1002
        const val ACTIVITY_GONE = -1003
        const val TIMEOUT = -1004

        const val CONNECT_LIMIT_MS = 15_000L
        const val CONNECTING_AGAIN_MS = 1_000L
        const val BUY_LIMIT_MS = 20_000L
        // Longer than ACK_LIMIT_MS: a status that finds a purchase waits on
        // its acknowledgement (capped there), so a paid buy answers
        // `unlocked_unacked` before this cap can call it a timeout.
        const val SETTLE_LIMIT_MS = 15_000L
        const val ACK_LIMIT_MS = 10_000L
        val ACK_RETRY_MS = listOf(5_000L, 30_000L, 120_000L)

        const val A_UNLOCKED = "unlocked"
        const val A_UNLOCKED_UNACKED = "unlocked_unacked"
        const val A_PENDING = "pending"
        const val A_LOCKED = "locked"
        const val A_CANCELLED = "cancelled"

        // The products, and Plus's base plans.
        const val PRO = "zigdash_pro"
        const val PLUS = "zigdash_plus"
        const val MONTH = "month"
        const val YEAR = "year"
        val PLANS = setOf(MONTH, YEAR)

        // `plan` answers.
        const val P_OWNER = "owner"
        const val P_PLUS = "plus"
        const val P_NONE = "none"
        const val P_ERROR = "error"
        const val A_BUSY = "busy"

        const val STATUS_CHANGED_METHOD = "statusChanged"
        const val ACK_FAILED_METHOD = "ackFailed"

        /** What `statusChanged` may carry: only what Play confirmed. */
        val STATUS_CHANGED = setOf(A_UNLOCKED, A_UNLOCKED_UNACKED, A_PENDING, A_LOCKED)

        private val UNAVAILABLE_CODES = setOf(BILLING_UNAVAILABLE, FEATURE_NOT_SUPPORTED, ITEM_UNAVAILABLE)

        /** Codes an acknowledgement is tried again after. */
        private val ACK_RETRIED = setOf(
            SERVICE_TIMEOUT, SERVICE_UNAVAILABLE, NETWORK_ERROR, SERVICE_DISCONNECTED, ERROR,
            BILLING_UNAVAILABLE, NO_CONNECTION, TIMEOUT,
        )

        fun ackRetried(code: Int) = code in ACK_RETRIED

        fun codeName(code: Int): String = when (code) {
            SERVICE_TIMEOUT -> "service_timeout"
            FEATURE_NOT_SUPPORTED -> "feature_not_supported"
            SERVICE_DISCONNECTED -> "service_disconnected"
            OK -> "ok"
            USER_CANCELED -> "user_canceled"
            SERVICE_UNAVAILABLE -> "service_unavailable"
            BILLING_UNAVAILABLE -> "billing_unavailable"
            ITEM_UNAVAILABLE -> "item_unavailable"
            DEVELOPER_ERROR -> "developer_error"
            ERROR -> "error"
            ITEM_ALREADY_OWNED -> "item_already_owned"
            ITEM_NOT_OWNED -> "item_not_owned"
            NETWORK_ERROR -> "network_error"
            NO_CONNECTION -> "no_connection"
            LAUNCH_FAILED -> "launch_failed"
            ACTIVITY_GONE -> "activity_gone"
            TIMEOUT -> "timeout"
            else -> "other"
        }

        fun error(code: Int) = "error:${codeName(code)}"

        /** A failed Play call: `unavailable` only where Play can't sell Pro here. */
        fun failure(code: Int) =
            if (code in UNAVAILABLE_CODES) "unavailable:${codeName(code)}" else error(code)

        /** A product query's failure, or null when it found Pro. */
        fun <P> productFailure(code: Int, product: P?): String? = when {
            code != OK -> failure(code)
            product == null -> failure(ITEM_UNAVAILABLE)
            else -> null
        }

        /**
         * How a base plan is sold to this account, from the offers Play
         * lists for it (Play lists only what the account is eligible for):
         * the free-trial offer when there is one, else the plain base plan.
         * Any other offer (an introductory price) is never picked: the
         * screen shows one price.
         */
        fun choose(offers: List<PlanOffer>): PlanOffer? =
            offers.firstOrNull { it.offerId != null && trialDays(it) != null }
                ?: offers.firstOrNull { it.offerId == null }

        /** The days of [offer]'s free trial, or null when it has none. */
        fun trialDays(offer: PlanOffer): Int? {
            val free = offer.phases.firstOrNull() ?: return null
            if (free.priceMicros != 0L || offer.phases.size < 2) return null
            val days = periodDays(free.period) ?: return null
            return (days * free.cycles.coerceAtLeast(1)).takeIf { it > 0 }
        }

        /** The phase that renews: what the plan costs, and how often. */
        fun recurring(offer: PlanOffer): PlanPhase? = offer.phases.lastOrNull { it.priceMicros > 0 }

        /** An ISO 8601 period in days (a month as 30, a year as 365); null when unreadable. */
        fun periodDays(period: String): Int? {
            val m = Regex("^P(?:(\\d+)Y)?(?:(\\d+)M)?(?:(\\d+)W)?(?:(\\d+)D)?$").matchEntire(period) ?: return null
            val (y, mo, w, d) = m.destructured
            if (y.isEmpty() && mo.isEmpty() && w.isEmpty() && d.isEmpty()) return null
            fun n(v: String) = v.toIntOrNull() ?: 0
            return n(y) * 365 + n(mo) * 30 + n(w) * 7 + n(d)
        }

        /** The answer's word, without its `:code`. */
        fun plain(answer: String) = answer.substringBefore(':')
    }
}
