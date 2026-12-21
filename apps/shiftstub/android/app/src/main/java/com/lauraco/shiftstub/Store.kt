package com.lauraco.shiftstub

import android.app.Activity
import android.content.Context
import android.content.res.Configuration
import android.net.Uri
import android.util.AtomicFile
import android.widget.Toast
import androidx.browser.customtabs.CustomTabsIntent
import androidx.compose.runtime.*
import com.android.billingclient.api.*
import com.android.billingclient.api.BillingClient.BillingResponseCode.*
import com.google.android.play.core.review.ReviewManagerFactory
import java.io.File
import java.util.*

val languages = listOf("en","zh-Hans","zh-Hant","ja","ko","de","fr","es","pt-BR","it")
val languageNames = listOf("English","简体中文","繁體中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano")
const val sku = "com.lauraco.shiftstub.pro_unlock"
private fun initialLanguage():String {
    val l = Locale.getDefault()
    return when(l.language) {
        "zh" -> if(l.script=="Hant" || l.country in listOf("TW","HK","MO")) "zh-Hant" else "zh-Hans"
        "pt" -> "pt-BR"
        else -> languages.firstOrNull { it==l.language } ?: "en"
    }
}

class Store(val host:Activity):PurchasesUpdatedListener {
    private val prefs = host.getSharedPreferences("shiftstub",Context.MODE_PRIVATE)
    var lang by mutableStateOf(prefs.getString("lang",null)?.takeIf { it in languages } ?: initialLanguage())
    private val contexts = mutableMapOf<String,Context>()
    fun t(key:String):String {
        val ctx = contexts.getOrPut(lang) {
            host.createConfigurationContext(Configuration(host.resources.configuration).apply {
                setLocale(Locale.forLanguageTag(lang))
            })
        }
        return ctx.getString(words[key] ?: return key)
    }
    fun notifyUser(key:String) = host.runOnUiThread { Toast.makeText(host,t(key),Toast.LENGTH_LONG).show() }
    fun link(terms:Boolean=false) {
        val url = if(terms) "https://play.google.com/about/play-terms/" else "https://256btc.com/privacy/"
        runCatching { CustomTabsIntent.Builder().build().launchUrl(host,Uri.parse(url)) }.onFailure { notifyUser("fileerror") }
    }
    fun review() {
        val manager = ReviewManagerFactory.create(host)
        manager.requestReviewFlow().addOnCompleteListener(host) {
            if(it.isSuccessful) manager.launchReviewFlow(host,it.result) else notifyUser("storeerror")
        }
    }
    var pro by mutableStateOf(prefs.getBoolean("pro",false))
        private set
    var product by mutableStateOf<ProductDetails?>(null)
    var busy by mutableStateOf(false)
    var modal by mutableStateOf("")
    fun language(value:String) {
        lang=value
        prefs.edit().putString("lang",value).apply()
    }
    private val file = AtomicFile(File(host.noBackupFilesDir,"ledger.json"))
    private var damaged = false
    var book by mutableStateOf(Ledger())
        private set
    init {
        try {
            if(file.baseFile.exists() || File(file.baseFile.path+".bak").exists()) {
                book=Ledger.restore(file.readFully())
            } else save(Ledger.sample())
        } catch(_:Exception) {
            damaged=true
            notifyUser("fileerror")
        }
    }
    fun save(next:Ledger,restore:Boolean=false):Boolean {
        if(damaged && !restore) { notifyUser("fileerror"); return false }
        return try {
            next.validate()
            val bytes=next.backup()
            val out=file.startWrite()
            try { out.write(bytes); file.finishWrite(out) }
            catch(e:Exception) { file.failWrite(out); throw e }
            check(file.readFully().contentEquals(bytes))
            book=next
            damaged=false
            true
        } catch(_:Exception) { notifyUser("fileerror"); false }
    }
    private val client=BillingClient.newBuilder(host).setListener(this)
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .build()
    private var connecting=false
    fun connect(restore: Boolean=false) {
        if(client.isReady) { query(restore); return }
        if(connecting) { if(restore) notifyUser("pending"); return }
        connecting=true
        client.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                connecting=false
                if(result.responseCode==OK) query(restore) else if(restore) notifyUser("storeerror")
            }
            override fun onBillingServiceDisconnected() { connecting=false }
        })
    }
    private fun query(restore: Boolean) {
        val type=BillingClient.ProductType.INAPP
        val item=QueryProductDetailsParams.Product.newBuilder().setProductId(sku).setProductType(type).build()
        client.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(listOf(item)).build()) { result,data ->
            product=if(result.responseCode==OK) data.productDetailsList.firstOrNull { it.productId==sku } else null
        }
        client.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(type).build()) { result,items ->
            if(result.responseCode==OK) process(items,restore,true) else if(restore) notifyUser("storeerror")
        }
    }
    private fun process(items: List<Purchase>,feedback: Boolean,full: Boolean) {
        val matching=items.filter { sku in it.products && it.packageName==host.packageName }
        val owned=matching.firstOrNull { it.purchaseState==Purchase.PurchaseState.PURCHASED }
        if(owned==null && matching.any { it.purchaseState==Purchase.PurchaseState.PENDING }) {
            if(feedback) notifyUser("pending")
            return
        }
        if(owned!=null || full) {
            pro=owned!=null
            prefs.edit().putBoolean("pro",pro).apply()
            if(feedback) notifyUser(if(pro) "forever" else "notfound")
        }
        if(owned!=null && !owned.isAcknowledged) {
            client.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(owned.purchaseToken).build()) {
                if(it.responseCode!=OK) notifyUser("storeerror")
            }
        }
    }
    override fun onPurchasesUpdated(result: BillingResult, purchases: MutableList<Purchase>?) {
        busy=false
        when(result.responseCode) {
            OK -> process(purchases.orEmpty(),true,false)
            ITEM_ALREADY_OWNED -> connect(true)
            USER_CANCELED -> Unit
            else -> notifyUser("storeerror")
        }
    }
    fun buy() {
        if(busy || pro) return
        val details=product
        if(details==null || !client.isReady) { connect(); notifyUser("storeerror"); return }
        val builder=BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(details)
        val params=builder.build()
        busy=true
        val result=client.launchBillingFlow(host,BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(params)).build())
        if(result.responseCode!=OK) {
            busy=false
            if(result.responseCode==ITEM_ALREADY_OWNED) connect(true) else notifyUser("storeerror")
        }
    }
    fun close() = client.endConnection()
}
