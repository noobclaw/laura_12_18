package com.lauraco.carbinder

import android.content.*
import android.net.Uri
import android.os.Bundle
import android.util.AtomicFile
import androidx.activity.ComponentActivity
import androidx.activity.compose.*
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*
import androidx.core.content.FileProvider
import java.io.File
import java.time.LocalDate

val red=Color(0xFFD93226)
val ink=Color(0xFF14171A)
val satin=Color(0xFFF5F6F8)
val edge=Color(0xFFE5E8ED)
val steel=Color(0xFF5D6570)
val teal=Color(0xFF0E8A78)
val tones=listOf(teal,Color(0xFFD97706),red)
val inter=FontFamily(Font(R.font.inter500,FontWeight.Normal),Font(R.font.inter700,FontWeight.Bold))
val tabs=listOf("garage","ledger","pdf")
class MainActivity:ComponentActivity() {
    private val prefs by lazy { getSharedPreferences("settings",0) }
    val store by lazy { Store(this) { error="unavailable" } }
    var lang by mutableIntStateOf(0)
    val t get()=labels
    private lateinit var labels:Strings
    var book by mutableStateOf(Book(emptyList()))
    var selected by mutableStateOf("")
    val current get()=book.cars.find { it.name==selected } ?: book.cars.firstOrNull()
    var tab by mutableIntStateOf(0)
    var page by mutableStateOf("")
    var previous=""
    var error by mutableStateOf("")
    var ask by mutableStateOf("")
    var confirm:()->Unit={}
    var batch by mutableStateOf<Import?>(null)
    var rule:Rule?=null
    var receipt=""
    var review by mutableStateOf(false)
    private var blocked=false
    private fun file(name:String)=AtomicFile(File(filesDir,name))
    private fun save(name:String,data:ByteArray) {
        val f=file(name)
        val out=f.startWrite()
        try { out.write(data); f.finishWrite(out) }
        catch(e:Exception) { f.failWrite(out); throw e }
    }
    fun commit(next:Book,snapshot:Boolean=false,select:String=selected,aha:Boolean=false,restoring:Boolean=false) {
        runCatching {
            check(!blocked || restoring)
            val data=Archive.encode(next)
            if(blocked) save("damaged-"+uid(),file("garage").readFully())
            else if(snapshot) save("previous",Archive.encode(book))
            save("garage",data)
            blocked=false
            book=next
            selected=select
            page=""
            batch=null
            if(aha) prompt()
        }.onFailure { error="error_data" }
    }
    fun prompt() {
        val now=LocalDate.now().toEpochDay()
        if(now-prefs.getLong("review",-10000)>=30) {
            prefs.edit().putLong("review",now).apply()
            review=true
        }
    }
    fun language(i:Int) {
        labels=Strings(this,i)
        prefs.edit().putInt("lang",i).apply()
        lang=i
    }
    fun gate() { previous=page; page="pro" }
    fun back() { page=if(page=="pro") previous else ""; previous="" }
    fun verify(key:String,action:()->Unit) { confirm=action; ask=key }
    fun open(url:String) {
        runCatching { startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(url))) }.onFailure { error="unavailable" }
    }
    fun privacy()=open("https://256btc.com/privacy/")
    fun rate()=open("https://play.google.com/store/apps/details?id="+packageName)
    fun share(ext:String,mime:String,data:ByteArray,aha:Boolean=false) {
        runCatching {
            val dir=File(cacheDir,"exports").apply { mkdirs() }
            val f=File(dir,"CarBinder-"+uid()+"."+ext)
            f.writeBytes(data)
            val uri=FileProvider.getUriForFile(this,packageName+".files",f)
            val intent=Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM,uri)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            startActivity(Intent.createChooser(intent,null))
            if(aha) prompt()
        }.onFailure { error="error_data" }
    }
    private fun restore(data:ByteArray) {
        val b=Archive.decode(data)
        verify("replace_book") { commit(b,true,restoring=true) }
    }
    fun undo() { runCatching { restore(file("previous").readFully()) }.onFailure { error="error_data" } }
    val pickBackup=registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if(uri!=null) runCatching { restore(contentResolver.openInputStream(uri)!!.use { it.readBytes() }) }.onFailure { error="error_data" }
    }
    val pickCSV=registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if(uri!=null) runCatching {
            batch=CSV.read(contentResolver.openInputStream(uri)!!.bufferedReader().use { it.readText() },current)
            page="scan"
        }.onFailure { error="error_data" }
    }
    override fun onResume() { super.onResume(); store.restore() }
    override fun onDestroy() { store.stop(); super.onDestroy() }
    override fun onCreate(state:Bundle?) {
        super.onCreate(state)
        language(prefs.getInt("lang",0))
        if(file("garage").baseFile.exists() || File(filesDir,"garage.bak").exists()) {
            runCatching { book=Archive.decode(file("garage").readFully()) }.onFailure { blocked=true; error="error_data" }
        } else commit(Book(listOf(demoWithReceipt())))
        store.start()
        setContent {
            MaterialTheme(colorScheme=lightColorScheme(primary=red,background=satin,surface=Color.White,onSurface=ink,onBackground=ink,outline=edge)) {
                ProvideTextStyle(TextStyle(fontFamily=inter,color=ink,fontSize=15.sp)) {
                    key(lang) { Root() }
                }
            }
        }
    }
    @OptIn(ExperimentalMaterial3Api::class)
    @Composable private fun Root() {
        BackHandler(page!="") { back() }
        val v=current
        val form=page=="service" || page=="fill" || page=="complete"
        Scaffold(topBar={
            Row(Modifier.fillMaxWidth().background(Color.White).statusBarsPadding().padding(horizontal=12.dp),
                verticalAlignment=Alignment.CenterVertically) {
                if(page!="" && !form) IconButton({back()}) { Icon(Icons.Default.Close,t("cancel")) }
                else Image(androidx.compose.ui.res.painterResource(R.drawable.ic_brand),null,Modifier.size(34.dp))
                Text(if(page=="" || form) "CarBinder" else t(page),Modifier.weight(1f).padding(start=8.dp),fontSize=20.sp,fontWeight=FontWeight.Bold)
                if(page=="") {
                    IconButton({page="share"},enabled=v!=null) { Icon(Icons.Default.Share,t("share")) }
                    IconButton({page="settings"}) { Icon(Icons.Default.Settings,t("settings")) }
                    IconButton({gate()}) { Text("♛",fontSize=27.sp,color=red) }
                }
            }
        },bottomBar={
            if(page=="") NavigationBar(containerColor=Color.White) {
                tabs.forEachIndexed { i,k ->
                    NavigationBarItem(selected=i==tab,onClick={tab=i},icon={
                        Icon(listOf(Icons.Default.DirectionsCar,Icons.Default.MenuBook,Icons.Default.PictureAsPdf)[i],null)
                    },label={ Text(t(k)) },colors=NavigationBarItemDefaults.colors(selectedIconColor=red,indicatorColor=red.copy(alpha=.09f)))
                }
            }
        }) { insets ->
            key(page,tab,v?.name) {
                Column(Modifier.padding(insets).fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
                    verticalArrangement=Arrangement.spacedBy(13.dp)) {
                    when(page) {
                        "settings" -> Settings()
                        "pro" -> Paywall()
                        "add","vehicle" -> VehicleForm(if(page=="vehicle") v else null)
                        "interval" -> Interval(requireNotNull(v),requireNotNull(rule))
                        "scan" -> Scanner()
                        "receipt" -> Photo(receipt)
                        "share" -> CardPage(requireNotNull(v))
                        else -> {
                            Switcher(v)
                            if(v!=null) when(tab) {
                                0 -> Garage(v)
                                1 -> Ledger(v)
                                else -> Binder(v)
                            } else DataButtons()
                        }
                    }
                }
            }
        }
        if(form && v!=null) ModalBottomSheet(onDismissRequest={back()},sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true)) {
            Column(Modifier.fillMaxWidth().imePadding().verticalScroll(rememberScrollState()).padding(18.dp),
                verticalArrangement=Arrangement.spacedBy(12.dp)) {
                Heading(t(page))
                EntryForm(v)
            }
        }
        if(error!="") AlertDialog(onDismissRequest={error=""},title={Text(t(error))},
            confirmButton={ TextButton({error=""}) { Text("OK") } })
        if(ask!="") AlertDialog(onDismissRequest={ask=""},title={Text(t(ask))},
            confirmButton={ TextButton({ask="";confirm()}) { Text("OK") } },
            dismissButton={ TextButton({ask=""}) { Text(t("cancel")) } })
        if(review) AlertDialog(onDismissRequest={review=false},title={Text(t("review"))},
            confirmButton={ TextButton({review=false;rate()}) { Text(t("rate")) } },
            dismissButton={ TextButton({review=false}) { Text(t("later")) } })
    }
}
