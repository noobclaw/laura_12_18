package com.lauraco.rentledger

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
import kotlinx.serialization.*
import kotlinx.serialization.json.Json
import java.io.File
import java.util.*

val languages = listOf("en","zh-Hans","zh-Hant","ja","ko","de","fr","es","pt-BR","it")
val languageNames = listOf("English","简体中文","繁體中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano")
const val sku = "com.lauraco.rentledger.pro_unlock"
private fun initialLanguage():String {
    val l = Locale.getDefault()
    return when(l.language) {
        "zh" -> if(l.script=="Hant" || l.country in listOf("TW","HK","MO")) "zh-Hant" else "zh-Hans"
        "pt" -> "pt-BR"
        else -> languages.firstOrNull { it==l.language } ?: "en"
    }
}

class Store(val host:Activity):PurchasesUpdatedListener {
    private val prefs = host.getSharedPreferences("rentledger",Context.MODE_PRIVATE)
    var lang by mutableStateOf(prefs.getString("lang",null)?.takeIf { it in languages } ?: initialLanguage())
    fun language(value:String) {
        lang=value
        prefs.edit().putString("lang",value).apply()
    }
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
    fun link() {
        val url = "https://256btc.com/privacy/"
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
    fun savedRecord() {
        val count=prefs.getInt("savedRecords",0)+1
        prefs.edit().putInt("savedRecords",count).apply()
        if(count==3) page="rate"
    }
    var tab by mutableStateOf("roll")
    var page by mutableStateOf("roll")
    var month by mutableStateOf(first(today))
    var selected by mutableStateOf("")
    var editing by mutableStateOf("")
    var imports by mutableStateOf(emptyList<Rental>())
    var csvSource=""
    var csvHeader=emptyList<String>()
    var mapping by mutableStateOf(emptyList<Int>())
    var replacement by mutableStateOf<Book?>(null)
    var locked by mutableStateOf(prefs.contains("pin"))
    var enabled by mutableStateOf(locked)
    private fun hash(pin:String,salt:String):String {
        val spec=javax.crypto.spec.PBEKeySpec(pin.toCharArray(),salt.encodeToByteArray(),120000,256)
        return java.util.Base64.getEncoder().encodeToString(javax.crypto.SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded)
    }
    fun pin(pin:String) {
        if(pin.length!=4 || !pin.all { it in '0'..'9' }) { notifyUser("invalid"); return }
        if(enabled) {
            val now=System.currentTimeMillis()
            if(now<prefs.getLong("retry",0L)) { notifyUser("locked"); return }
            if(hash(pin,prefs.getString("salt","")!!)!=prefs.getString("pin","")) {
                val n=prefs.getInt("fails",0)+1
                prefs.edit().putInt("fails",n).putLong("retry",now+(if(n>=5) 30000 else 0)).apply()
                notifyUser("locked")
                return
            }
            prefs.edit().remove("fails").remove("retry").apply()
            if(locked) { locked=false; return }
            prefs.edit().remove("pin").remove("salt").apply()
            enabled=false
        } else {
            val salt=uid()
            prefs.edit().putString("salt",salt).putString("pin",hash(pin,salt)).apply()
            enabled=true
        }
        page="settings"
    }
    private val file=AtomicFile(File(host.noBackupFilesDir,"ledger.json"))
    private var damaged=false
    var book by mutableStateOf(Book())
        private set
    val current get()=book.units.find { it.id==selected } ?: book.units.firstOrNull()
    init {
        try {
            if(file.baseFile.exists() || File(file.baseFile.path+".bak").exists())
                book=codec.decodeFromString<Book>(file.readFully().decodeToString()).validated()
            else write(Book.sample())
        } catch(_:Exception) { damaged=true; notifyUser("fileerror") }
    }
    fun attempt(action:()->Unit) {
        try { action() }
        catch(_:IllegalArgumentException) { notifyUser("invalid") }
        catch(_:Exception) { notifyUser("fileerror") }
    }
    fun write(next:Book,restore:Boolean=false) {
        check(!damaged || restore)
        val bytes=codec.encodeToString(next.validated()).encodeToByteArray()
        val out=file.startWrite()
        try { out.write(bytes); file.finishWrite(out) }
        catch(e:Exception) { file.failWrite(out); throw e }
        book=next
        damaged=false
    }
    fun export(name:String,data:ByteArray,type:String) = attempt {
        val dir=File(host.cacheDir,"sheets").apply { mkdirs() }
        val cutoff=System.currentTimeMillis()-86400000
        dir.listFiles()?.filter { it.isFile && it.lastModified()<cutoff }?.forEach { it.delete() }
        val output=File(dir,uid()+"-"+name).apply { writeBytes(data) }
        val uri=androidx.core.content.FileProvider.getUriForFile(host,host.packageName+".sheets",output)
        val intent=android.content.Intent(android.content.Intent.ACTION_SEND).apply {
            setType(type)
            putExtra(android.content.Intent.EXTRA_STREAM,uri)
            addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        host.startActivity(android.content.Intent.createChooser(intent,null))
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
