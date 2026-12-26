package com.lauraco.leafvox

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource as tr
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

import android.Manifest
import android.content.Context
import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts.*
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.text.TextStyle
import androidx.core.content.FileProvider
import com.google.android.play.core.review.ReviewManagerFactory
import kotlinx.coroutines.*
import java.io.File
import java.util.Locale

val languages = listOf("en","zh-TW","zh-CN","ja","ko","de","fr","es","pt-BR","it")
val speechTags = listOf("en-US","zh-TW","zh-CN","ja-JP","ko-KR","de-DE","fr-FR","es-ES","pt-BR","it-IT")
val Forest = Brush.linearGradient(listOf(Color(0xFF1D594E),Color(0xFF0D312B)))
val Amber = Color(0xFFD9822B)
val Paper = Color(0xFFF7F4EC)
val Emerald = Color(0xFF14453D)
val Ink = Color(0xFF17211E)
val Inter = FontFamily(Font(R.font.inter500,FontWeight.Normal),Font(R.font.inter700,FontWeight.Bold))
val Serif = FontFamily.Serif
val Round = RoundedCornerShape(21.dp)
val pine @Composable get() = MaterialTheme.colorScheme.primary
val card @Composable get() = MaterialTheme.colorScheme.surface
val ink @Composable get() = MaterialTheme.colorScheme.onSurface

class MainActivity : ComponentActivity() {
    private val player get() = (application as LeafApp).player
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            val language = player.shelf.language
            val config = Configuration(LocalConfiguration.current).apply { setLocale(Locale.forLanguageTag(language)) }
            val context = remember(language,config) { createConfigurationContext(config) }
            val prefs = getSharedPreferences("prefs",Context.MODE_PRIVATE)
            var dark by remember { mutableStateOf(prefs.getBoolean("dark",false)) }
            val colors = if (dark) darkColorScheme(primary = Color(0xFF9BD6C2),background = Color(0xFF111615),
                surface = Color(0xFF1A2220),onSurface = Paper,onBackground = Paper)
            else lightColorScheme(primary = Emerald,background = Paper,surface = Color.White,onSurface = Ink,onBackground = Ink)
            CompositionLocalProvider(LocalContext provides context,LocalConfiguration provides config) {
                MaterialTheme(colorScheme = colors, typography = Typography(
                    bodyLarge = TextStyle(fontFamily = Inter,fontSize = 16.sp),
                    bodyMedium = TextStyle(fontFamily = Inter,fontSize = 14.sp),
                    labelLarge = TextStyle(fontFamily = Inter,fontWeight = FontWeight.Bold,fontSize = 15.sp))) {
                    Surface(color = colors.background,modifier = Modifier.fillMaxSize()) {
                        AppScreen(player,this@MainActivity,dark) { dark = it; prefs.edit().putBoolean("dark",it).apply() }
                    }
                }
            }
        }
    }
    override fun onStop() { player.save(); super.onStop() }
    fun review() {
        val manager = ReviewManagerFactory.create(this)
        manager.requestReviewFlow().addOnSuccessListener { manager.launchReviewFlow(this,it) }
    }
}
enum class Screen { Library, Reader, Layout, Settings, Voices }

@Composable
fun AppScreen(p: SpeechController, activity: MainActivity,dark: Boolean,toggleDark: (Boolean)->Unit) {
    var stack by remember { mutableStateOf(listOf(Screen.Library)) }
    fun go(next: Screen) { stack = stack + next }
    fun back() { if (stack.size > 1) stack = stack.dropLast(1) }
    BackHandler(stack.size > 1) { back() }
    var sharing by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().safeDrawingPadding()) {
        when (stack.last()) {
            Screen.Library -> LibraryView(p,::go) { sharing = true }
            Screen.Reader -> ReaderPlayerView(p,::go,::back) { sharing = true }
            Screen.Layout -> SmartLayoutInspectorSheet(p,::back)
            Screen.Settings -> SettingsView(p,activity,dark,toggleDark,::go,::back)
            Screen.Voices -> VoicesAndPaywallView(p,activity,::back)
        }
    }
    if (sharing) SharePanel(p.doc,activity) { sharing = false }
    if (p.error != 0 || p.store.failed) {
        fun close() { p.error = 0; p.store.failed = false }
        AlertDialog(onDismissRequest = ::close,text = { Text(tr(if (p.error != 0) p.error else R.string.error_message)) },
            confirmButton = { TextButton(onClick = ::close) { Text(tr(R.string.done)) } })
    }
    LaunchedEffect(p.milestone) {
        if (p.milestone) {
            val prefs = activity.getSharedPreferences("prefs",Context.MODE_PRIVATE)
            val now = System.currentTimeMillis()
            if (now-prefs.getLong("review",0) >= 30L*86400000) {
                prefs.edit().putLong("review",now).apply()
                activity.review()
            }
            p.milestone = false
        }
    }
}

