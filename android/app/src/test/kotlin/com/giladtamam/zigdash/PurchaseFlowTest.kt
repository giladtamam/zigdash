package com.giladtamam.zigdash

import com.giladtamam.zigdash.PurchaseFlow.Companion.BILLING_UNAVAILABLE
import com.giladtamam.zigdash.PurchaseFlow.Companion.DEVELOPER_ERROR
import com.giladtamam.zigdash.PurchaseFlow.Companion.ERROR
import com.giladtamam.zigdash.PurchaseFlow.Companion.FEATURE_NOT_SUPPORTED
import com.giladtamam.zigdash.PurchaseFlow.Companion.ITEM_ALREADY_OWNED
import com.giladtamam.zigdash.PurchaseFlow.Companion.ITEM_UNAVAILABLE
import com.giladtamam.zigdash.PurchaseFlow.Companion.NETWORK_ERROR
import com.giladtamam.zigdash.PurchaseFlow.Companion.OK
import com.giladtamam.zigdash.PurchaseFlow.Companion.PENDING
import com.giladtamam.zigdash.PurchaseFlow.Companion.PURCHASED
import com.giladtamam.zigdash.PurchaseFlow.Companion.SERVICE_DISCONNECTED
import com.giladtamam.zigdash.PurchaseFlow.Companion.SERVICE_TIMEOUT
import com.giladtamam.zigdash.PurchaseFlow.Companion.SERVICE_UNAVAILABLE
import com.giladtamam.zigdash.PurchaseFlow.Companion.USER_CANCELED
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Play, held by the test: each callback waits until the test answers it. */
private class FakePlay : PlayBilling<String> {
    var ready = false
    val connects = mutableListOf<Pair<(Int) -> Unit, () -> Unit>>()
    val purchaseQueries = mutableListOf<(Int, List<OwnedPurchase>) -> Unit>()
    val productQueries = mutableListOf<(Int, String?) -> Unit>()
    val acks = mutableListOf<Pair<String, (Int) -> Unit>>()
    val subscriptionQueries = mutableListOf<(Int, List<OwnedPurchase>) -> Unit>()
    val launched = mutableListOf<String>()
    var launchCode = OK
    var messagesShown = 0
    var messagesChanged: (() -> Unit)? = null

    /** Subscriptions answer at once with these unless [holdSubscriptions]. */
    var subscriptions: List<OwnedPurchase> = emptyList()
    var subscriptionsCode = OK
    var holdSubscriptions = false

    /** This many one-time queries are answered "nothing" at once (a buy's own check). */
    var nothingOwned = 0

    override fun isReady() = ready
    override fun startConnection(onSetup: (Int) -> Unit, onDisconnect: () -> Unit) {
        connects += onSetup to onDisconnect
    }
    override fun queryPurchases(done: (Int, List<OwnedPurchase>) -> Unit) {
        if (nothingOwned > 0) {
            nothingOwned--
            done(OK, emptyList())
        } else {
            purchaseQueries += done
        }
    }
    override fun querySubscriptions(done: (Int, List<OwnedPurchase>) -> Unit) {
        if (holdSubscriptions) subscriptionQueries += done else done(subscriptionsCode, subscriptions)
    }
    override fun queryProduct(done: (Int, String?) -> Unit) {
        productQueries += done
    }
    override fun launch(product: String, plan: String): Int {
        launched += "$product/$plan"
        return launchCode
    }
    override fun showMessages(changed: () -> Unit) {
        messagesShown++
        messagesChanged = changed
    }
    override fun acknowledge(token: String, done: (Int) -> Unit) {
        acks += token to done
    }

    fun answerPurchases(code: Int, vararg list: OwnedPurchase) =
        purchaseQueries.removeAt(0)(code, list.toList())
    fun answerSubscriptions(code: Int, vararg list: OwnedPurchase) =
        subscriptionQueries.removeAt(0)(code, list.toList())
    fun answerProduct(code: Int, product: String?, at: Int = 0) =
        productQueries.removeAt(at)(code, product)
    fun answerAck(code: Int) = acks.removeAt(0).second(code)
}

/** Timers on a clock the test moves. */
private class Clock {
    var now = 0L
    private val due = mutableListOf<Triple<Long, Int, () -> Unit>>()
    private var n = 0
    fun schedule(ms: Long, block: () -> Unit): () -> Unit {
        val id = ++n
        due += Triple(now + ms, id, block)
        return { due.removeAll { it.second == id } }
    }
    fun advance(ms: Long) {
        val until = now + ms
        while (true) {
            val next = due.filter { it.first <= until }.minByOrNull { it.first } ?: break
            due.remove(next)
            now = next.first
            next.third()
        }
        now = until
    }
    val pending get() = due.size
}

