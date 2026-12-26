package com.lauraco.cueweave

import android.app.Activity
import androidx.compose.runtime.*
import com.android.billingclient.api.*
import com.android.billingclient.api.BillingClient.BillingResponseCode.*

class Store(private val host: Activity, private val message: (Int) -> Unit) : PurchasesUpdatedListener {
    private val prefs = host.getSharedPreferences("studio",0)
    private val sku = "com.lauraco.cueweave.pro"
    var pro by mutableStateOf(prefs.getBoolean("pro",false))
        private set
    private var product by mutableStateOf<ProductDetails?>(null)
    val price get() = product?.oneTimePurchaseOfferDetails?.formattedPrice
    private val client = BillingClient.newBuilder(host).setListener(this)
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection().build()
    private var starting = false

    fun refresh(notify: Boolean = false) {
        if (client.isReady) return query(notify)
        if (starting) return
        starting = true
        client.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                starting = false
                if (result.responseCode == OK) query(notify) else if (notify) message(R.string.store_error)
            }
            override fun onBillingServiceDisconnected() { starting = false }
        })
    }
    private fun query(notify: Boolean) {
        val type = BillingClient.ProductType.INAPP
        val item = QueryProductDetailsParams.Product.newBuilder().setProductId(sku).setProductType(type).build()
        client.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(listOf(item)).build()) { status, result ->
            if (status.responseCode == OK) product = result.productDetailsList.firstOrNull { it.productId == sku }
        }
        client.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(type).build()) { status, purchases ->
            if (status.responseCode == OK) update(purchases,notify,true) else if (notify) message(R.string.store_error)
        }
    }
    private fun update(items: List<Purchase>, notify: Boolean, full: Boolean) {
        val matching = items.filter { sku in it.products && it.packageName == host.packageName }
        val owned = matching.firstOrNull { it.purchaseState == Purchase.PurchaseState.PURCHASED }
        if (owned != null || full) {
            pro = owned != null
            prefs.edit().putBoolean("pro",pro).apply()
        }
        if (owned != null && !owned.isAcknowledged) {
            val params = AcknowledgePurchaseParams.newBuilder().setPurchaseToken(owned.purchaseToken).build()
            client.acknowledgePurchase(params) { if (it.responseCode != OK) message(R.string.store_error) }
        }
        if (notify) message(when {
            pro -> R.string.unlocked
            matching.any { it.purchaseState == Purchase.PurchaseState.PENDING } -> R.string.pending
            else -> R.string.no_purchase
        })
    }
    override fun onPurchasesUpdated(status: BillingResult, purchases: MutableList<Purchase>?) {
        when (status.responseCode) {
            OK -> update(purchases.orEmpty(),true,false)
            ITEM_ALREADY_OWNED -> refresh(true)
            USER_CANCELED -> Unit
            else -> message(R.string.store_error)
        }
    }
    fun buy() {
        if (pro) return
        val details = product
        if (details == null || !client.isReady) { refresh(); message(R.string.store_error); return }
        val item = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(details).build()
        val flow = BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(item)).build()
        if (client.launchBillingFlow(host,flow).responseCode != OK) message(R.string.store_error)
    }
    fun close() = client.endConnection()
}
