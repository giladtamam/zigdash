package com.giladtamam.zigdash

import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.Purchase.PurchaseState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** PurchaseFlow's plain codes are Play's own (play build only: it has the library). */
class BillingCodesTest {
    @Suppress("DEPRECATION")
    @Test
    fun everyPlainCodeIsPlaysConstant() {
        assertEquals(BillingResponseCode.SERVICE_TIMEOUT, PurchaseFlow.SERVICE_TIMEOUT)
        assertEquals(BillingResponseCode.FEATURE_NOT_SUPPORTED, PurchaseFlow.FEATURE_NOT_SUPPORTED)
        assertEquals(BillingResponseCode.SERVICE_DISCONNECTED, PurchaseFlow.SERVICE_DISCONNECTED)
        assertEquals(BillingResponseCode.OK, PurchaseFlow.OK)
        assertEquals(BillingResponseCode.USER_CANCELED, PurchaseFlow.USER_CANCELED)
        assertEquals(BillingResponseCode.SERVICE_UNAVAILABLE, PurchaseFlow.SERVICE_UNAVAILABLE)
        assertEquals(BillingResponseCode.BILLING_UNAVAILABLE, PurchaseFlow.BILLING_UNAVAILABLE)
        assertEquals(BillingResponseCode.ITEM_UNAVAILABLE, PurchaseFlow.ITEM_UNAVAILABLE)
        assertEquals(BillingResponseCode.DEVELOPER_ERROR, PurchaseFlow.DEVELOPER_ERROR)
        assertEquals(BillingResponseCode.ERROR, PurchaseFlow.ERROR)
        assertEquals(BillingResponseCode.ITEM_ALREADY_OWNED, PurchaseFlow.ITEM_ALREADY_OWNED)
        assertEquals(BillingResponseCode.ITEM_NOT_OWNED, PurchaseFlow.ITEM_NOT_OWNED)
        assertEquals(BillingResponseCode.NETWORK_ERROR, PurchaseFlow.NETWORK_ERROR)
        assertEquals(PurchaseState.PURCHASED, PurchaseFlow.PURCHASED)
        assertEquals(PurchaseState.PENDING, PurchaseFlow.PENDING)
    }

    @Test
    fun ourOwnCodesNeverCollideWithPlays() {
        val ours = listOf(PurchaseFlow.NO_CONNECTION, PurchaseFlow.LAUNCH_FAILED,
            PurchaseFlow.ACTIVITY_GONE, PurchaseFlow.TIMEOUT)
        assertTrue(ours.all { it < -100 })
    }
}