class PurchaseFlowTest {
    private lateinit var play: FakePlay
    private lateinit var clock: Clock
    private lateinit var sent: MutableList<Pair<String, String>>
    private lateinit var flow: PurchaseFlow<String>

    private val bought = OwnedPurchase("t1", PURCHASED, acknowledged = false)
    private val pending = OwnedPurchase("t1", PENDING, acknowledged = false)

    /** A buy of [plan]; Play says at once that nothing is held yet. */
    private fun buy(got: MutableList<String>, plan: String? = "month") {
        play.nothingOwned = 1
        flow.buy(plan) { got += it }
        play.nothingOwned = 0
    }

    @Before
    fun setUp() {
        play = FakePlay()
        clock = Clock()
        sent = mutableListOf()
        flow = PurchaseFlow(play, { it() }, clock::schedule) { m, v -> sent += m to v }
    }

    private fun answers(): MutableList<String> = mutableListOf()

    /** A buy whose sheet is open. */
    private fun openSheet(got: MutableList<String>) {
        play.ready = true
        buy(got)
        play.answerProduct(OK, "plus")
        assertEquals(listOf("plus/month"), play.launched)
    }

    // --- item 3: the code mapping

    @Test
    fun aPassingErrorIsAnErrorAndOnlyTheListedCodesAreUnavailable() {
        assertEquals("unavailable:billing_unavailable", PurchaseFlow.failure(BILLING_UNAVAILABLE))
        assertEquals("unavailable:feature_not_supported", PurchaseFlow.failure(FEATURE_NOT_SUPPORTED))
        assertEquals("unavailable:item_unavailable", PurchaseFlow.failure(ITEM_UNAVAILABLE))
        for (c in listOf(SERVICE_TIMEOUT, SERVICE_UNAVAILABLE, NETWORK_ERROR, SERVICE_DISCONNECTED, ERROR, DEVELOPER_ERROR)) {
            assertTrue(c.toString(), PurchaseFlow.failure(c).startsWith("error:"))
        }
        assertEquals("error:network_error", PurchaseFlow.failure(NETWORK_ERROR))
        assertEquals("error:other", PurchaseFlow.failure(99))
    }

    @Test
    fun okWithoutTheProductIsUnavailable() {
        assertEquals("unavailable:item_unavailable", PurchaseFlow.productFailure<String>(OK, null))
        assertNull(PurchaseFlow.productFailure(OK, "plus"))
        assertEquals("error:service_unavailable", PurchaseFlow.productFailure(SERVICE_UNAVAILABLE, "plus"))
    }

    @Test
    fun statusOnAPassingProductErrorIsAnErrorNotUnavailable() {
        val got = answers()
        play.ready = true
        flow.status { got += it }
        play.answerPurchases(OK)
        play.answerProduct(NETWORK_ERROR, null)
        assertEquals(listOf("error:network_error"), got)
    }

    @Test
    fun statusAnswers() {
        play.ready = true
        val got = answers()
        flow.status { got += it }
        play.answerPurchases(OK)
        play.answerProduct(OK, "plus")
        flow.status { got += it }
        play.answerPurchases(OK, pending)
        flow.status { got += it }
        play.answerPurchases(OK, bought.copy(acknowledged = true))
        flow.status { got += it }
        play.answerPurchases(BILLING_UNAVAILABLE)
        assertEquals(listOf("locked", "pending", "unlocked", "unavailable:billing_unavailable"), got)
    }

    // --- item 2: one purchase, one connection

    @Test
    fun aSecondBuyIsBusyAndOpensNoSecondSheet() {
        val first = answers()
        val second = answers()
        openSheet(first)
        buy(second)
        assertEquals(listOf("busy"), second)
        assertTrue(first.isEmpty())
        assertEquals(1, play.launched.size)
        assertTrue(play.productQueries.isEmpty())
    }