@Composable fun Heading(text: String,size: Int = 33) {
    Text(text,fontFamily = Serif,fontSize = size.sp,fontWeight = FontWeight.Bold,lineHeight = (size+6).sp)
}
@Composable fun Glyph(icon: ImageVector,label: String,action: ()->Unit) {
    IconButton(onClick = action) { Icon(icon,label,tint = pine) }
}
@Composable fun Panel(content: @Composable ColumnScope.()->Unit) {
    Surface(shape = Round,color = card,shadowElevation = 2.dp,border = BorderStroke(1.dp,ink.copy(alpha = .07f))) {
        Column(Modifier.fillMaxWidth().padding(14.dp),verticalArrangement = Arrangement.spacedBy(8.dp),content = content)
    }
}
@Composable fun Etching(modifier: Modifier) {
    Canvas(modifier) {
        val w = size.width
        val h = size.height
        for (i in 0..32) {
            val u = i/32f
            val path = Path().apply {
                moveTo(0f,h)
                cubicTo(w*u,h*.38f,w*(1-u),h*(.5f+u),w,h*.33f)
            }
            drawPath(path,Color(0x77FFD48A),style = androidx.compose.ui.graphics.drawscope.Stroke(1.4f))
        }
    }
}
@Composable fun bookTitle(d: Document) = if (d.sample && d.format == "TXT") tr(R.string.guide) else d.title
@Composable fun LibraryView(p: SpeechController,go: (Screen)->Unit,share: ()->Unit) {
    val context = LocalContext.current
    var choose by remember { mutableStateOf(false) }
    var paste by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var sorted by remember { mutableStateOf(false) }
    var deletion by remember { mutableStateOf<Document?>(null) }
    val scope = rememberCoroutineScope()
    fun load(action: ()->Document) {
        busy = true
        scope.launch {
            try {
                val doc = withContext(Dispatchers.IO) { action() }
                val language = speechTags[languages.indexOf(p.shelf.language).coerceAtLeast(0)]
                p.open(doc.copy(lockedLanguage = language).applyFilters(p.shelf.defaults))
                go(Screen.Reader)
            } catch (_: Exception) { p.error = R.string.error_message }
            finally { busy = false }
        }
    }
    val files = rememberLauncherForActivityResult(OpenDocument()) { uri ->
        if (uri != null) load { DocumentImporter.read(context,uri) }
    }
    val photo = remember { FileProvider.getUriForFile(context,context.packageName+".cards",
        File(File(context.cacheDir,"exports").apply { mkdirs() },"scan.jpg")) }
    val title = tr(R.string.scan_title)
    val camera = rememberLauncherForActivityResult(TakePicture()) { ok ->
        if (ok) load { try { DocumentImporter.read(context,photo,title) } finally { context.contentResolver.delete(photo,null,null) } }
    }
    val permission = rememberLauncherForActivityResult(RequestPermission()) { allowed ->
        if (allowed) runCatching { camera.launch(photo) }.onFailure { p.error = R.string.error_message }
    }
    Column(Modifier.fillMaxSize().padding(horizontal = 18.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Image(painterResource(R.mipmap.ic_launcher),null,Modifier.size(25.dp).clip(RoundedCornerShape(6.dp)))
            Text(" LeafVox",fontFamily = Serif,fontSize = 21.sp,fontWeight = FontWeight.Bold,color = pine)
            Spacer(Modifier.weight(1f))
            Glyph(Icons.Default.Share,tr(R.string.share),share)
            Glyph(Icons.Default.Settings,tr(R.string.settings)) { go(Screen.Settings) }
        }
        Heading(tr(R.string.library),40)
        Spacer(Modifier.height(16.dp))
        Button(onClick = { if (p.store.pro || p.shelf.canImportFree) choose = true else go(Screen.Voices) },
            enabled = !busy,modifier = Modifier.fillMaxWidth().height(55.dp),colors = ButtonDefaults.buttonColors(containerColor = Emerald,contentColor = Color.White)) {
            Icon(Icons.Default.Add,null); Text("   "+tr(R.string.import_doc)+"   ",fontSize = 16.sp)
            Icon(Icons.Default.DocumentScanner,null)
        }
        if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
        Row(Modifier.padding(top = 12.dp),verticalAlignment = Alignment.CenterVertically) {
            Text(tr(R.string.all_docs)+"  "+p.shelf.docs.size,fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = { sorted = !sorted }) {
                Text(tr(if (sorted) R.string.title_sort else R.string.recent)); Icon(Icons.Default.SwapVert,null)
            }
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()),verticalArrangement = Arrangement.spacedBy(13.dp)) {
            val docs = if (sorted) p.shelf.docs.sortedBy { it.title } else p.shelf.docs
            docs.forEachIndexed { i,d ->
                Book(d,i,{ p.open(d); go(Screen.Reader) },{ if (!d.sample) deletion = d })
            }
        }
        Dock(p) { go(Screen.Reader) }
    }
    if (choose) AlertDialog(onDismissRequest = { choose = false },title = { Heading(tr(R.string.import_doc),21) },
        text = {
            Column {
                TextButton(onClick = { choose = false; files.launch(arrayOf("application/pdf","application/epub+zip",
                    "application/vnd.openxmlformats-officedocument.wordprocessingml.document","text/*","image/*")) }) { Text(tr(R.string.files)) }
                TextButton(onClick = { choose = false; permission.launch(Manifest.permission.CAMERA) }) { Text(tr(R.string.camera)) }
                TextButton(onClick = { choose = false; paste = true }) { Text(tr(R.string.paste)) }
            }
        },confirmButton = { TextButton(onClick = { choose = false }) { Text(tr(R.string.cancel)) } })
    if (paste) {
        var text by remember { mutableStateOf("") }
        val name = tr(R.string.pasted_title)
        AlertDialog(onDismissRequest = { paste = false },title = { Text(tr(R.string.paste)) },
            text = { OutlinedTextField(value = text,onValueChange = { text = it },maxLines = 10) },
            confirmButton = { TextButton(enabled = text.isNotBlank(),onClick = {
                paste = false; load { DocumentImporter.document(name,"TXT",DocumentImporter.paragraphs(text)) }
            }) { Text(tr(R.string.done)) } })
    }
    deletion?.let { d ->
        AlertDialog(onDismissRequest = { deletion = null },text = { Text(d.title) },
            confirmButton = { TextButton(onClick = { p.remove(d); deletion = null }) { Text(tr(R.string.delete_doc)) } },
            dismissButton = { TextButton(onClick = { deletion = null }) { Text(tr(R.string.cancel)) } })
    }
}
@OptIn(ExperimentalFoundationApi::class)
@Composable fun Book(d: Document,index: Int,open: ()->Unit,remove: ()->Unit) {
    Panel {
        Row(Modifier.fillMaxWidth().combinedClickable(onClick = open,onLongClick = remove),
            horizontalArrangement = Arrangement.spacedBy(11.dp)) {
            val colors = listOf(Emerald,Color(0xFFAC522D),Color(0xFF435F71))
            Box(Modifier.size(68.dp,96.dp).clip(RoundedCornerShape(5.dp)).background(colors[index%3])) {
                Etching(Modifier.fillMaxSize())
                Text(bookTitle(d).take(1),Modifier.padding(10.dp),fontFamily = Serif,color = Color(0xFFFFCF80),fontSize = 30.sp)
            }
            Column(Modifier.weight(1f),verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(bookTitle(d),fontFamily = Serif,fontSize = 17.sp,fontWeight = FontWeight.Bold,maxLines = 2,overflow = TextOverflow.Ellipsis)
                val badge = if (d.blocks.any { it.column == 2 }) tr(R.string.columns)+" " else ""
                Text(badge+d.format+"  ·  "+d.pages+" "+tr(R.string.pages),fontSize = 11.sp,color = pine)
                Text("✓ "+tr(R.string.offline),fontSize = 12.sp,color = pine)
            }
            Box(contentAlignment = Alignment.Center) {
                CircularProgressIndicator(progress = { d.progress },modifier = Modifier.size(37.dp),strokeWidth = 3.dp,trackColor = ink.copy(alpha = .1f))
                Text((100*d.progress).toInt().toString()+"%",fontSize = 10.sp)
            }
        }
    }
}
@Composable fun Dock(p: SpeechController,open: ()->Unit) {
    Column(Modifier.padding(vertical = 12.dp).clip(Round).background(Forest).clickable(onClick = open)) {
        Row(Modifier.padding(15.dp),verticalAlignment = Alignment.CenterVertically) {
            Wave(1f,Modifier.size(38.dp,32.dp),true)
            Column(Modifier.weight(1f).padding(horizontal = 13.dp)) {
                Text(bookTitle(p.doc),color = Color.White,maxLines = 1,fontWeight = FontWeight.Bold,overflow = TextOverflow.Ellipsis)
                Text(time(p.duration*p.doc.progress)+" · "+tr(R.string.local_voice)+" · "+p.shelf.rate+"×",fontSize = 12.sp,color = Paper)
            }
            IconButton(onClick = p::toggle) { Icon(if (p.playing) Icons.Default.Pause else Icons.Default.PlayArrow,tr(R.string.play_pause),tint = Color.White) }
        }
        LinearProgressIndicator(progress = { p.doc.progress },modifier = Modifier.fillMaxWidth(),color = Amber,trackColor = Color.Transparent)
    }
}
