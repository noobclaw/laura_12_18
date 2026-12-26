package com.lauraco.leafvox


import android.app.Activity
import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.android.billingclient.api.*

class StoreManager(context: Context) : PurchasesUpdatedListener {
    companion object { const val PRODUCT_ID = "com.lauraco.leafvox.pro" }
    private val prefs = context.getSharedPreferences("store",Context.MODE_PRIVATE)
    var pro by mutableStateOf(prefs.getBoolean(PRODUCT_ID,false))
        private set
    private var product by mutableStateOf<ProductDetails?>(null)
    val price get() = product?.oneTimePurchaseOfferDetailsList?.firstOrNull()?.formattedPrice
    var failed by mutableStateOf(false)
    private val client = BillingClient.newBuilder(context)
        .setListener(this)
        .enableAutoServiceReconnection()
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .build()

    fun connect() {
        if (client.isReady) { restore(); return }
        client.startConnection(object : BillingClientStateListener {
            override fun onBillingServiceDisconnected() = Unit
            override fun onBillingSetupFinished(result: BillingResult) {
                if (result.responseCode != BillingClient.BillingResponseCode.OK) return
                val request = QueryProductDetailsParams.Product.newBuilder()
                    .setProductId(PRODUCT_ID).setProductType(BillingClient.ProductType.INAPP).build()
                client.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(listOf(request)).build()) { _, response ->
                    product = response.productDetailsList.firstOrNull { it.productId == PRODUCT_ID }
                }
                restore()
            }
        })
    }
    fun buy(activity: Activity) {
        val details = product ?: return
        val item = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(details)
        details.oneTimePurchaseOfferDetailsList?.firstOrNull()?.offerToken?.let { item.setOfferToken(it) }
        val flow = BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(item.build())).build()
        failed = client.launchBillingFlow(activity,flow).responseCode != BillingClient.BillingResponseCode.OK
    }
    fun restore() {
        if (!client.isReady) { connect(); return }
        val params = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()
        client.queryPurchasesAsync(params) { result, purchases ->
            if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                val paid = purchases.firstOrNull { PRODUCT_ID in it.products && it.purchaseState == Purchase.PurchaseState.PURCHASED }
                pro = paid != null
                prefs.edit().putBoolean(PRODUCT_ID,pro).apply()
                if (paid != null && !paid.isAcknowledged) {
                    client.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder()
                        .setPurchaseToken(paid.purchaseToken).build()) {
                        failed = it.responseCode != BillingClient.BillingResponseCode.OK
                    }
                }
            }
        }
    }
    override fun onPurchasesUpdated(result: BillingResult, purchases: MutableList<Purchase>?) {
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK, BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> restore()
            BillingClient.BillingResponseCode.USER_CANCELED -> Unit
            else -> failed = true
        }
    }
}