    @Test
    fun aBuyIsAnsweredOnceAndFreesTheNextOne() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(USER_CANCELED, emptyList())
        flow.onPurchasesUpdated(USER_CANCELED, emptyList())
        assertEquals(listOf("cancelled"), got)
        assertFalse(flow.buying)
        val next = answers()
        buy(next)
        assertTrue(flow.buying)
        assertEquals(1, play.productQueries.size)
    }

    @Test
    fun beforeTheSheetOpensABuyGetsTwentySeconds() {
        val got = answers()
        play.ready = true
        buy(got)
        clock.advance(19_999)
        assertTrue(got.isEmpty())
        clock.advance(1)
        assertEquals(listOf("error:timeout"), got)
        assertFalse(flow.buying)
        // The product answering late opens nothing.
        play.answerProduct(OK, "plus")
        assertTrue(play.launched.isEmpty())
    }

    @Test
    fun theBuyLimitIsCancelledAtLaunchSoItNeverFiresUnderAnOpenSheet() {
        val got = answers()
        openSheet(got)
        assertEquals(0, clock.pending)
        clock.advance(10 * 60_000L)
        assertTrue(got.isEmpty())
        assertTrue(flow.buying)
    }

    @Test
    fun settleWhileResolvingDoesNothing() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(OK, listOf(bought))
        assertEquals(1, play.acks.size)
        flow.settle()
        assertTrue(play.purchaseQueries.isEmpty())
        play.answerAck(OK)
        assertEquals(listOf("unlocked"), got)
    }

    @Test
    fun settleThenALateProductAnswerLaunchesNothing() {
        val got = answers()
        play.ready = true
        buy(got)
        flow.settle()
        play.answerPurchases(OK)
        play.answerProduct(OK, "plus", at = 1) // settle's status: for sale
        assertEquals(listOf("locked"), got)
        play.answerProduct(OK, "plus") // the buy's own product answer, late
        assertTrue(play.launched.isEmpty())
        assertFalse(flow.buying)
    }

    @Test
    fun settleWithASilentStatusAnswersAfterFifteenSeconds() {
        val got = answers()
        openSheet(got)
        flow.settle()
        clock.advance(14_999)
        assertTrue(got.isEmpty())
        clock.advance(1)
        assertEquals(listOf("error:timeout"), got)
        assertFalse(flow.buying)
        play.answerPurchases(OK, bought.copy(acknowledged = true))
        assertEquals(1, got.size)
        // Play confirmed it late: it still goes on as statusChanged.
        assertEquals(listOf("statusChanged" to "unlocked"), sent)
    }

    @Test
    fun settleFindingAPurchaseWithASilentAckAnswersUnlockedUnacked() {
        val got = answers()
        openSheet(got)
        flow.settle()
        play.answerPurchases(OK, bought) // paid, not acknowledged
        assertEquals(1, play.acks.size)
        clock.advance(10_000) // the acknowledgement's own cap
        assertEquals(listOf("unlocked_unacked"), got)
        assertFalse(flow.buying)
    }

    @Test
    fun callersQueueBehindOneConnection() {
        val got = mutableListOf<Int>()
        flow.connected { got += it }
        flow.connected { got += it }
        assertEquals(1, play.connects.size)
        play.connects[0].first(OK)
        assertEquals(listOf(OK, OK), got)
    }

    @Test
    fun aSilentConnectionFreesTheQueueAfterFifteenSeconds() {
        val got = mutableListOf<Int>()
        flow.connected { got += it }
        clock.advance(14_999)
        assertTrue(got.isEmpty())
        clock.advance(1)
        assertEquals(listOf(PurchaseFlow.NO_CONNECTION), got)
        // The next caller starts a new attempt; the old one answering late is ignored.
        flow.connected { got += it }
        assertEquals(2, play.connects.size)
        play.connects[0].first(OK)
        play.connects[0].second()
        assertEquals(1, got.size)
        play.connects[1].first(OK)
        assertEquals(listOf(PurchaseFlow.NO_CONNECTION, OK), got)
    }

    @Test
    fun aLateDisconnectFromAnOlderAttemptIsIgnored() {
        val got = mutableListOf<Int>()
        flow.connected { got += it }
        play.connects[0].second()
        flow.connected { got += it }
        play.connects[0].second()
        assertEquals(listOf(SERVICE_DISCONNECTED), got)
        play.connects[1].first(OK)
        assertEquals(listOf(SERVICE_DISCONNECTED, OK), got)
    }

    @Test
    fun aFailedConnectionAnswersABuyWithItsCode() {
        val got = answers()
        buy(got)
        play.connects[0].first(BILLING_UNAVAILABLE)
        assertEquals(listOf("unavailable:billing_unavailable"), got)
    }

    // --- item 4: what Play says after a purchase

    @Test
    fun purchasedIsAcknowledgedThenUnlocked() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(OK, listOf(bought))
        assertTrue(got.isEmpty())
        play.answerAck(OK)
        assertEquals(listOf("unlocked"), got)
    }

    @Test
    fun purchasedWithAFailedAcknowledgementIsUnlockedUnacked() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(OK, listOf(bought))
        play.answerAck(NETWORK_ERROR)
        assertEquals(listOf("unlocked_unacked"), got)
    }

    @Test
    fun pendingAfterAPurchase() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(OK, listOf(pending))
        assertEquals(listOf("pending"), got)
    }

    @Test
    fun alreadyOwnedPassesOnStatus() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(ITEM_ALREADY_OWNED, emptyList())
        play.answerPurchases(OK, pending)
        assertEquals(listOf("pending"), got)
    }

    @Test
    fun alreadyOwnedThatStatusCallsLockedIsAnError() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(ITEM_ALREADY_OWNED, emptyList())
        play.answerPurchases(OK)
        play.answerProduct(OK, "plus")
        assertEquals(listOf("error:item_already_owned"), got)
    }

    @Test
    fun okWithoutOurPurchaseRunsStatus() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(OK, emptyList())
        play.answerPurchases(OK, bought.copy(acknowledged = true))
        assertEquals(listOf("unlocked"), got)
    }

    @Test
    fun anyOtherCodeIsMapped() {
        val got = answers()
        openSheet(got)
        flow.onPurchasesUpdated(SERVICE_UNAVAILABLE, emptyList())
        assertEquals(listOf("error:service_unavailable"), got)
    }

    @Test
    fun aFailedLaunchGoesThroughTheSameMapping() {
        val got = answers()
        play.launchCode = USER_CANCELED
        openSheet(got)
        assertEquals(listOf("cancelled"), got)
        val gone = answers()
        play.launchCode = PurchaseFlow.ACTIVITY_GONE
        buy(gone)
        play.answerProduct(OK, "plus")
        assertEquals(listOf("error:activity_gone"), gone)
        assertFalse(flow.buying)
    }

    @Test
    fun withNoBuyWaitingOnlyConfirmedAnswersAreSent() {
        play.ready = true
        flow.onPurchasesUpdated(USER_CANCELED, emptyList())
        flow.onPurchasesUpdated(NETWORK_ERROR, emptyList())
        assertTrue(sent.isEmpty())
        flow.onPurchasesUpdated(OK, listOf(pending))
        flow.onPurchasesUpdated(OK, listOf(bought))
        play.answerAck(OK)
        assertEquals(listOf("statusChanged" to "pending", "statusChanged" to "unlocked"), sent)
    }

    // --- item 6: the acknowledgement

    @Test
    fun anAcknowledgedPurchaseIsUnlockedAtOnce() {
        val got = answers()
        flow.acknowledge(bought.copy(acknowledged = true)) { got += it }
        assertEquals(listOf("unlocked"), got)
        assertTrue(play.acks.isEmpty())
    }

    @Test
    fun aSecondCallerJoinsTheFirstAnswer() {
        play.ready = true
        val got = answers()
        flow.acknowledge(bought) { got += "a:$it" }
        flow.acknowledge(bought) { got += "b:$it" }
        assertEquals(1, play.acks.size)
        play.answerAck(OK)
        assertEquals(listOf("a:unlocked", "b:unlocked"), got)
    }

    @Test
    fun theFirstAnswerIsCappedAtTenSecondsAndEntersTheRetries() {
        play.ready = true
        val got = answers()
        flow.acknowledge(bought) { got += it }
        clock.advance(10_000)
        assertEquals(listOf("unlocked_unacked"), got)
        // While retries wait, a caller is answered at once.
        flow.acknowledge(bought) { got += it }
        assertEquals(listOf("unlocked_unacked", "unlocked_unacked"), got)
        // The capped attempt answering late with a failure changes nothing.
        play.answerAck(NETWORK_ERROR)
        assertTrue(sent.isEmpty())
        clock.advance(5_000)
        assertEquals(1, play.acks.size)
        play.answerAck(OK)
        assertEquals(listOf("statusChanged" to "unlocked"), sent)
    }

    @Test
    fun aCappedAttemptThatLaterSucceedsUnlocks() {
        play.ready = true
        val got = answers()
        flow.acknowledge(bought) { got += it }
        clock.advance(10_000)
        play.answerAck(OK)
        assertEquals(listOf("statusChanged" to "unlocked"), sent)
        clock.advance(10 * 60_000L)
        assertTrue(play.acks.isEmpty())
        assertEquals(0, clock.pending)
    }

    @Test
    fun passingFailuresAreRetriedAfterFiveSecondsThirtySecondsAndTwoMinutes() {
        play.ready = true
        flow.acknowledge(bought) {}
        play.answerAck(NETWORK_ERROR)
        clock.advance(4_999)
        assertTrue(play.acks.isEmpty())
        clock.advance(1)
        play.answerAck(SERVICE_UNAVAILABLE)
        clock.advance(30_000)
        play.answerAck(ERROR)
        clock.advance(120_000)
        assertTrue(sent.isEmpty())
        play.answerAck(SERVICE_DISCONNECTED)
        assertEquals(listOf("ackFailed" to "service_disconnected"), sent)
        clock.advance(60 * 60_000L)
        assertTrue(play.acks.isEmpty())
    }

    @Test
    fun aRetrySucceedingSendsUnlocked() {
        play.ready = true
        flow.acknowledge(bought) {}
        play.answerAck(SERVICE_TIMEOUT)
        clock.advance(5_000)
        play.answerAck(OK)
        assertEquals(listOf("statusChanged" to "unlocked"), sent)
        // Acknowledged now: the next status is plain unlocked.
        val got = answers()
        flow.acknowledge(bought) { got += it }
        assertEquals(listOf("unlocked"), got)
    }

    @Test
    fun aCodeThatIsNotPassingFailsOnceAndALaterStatusTriesAgain() {
        play.ready = true
        flow.acknowledge(bought) {}
        play.answerAck(DEVELOPER_ERROR)
        assertEquals(listOf("ackFailed" to "developer_error"), sent)
        flow.acknowledge(bought) {}
        assertEquals(1, play.acks.size)
        play.answerAck(DEVELOPER_ERROR)
        assertEquals(1, sent.size)
    }

    @Test
    fun aFailedConnectionAndBillingUnavailableAreRetried() {
        assertTrue(PurchaseFlow.ackRetried(BILLING_UNAVAILABLE))
        assertTrue(PurchaseFlow.ackRetried(PurchaseFlow.NO_CONNECTION))
        assertTrue(PurchaseFlow.ackRetried(PurchaseFlow.TIMEOUT))
        assertFalse(PurchaseFlow.ackRetried(DEVELOPER_ERROR))
        assertFalse(PurchaseFlow.ackRetried(PurchaseFlow.ITEM_NOT_OWNED))
        val got = answers()
        flow.acknowledge(bought) { got += it }
        play.connects[0].first(PurchaseFlow.ITEM_NOT_OWNED) // any failed setup
        assertEquals(listOf("unlocked_unacked"), got)
        assertTrue(sent.isEmpty())
        play.ready = true
        clock.advance(5_000)
        assertEquals(1, play.acks.size)
    }

    @Test
    fun aStatusMeetingASlowAcknowledgementAnswersWithinTenSeconds() {
        play.ready = true
        val got = answers()
        flow.status { got += it }
        play.answerPurchases(OK, bought)
        clock.advance(10_000)
        assertEquals(listOf("unlocked_unacked"), got)
    }

    // --- item 8: closing

    @Test
    fun closingAnswersAWaitingBuyAndCancelsEveryTimer() {
        val got = answers()
        openSheet(got)
        flow.acknowledge(bought.copy(token = "t2")) {}
        play.answerAck(NETWORK_ERROR)
        assertTrue(clock.pending > 0)
        flow.dispose()
        assertEquals(listOf("error:activity_gone"), got)
        assertEquals(0, clock.pending)
        flow.onPurchasesUpdated(OK, listOf(bought))
        assertTrue(play.acks.isEmpty())
        assertTrue(sent.isEmpty())
    }

    @Test
    fun aSilentStatusAfterAPurchaseStillFreesTheBuy() {
        for (code in listOf(ITEM_ALREADY_OWNED, OK)) {
            setUp()
            val got = answers()
            openSheet(got)
            flow.onPurchasesUpdated(code, emptyList())
            flow.settle() // stands down: the purchase is being resolved
            assertEquals(1, play.purchaseQueries.size)
            clock.advance(15_000)
            assertEquals(listOf("error:timeout"), got)
            assertFalse(flow.buying)
            // Play answering late changes nothing for the buy.
            play.answerPurchases(OK)
            assertEquals(1, got.size)
        }
    }

    @Test
    fun alreadyConnectingIsWaitedOutNotAnError() {
        val got = mutableListOf<Int>()
        flow.connected { got += it }
        play.connects[0].first(DEVELOPER_ERROR) // Billing's own reconnection runs
        assertTrue(got.isEmpty())
        play.ready = true
        clock.advance(1_000)
        assertEquals(listOf(OK), got)
        // Still connecting at the limit: the queue is freed as usual.
        play.ready = false
        flow.connected { got += it }
        repeat(15) {
            play.connects.last().first(DEVELOPER_ERROR)
            clock.advance(1_000)
        }
        assertEquals(listOf(OK, PurchaseFlow.NO_CONNECTION), got)
    }
}

