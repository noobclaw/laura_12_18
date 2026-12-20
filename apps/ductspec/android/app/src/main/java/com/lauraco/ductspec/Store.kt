package com.lauraco.ductspec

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
const val sku = "com.lauraco.ductspec.pro_unlock"
val defaults = mapOf("pressure" to 118.0,"suction" to 57.0,"liquidp" to 303.6,"liquid" to 90.0,"sht" to 12.0,"sct" to 10.0,"outdoor" to 95.0,"wet" to 67.0,"returnair" to 75.0,"supply" to 57.0,"flow" to 1200.0,"tons" to 3.0,"friction" to 0.08,"ratio" to 2.0,"width" to 20.0,"height" to 10.0,"diameter" to 16.0,"staticp" to 0.5,"elevation" to 0.0)
val systems = listOf("°F / PSIG","°C / kPa","°C / bar")
val reportKeys = listOf("pressure","liquidp","suction","liquid","sh","sc","air","flow","staticp","diameter","width","height","speed","friction","vp","elevation")

class Scale(val unit:String,val factor:Double=1.0,val offset:Double=0.0) {
    fun base(x:Double) = (x-offset)/factor
    fun number(x:Double,digits:Int=1) =
        if(x.isFinite()) "%.${digits}f".format(Locale.US,x*factor+offset) else ""
    fun display(x:Double):String {
        if(!x.isFinite()) return "—"
        val digits = if(unit in listOf("in.wg","in.wg/100ft","Pa/m","bar")) 3 else 1
        return number(x,digits) + (if(unit.startsWith("°")) "" else " ") + unit
    }
}
fun scale(key:String,system:Int):Scale {
    val m = system!=0
    return when(key) {
        "pressure","liquidp" -> listOf(Scale("PSIG"),Scale("kPa",6.894757293),Scale("bar",0.06894757293))[system]
        "suction","liquid","returnair","supply","outdoor","wet","bubble","dew" -> if(m) Scale("°C",5.0/9,-160.0/9) else Scale("°F")
        "sh","sc","sht","sct","glide","air" -> if(m) Scale("°C",5.0/9) else Scale("°F")
        "diameter","width","height" -> if(m) Scale("mm",25.4) else Scale("in")
        "flow" -> if(m) Scale("L/s",0.47194745) else Scale("CFM")
        "speed" -> if(m) Scale("m/s",0.00508) else Scale("FPM")
        "vp","staticp" -> if(m) Scale("Pa",249.08891) else Scale("in.wg")
        "friction" -> if(m) Scale("Pa/m",249.08891/30.48) else Scale("in.wg/100ft")
        "elevation" -> if(m) Scale("m",0.3048) else Scale("ft")
        "tons" -> Scale("TR")
        else -> Scale("")
    }
}

@Serializable
data class Job(val name:String,val model:String,val address:String,val notes:String,val fluid:String,
               val verdict:String,val material:String,val readings:Map<String,Double>,
               val date:Long=System.currentTimeMillis(),val id:String=UUID.randomUUID().toString()) {
    fun lines(s:Store):List<String> = buildList {
        add(name)
        add(java.text.DateFormat.getDateTimeInstance().format(Date(date)))
        add(model)
        if(s.include) add(address)
        add(fluid+"   ·   "+s.t(verdict))
        add(s.t(material))
        reportKeys.forEach { key -> readings[key]?.let { add(s.t(key)+"   "+s.show(key,it)) } }
        add(notes)
    }.filter { it.isNotBlank() }
}

private fun initialLanguage():String {
    val l = Locale.getDefault()
    return when(l.language) {
        "zh" -> if(l.script=="Hant" || l.country in listOf("TW","HK","MO")) "zh-Hant" else "zh-Hans"
        "pt" -> "pt-BR"
        else -> languages.firstOrNull { it==l.language } ?: "en"
    }
}

class Store(val host:Activity):PurchasesUpdatedListener {
    private val prefs = host.getSharedPreferences("ductspec",Context.MODE_PRIVATE)
    var lang by mutableStateOf(prefs.getString("lang",null)?.takeIf { it in languages } ?: initialLanguage())
    var system by mutableIntStateOf(prefs.getInt("system",0).coerceIn(0,2))
    fun settings(language:String=lang,units:Int=system) {
        lang=language
        system=units
        prefs.edit().putString("lang",lang).putInt("system",system).apply()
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
    fun link(terms:Boolean=false) {
        val url = if(terms) "https://play.google.com/about/play-terms/" else "https://256btc.com/privacy/ductspec/?lang=$lang"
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
    val pt = PT(host.assets.open("pt.csv").bufferedReader().use { it.readText() })
    val v = mutableStateMapOf<String,Double>().apply {
        putAll(defaults)
        put("elevation",prefs.getFloat("ft",0f).toDouble())
    }
    var fluid by mutableStateOf(fluids.first())
    var mode by mutableStateOf("size")
    var fixed by mutableStateOf(false)
    var flex by mutableStateOf(false)
    var branch by mutableStateOf(false)
    var include by mutableStateOf(false)
    var name by mutableStateOf("")
    var model by mutableStateOf("")
    var address by mutableStateOf("")
    var notes by mutableStateOf("")
    var verdict by mutableStateOf("pass")
    fun set(key:String,value:Double) {
        val valid = kotlin.math.abs(value)<=1e6 && (key!="elevation" || value in -1500.0..30000.0)
        v[key] = if(valid) value else Double.NaN
        if(valid && key=="elevation") prefs.edit().putFloat("ft",value.toFloat()).apply()
    }
    val ft get() = if(pro) v.getValue("elevation") else 0.0
    val sat get() = pt.at(fluid,v.getValue("pressure"),ft)
    val charge get() = Charge.solve(pt,fluid,v,fixed,ft)
    val duct get() = Duct.solve(v,mode,flex,branch)
    val air get() = Air.solve(v)
    fun show(key:String,value:Double) = scale(key,system).display(value)
    fun snapshot():Job? {
        val c = charge ?: return null
        val d = duct ?: return null
        val a = air ?: return null
        if(!v.getValue("staticp").isFinite()) return null
        val data = v.filterKeys { it in reportKeys } + mapOf("sh" to c.sh,"sc" to c.sc,"air" to a.delta,
            "elevation" to ft,"diameter" to d.diameter,"width" to d.width,"height" to d.height,
            "speed" to d.speed,"vp" to d.vp,"friction" to d.friction)
        return Job(name,model,address,notes,fluid,verdict,if(flex) "flex" else "metal",data)
    }

    private val file = AtomicFile(File(host.noBackupFilesDir,"jobs.json"))
    private var damaged = false
    private val archive = Json { encodeDefaults=true }
    var jobs by mutableStateOf<List<Job>>(try {
        if(file.baseFile.exists() || File(file.baseFile.path+".bak").exists())
            archive.decodeFromString<List<Job>>(file.readFully().decodeToString()) else emptyList()
    } catch(_:Exception) {
        damaged=true
        notifyUser("fileerror")
        emptyList()
    })
        private set
    fun write(next:List<Job>) {
        if(damaged) { notifyUser("fileerror"); return }
        try {
            val bytes = archive.encodeToString(next).encodeToByteArray()
            val out = file.startWrite()
            try { out.write(bytes); file.finishWrite(out) }
            catch(e:Exception) { file.failWrite(out); throw e }
            jobs=next
        } catch(_:Exception) { notifyUser("fileerror") }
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
            product=if(result.responseCode==OK) data.firstOrNull { it.productId==sku } else null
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
            if(!pro && fluid !in listOf("R-454B","R-410A")) fluid=fluids.first()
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
