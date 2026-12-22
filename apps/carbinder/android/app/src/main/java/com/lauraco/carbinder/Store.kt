package com.lauraco.carbinder

import android.app.Activity
import androidx.compose.runtime.*
import com.android.billingclient.api.*

class Store(private val host:Activity,private val fail:()->Unit): PurchasesUpdatedListener, BillingClientStateListener {
    private val prefs=host.getSharedPreferences("license",0)
    var pro by mutableStateOf(prefs.getBoolean("pro",false))
        private set
    var product by mutableStateOf<ProductDetails?>(null)
        private set
    private val sku="com.lauraco.carbinder.pro_unlock"
    private val client=BillingClient.newBuilder(host).setListener(this)
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection().build()
    private val type=BillingClient.ProductType.INAPP
    fun start()=client.startConnection(this)
    fun stop()=client.endConnection()
    override fun onBillingServiceDisconnected() {}
    override fun onBillingSetupFinished(result:BillingResult) {
        if(result.responseCode!=BillingClient.BillingResponseCode.OK) return
        val spec=QueryProductDetailsParams.Product.newBuilder().setProductId(sku).setProductType(type).build()
        client.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(listOf(spec)).build()) { _,details ->
            product=details.productDetailsList.firstOrNull()
        }
        restore()
    }
    fun restore(manual:Boolean=false) {
        if(!client.isReady) { if(manual) start(); return }
        client.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(type).build()) { result,list ->
            if(result.responseCode==BillingClient.BillingResponseCode.OK) {
                val active=list.filter { sku in it.products && it.purchaseState==Purchase.PurchaseState.PURCHASED }
                pro=active.isNotEmpty()
                prefs.edit().putBoolean("pro",pro).apply()
                active.filterNot { it.isAcknowledged }.forEach {
                    client.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(it.purchaseToken).build()) { response ->
                        if(response.responseCode!=0) fail()
                    }
                }
            } else if(manual) fail()
        }
    }
    override fun onPurchasesUpdated(result:BillingResult,purchases:MutableList<Purchase>?) {
        when(result.responseCode) {
            BillingClient.BillingResponseCode.OK,BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> restore(true)
            BillingClient.BillingResponseCode.USER_CANCELED -> return
            else -> fail()
        }
    }
    fun buy() {
        val details=product ?: return fail()
        val spec=BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(details)
        details.oneTimePurchaseOfferDetails?.offerToken?.let { spec.setOfferToken(it) }
        val result=client.launchBillingFlow(host,BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(spec.build())).build())
        if(result.responseCode!=0) fail()
    }
}