/** ZigDash Plus beside today's Pro (docs/design/pro-subscription.md, the billing channel). */
class PlusFlowTest {
    private lateinit var play: FakePlay
    private lateinit var clock: Clock
    private lateinit var sent: MutableList<Pair<String, String>>
    private lateinit var flow: PurchaseFlow<String>

    private val pro = OwnedPurchase("p1", PURCHASED, acknowledged = true)
    private val sub = OwnedPurchase("s1", PURCHASED, acknowledged = true, product = PurchaseFlow.PLUS)

    @Before
    fun setUp() {
        play = FakePlay()
        play.ready = true
        clock = Clock()
        sent = mutableListOf()
        flow = PurchaseFlow(play, { it() }, clock::schedule) { m, v -> sent += m to v }
    }

    // --- status: one-time first, then the subscription

    @Test
    fun aSubscriptionUnlocks() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub)
        flow.status { got += it }
        play.answerPurchases(OK)
        assertEquals(listOf("unlocked"), got)
        assertTrue(play.productQueries.isEmpty())
    }

    @Test
    fun aFailedOneTimeQueryIsAnErrorNeverLocked() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub)
        play.holdSubscriptions = true
        flow.status { got += it }
        play.answerPurchases(NETWORK_ERROR)
        assertEquals(listOf("error:network_error"), got)
        // Nothing else was asked: no subscription, no product.
        assertTrue(play.subscriptionQueries.isEmpty())
        assertTrue(play.productQueries.isEmpty())
    }

    @Test
    fun aFailedSubscriptionQueryIsAnErrorNeverLocked() {
        val got = mutableListOf<String>()
        play.subscriptionsCode = SERVICE_UNAVAILABLE
        flow.status { got += it }
        play.answerPurchases(OK)
        assertEquals(listOf("error:service_unavailable"), got)
        assertTrue(play.productQueries.isEmpty())
    }

    @Test
    fun anOwnerIsUnlockedWithoutAskingForSubscriptions() {
        val got = mutableListOf<String>()
        play.holdSubscriptions = true
        flow.status { got += it }
        play.answerPurchases(OK, pro)
        assertEquals(listOf("unlocked"), got)
        assertTrue(play.subscriptionQueries.isEmpty())
    }

    @Test
    fun aSubscriptionIsAcknowledgedLikeAPurchase() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub.copy(acknowledged = false))
        flow.status { got += it }
        play.answerPurchases(OK)
        assertEquals("s1", play.acks.single().first)
        play.answerAck(NETWORK_ERROR)
        assertEquals(listOf("unlocked_unacked"), got)
        clock.advance(5_000)
        play.answerAck(OK)
        assertEquals(listOf("statusChanged" to "unlocked"), sent)
    }

    @Test
    fun aPendingSubscriptionIsPending() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub.copy(state = PENDING))
        flow.status { got += it }
        play.answerPurchases(OK)
        assertEquals(listOf("pending"), got)
    }

    @Test
    fun withNothingHeldThePlusProductDecidesLockedOrUnavailable() {
        val got = mutableListOf<String>()
        flow.status { got += it }
        play.answerPurchases(OK)
        play.answerProduct(OK, "plus")
        flow.status { got += it }
        play.answerPurchases(OK)
        play.answerProduct(OK, null)
        assertEquals(listOf("locked", "unavailable:item_unavailable"), got)
    }

    // --- plan

    @Test
    fun planAnswersOwnerPlusNoneOrError() {
        val got = mutableListOf<String>()
        flow.plan { got += it }
        play.answerPurchases(OK, pro)
        play.subscriptions = listOf(sub)
        flow.plan { got += it }
        play.answerPurchases(OK)
        play.subscriptions = emptyList()
        flow.plan { got += it }
        play.answerPurchases(OK)
        flow.plan { got += it }
        play.answerPurchases(ERROR)
        play.subscriptionsCode = NETWORK_ERROR
        flow.plan { got += it }
        play.answerPurchases(OK)
        assertEquals(listOf("owner", "plus", "none", "error", "error"), got)
    }

    @Test
    fun ownerWinsWhenBothAreHeld() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub)
        flow.plan { got += it }
        play.answerPurchases(OK, pro)
        flow.token { got += it }
        play.answerPurchases(OK, pro)
        assertEquals(listOf("owner", "p1"), got)
    }

    @Test
    fun aPendingOneTimePurchaseIsNotAnOwner() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub)
        flow.plan { got += it }
        play.answerPurchases(OK, pro.copy(state = PENDING))
        assertEquals(listOf("plus"), got)
    }

    @Test
    fun planWithoutAConnectionIsAnError() {
        val got = mutableListOf<String>()
        play.ready = false
        flow.plan { got += it }
        play.connects[0].first(BILLING_UNAVAILABLE)
        assertEquals(listOf("error"), got)
    }

    // --- token

    @Test
    fun tokenIsTheOwnersElseTheSubscriptionsElseEmpty() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub)
        flow.token { got += it }
        play.answerPurchases(OK)
        play.subscriptions = emptyList()
        flow.token { got += it }
        play.answerPurchases(OK)
        flow.token { got += it }
        play.answerPurchases(NETWORK_ERROR)
        assertEquals(listOf("s1", "", ""), got)
    }

    @Test
    fun purchaseCarriesItsProductAndOwnerWins() {
        val got = mutableListOf<Pair<String, String>?>()
        play.subscriptions = listOf(sub)
        flow.purchase { got += it?.let { p -> p.token to p.product } }
        play.answerPurchases(OK, pro)
        flow.purchase { got += it?.let { p -> p.token to p.product } }
        play.answerPurchases(OK)
        play.subscriptions = emptyList()
        flow.purchase { got += it?.let { p -> p.token to p.product } }
        play.answerPurchases(OK)
        flow.purchase { got += it?.let { p -> p.token to p.product } }
        play.answerPurchases(NETWORK_ERROR)
        assertEquals(
            listOf("p1" to PurchaseFlow.PRO, "s1" to PurchaseFlow.PLUS, null, null),
            got,
        )
    }

    // --- buy

    @Test
    fun buyOpensTheSheetForTheBasePlanAsked() {
        for (plan in listOf("month", "year")) {
            setUp()
            val got = mutableListOf<String>()
            flow.buy(plan) { got += it }
            play.answerPurchases(OK)
            play.answerProduct(OK, "plus")
            assertEquals(listOf("plus/$plan"), play.launched)
            flow.onPurchasesUpdated(OK, listOf(sub.copy(acknowledged = false)))
            play.answerAck(OK)
            assertEquals(listOf("unlocked"), got)
        }
    }

    @Test
    fun buyWithoutAKnownPlanSellsNothing() {
        for (plan in listOf(null, "", "week")) {
            val got = mutableListOf<String>()
            flow.buy(plan) { got += it }
            assertEquals(listOf("unavailable:item_unavailable"), got)
            assertFalse(flow.buying)
        }
        assertTrue(play.purchaseQueries.isEmpty())
        assertTrue(play.launched.isEmpty())
    }

    @Test
    fun anOwnerIsNeverShownTheSheet() {
        val got = mutableListOf<String>()
        flow.buy("month") { got += it }
        play.answerPurchases(OK, pro) // the buy's own check
        play.answerPurchases(OK, pro) // the status it answers with
        assertEquals(listOf("unlocked"), got)
        assertTrue(play.launched.isEmpty())
        assertTrue(play.productQueries.isEmpty())
        assertFalse(flow.buying)
    }

    @Test
    fun aSubscriberIsNeverShownASecondSheet() {
        val got = mutableListOf<String>()
        play.subscriptions = listOf(sub)
        flow.buy("year") { got += it }
        play.answerPurchases(OK)
        play.answerPurchases(OK)
        assertEquals(listOf("unlocked"), got)
        assertTrue(play.launched.isEmpty())
    }

    @Test
    fun whenPlayCannotSayWhatIsHeldNothingIsSold() {
        val got = mutableListOf<String>()
        flow.buy("month") { got += it }
        play.answerPurchases(SERVICE_UNAVAILABLE)
        assertEquals(listOf("error:service_unavailable"), got)
        assertTrue(play.launched.isEmpty())
        assertFalse(flow.buying)
    }

    @Test
    fun aPlanPlayDoesNotListIsUnavailable() {
        val got = mutableListOf<String>()
        play.launchCode = ITEM_UNAVAILABLE
        flow.buy("year") { got += it }
        play.answerPurchases(OK)
        play.answerProduct(OK, "plus")
        assertEquals(listOf("unavailable:item_unavailable"), got)
        assertFalse(flow.buying)
    }

    @Test
    fun aSubscriptionBoughtWithNoBuyWaitingIsSentOn() {
        flow.onPurchasesUpdated(OK, listOf(sub))
        assertEquals(listOf("statusChanged" to "unlocked"), sent)
    }

    // --- Play's payment message

    @Test
    fun theMessageIsShownToEveryoneWhoIsNotAnOwner() {
        flow.messages()
        play.answerPurchases(OK) // holds nothing: a plan on hold is not listed
        assertEquals(1, play.messagesShown)
        play.subscriptions = listOf(sub)
        flow.messages()
        play.answerPurchases(OK)
        assertEquals(2, play.messagesShown)
    }

    @Test
    fun anOwnerNeverSeesTheMessage() {
        flow.messages()
        play.answerPurchases(OK, pro)
        assertEquals(0, play.messagesShown)
    }

    @Test
    fun theMessageIsNotShownWhenPlayCannotSayWhoOwns() {
        flow.messages()
        play.answerPurchases(NETWORK_ERROR)
        assertEquals(0, play.messagesShown)
        play.ready = false
        flow.messages()
        play.connects[0].first(SERVICE_UNAVAILABLE)
        assertEquals(0, play.messagesShown)
    }

    @Test
    fun aStatusChangedThroughTheMessageIsSentOn() {
        flow.messages()
        play.answerPurchases(OK)
        play.subscriptions = listOf(sub)
        play.messagesChanged!!()
        play.answerPurchases(OK)
        assertEquals(listOf("statusChanged" to "unlocked"), sent)
    }

    // --- offers

    private fun phase(micros: Long, period: String, cycles: Int = 0) =
        PlanPhase(micros, period, cycles, if (micros == 0L) "Free" else "€2.99", "EUR")

    private val base = PlanOffer("base-token", null, listOf(phase(2_990_000, "P1M")))
    private val trial = PlanOffer("trial-token", "trial7", listOf(phase(0, "P1W", 1), phase(2_990_000, "P1M")))
    private val intro = PlanOffer("intro-token", "intro", listOf(phase(990_000, "P1M", 3), phase(2_990_000, "P1M")))

    @Test
    fun theFreeTrialOfferIsChosenWhenPlayListsIt() {
        assertEquals(trial, PurchaseFlow.choose(listOf(base, trial)))
        assertEquals(trial, PurchaseFlow.choose(listOf(intro, trial, base)))
        assertEquals(7, PurchaseFlow.trialDays(trial))
    }

    @Test
    fun withoutEligibilityThePlainBasePlanIsChosen() {
        assertEquals(base, PurchaseFlow.choose(listOf(base)))
        assertNull(PurchaseFlow.trialDays(base))
        // An introductory price is never picked: the screen shows one price.
        assertEquals(base, PurchaseFlow.choose(listOf(intro, base)))
        assertNull(PurchaseFlow.choose(listOf(intro)))
        assertNull(PurchaseFlow.choose(emptyList()))
    }

    @Test
    fun thePriceShownIsThePhaseThatRenews() {
        assertEquals(2_990_000L, PurchaseFlow.recurring(trial)!!.priceMicros)
        assertEquals("P1M", PurchaseFlow.recurring(trial)!!.period)
        assertEquals("P1M", PurchaseFlow.recurring(base)!!.period)
    }

    @Test
    fun periodsInDays() {
        assertEquals(7, PurchaseFlow.periodDays("P1W"))
        assertEquals(7, PurchaseFlow.periodDays("P7D"))
        assertEquals(14, PurchaseFlow.periodDays("P2W"))
        assertEquals(30, PurchaseFlow.periodDays("P1M"))
        assertEquals(365, PurchaseFlow.periodDays("P1Y"))
        assertEquals(3, PurchaseFlow.periodDays("P3D"))
        assertNull(PurchaseFlow.periodDays("P"))
        assertNull(PurchaseFlow.periodDays("soon"))
        assertEquals(
            14,
            PurchaseFlow.trialDays(PlanOffer("t", "o", listOf(phase(0, "P1W", 2), phase(2_990_000, "P1M")))),
        )
    }
}
