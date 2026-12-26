package com.lauraco.cueweave

import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts.OpenDocument
import androidx.compose.runtime.*
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.*
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.util.Locale

val languages = listOf("en","zh-Hant","zh-Hans","ja","ko","de","fr","es","pt-BR","it")
val languageNames = listOf("English","繁體中文","简体中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano")
val presetNames = listOf(R.string.gold,R.string.box,R.string.cinema,R.string.third,R.string.coral,R.string.minimal)
enum class Screen { HOME, EDITOR, STYLE, MODELS, SETTINGS }

class MainActivity : ComponentActivity() {
    private val prefs by lazy { getSharedPreferences("studio",0) }
    val store by lazy { Store(this,::message) }
    var language by mutableStateOf("en")
    var projects by mutableStateOf<List<CaptionProject>>(emptyList())
    var current by mutableIntStateOf(0)
    val project get() = projects[current]
    var screen by mutableStateOf(Screen.HOME)
    private val history = mutableListOf<Screen>()
    var busy by mutableStateOf(false)
    var fps by mutableIntStateOf(0)
    var style by mutableIntStateOf(0)
    var time by mutableLongStateOf(0L)
    private var incoming: List<CaptionCue>? = null
    private val translations = mutableMapOf<String,android.content.Context>()
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val index by lazy { File(filesDir,"projects.json") }
    private val chooseVideo = registerForActivityResult(OpenDocument()) { uri ->
        if (uri != null) importMovie(uri, incoming)
        incoming = null
    }
    private val chooseText = registerForActivityResult(OpenDocument()) { uri ->
        if (uri != null) job {
            val cues = withContext(Dispatchers.IO) {
                val input = requireNotNull(contentResolver.openInputStream(uri))
                input.bufferedReader().use { SrtVttCodec.parse(it.readText()) }
            }
            if (screen == Screen.EDITOR) {
                require(cues.first().startMs < project.durationMs)
                change(WordLockedTimelineEngine(cues))
                time = cues.first().startMs
            } else {
                incoming = cues
                chooseVideo.launch(arrayOf("video/*"))
            }
        }
    }
    fun pickMovie() { incoming = null; chooseVideo.launch(arrayOf("video/*")) }
    fun pickText() = chooseText.launch(arrayOf("*/*"))
    fun t(key: Int): String {
        val code = language
        return translations.getOrPut(code) {
            createConfigurationContext(Configuration(resources.configuration).apply { setLocale(Locale.forLanguageTag(code)) })
        }.getString(key)
    }
    fun message(key: Int) = runOnUiThread { Toast.makeText(this,t(key),Toast.LENGTH_LONG).show() }
    fun openLink(url: String) {
        runCatching { startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(url))) }.onFailure { message(R.string.file_error) }
    }
    fun settings() {
        prefs.edit().putString("lang",language).putInt("fps",fps).putInt("style",style).apply()
    }
    fun go(next: Screen) {
        history.add(screen)
        screen = next
    }
    fun back() {
        if (!busy && history.isNotEmpty()) screen = history.removeAt(history.lastIndex)
    }
    fun edit(index: Int) {
        current = index
        time = if (project.demo) 12480L else 0L
        go(Screen.EDITOR)
    }
    fun file(p: CaptionProject) = File(filesDir,p.file)
    fun lastExport(p: CaptionProject) = File(filesDir,"videos/"+p.id+"-captioned.mp4")
    fun reshare() = job { send(lastExport(project),"video/mp4") }
    private fun persist() {
        runCatching {
            val temp = File(filesDir,"projects.tmp")
            temp.writeText(json.encodeToString(projects))
            check(temp.renameTo(index))
        }.onFailure { message(R.string.file_error) }
    }
    fun remove(p: CaptionProject) {
        if (p.demo) return
        projects = projects.filterNot { it.id == p.id }
        persist()
        file(p).delete()
        lastExport(p).delete()
    }
    fun update(p: CaptionProject, save: Boolean = true) {
        projects = projects.toMutableList().also { it[current] = p }
        if (save) persist()
    }
    fun change(track: WordLockedTimelineEngine) {
        update(project.copy(timeline=track,exported=false,modified=System.currentTimeMillis()))
    }
    private fun job(error: Int = R.string.file_error, task: suspend () -> Unit) {
        if (busy) return
        busy = true
        lifecycleScope.launch {
            try { task() }
            catch (e: CancellationException) { throw e }
            catch (_: Exception) { message(error) }
            finally { busy = false }
        }
    }
    private fun importMovie(uri: Uri, cues: List<CaptionCue>?) = job {
        val dest = File.createTempFile("video", ".mp4",filesDir)
        val info = withContext(Dispatchers.IO) {
            try {
                requireNotNull(contentResolver.openInputStream(uri)).use { input -> dest.outputStream().use { input.copyTo(it) } }
                ExportIntegrityVerifier.inspect(dest).also { probe ->
                    require(cues == null || cues.first().startMs < probe.duration)
                }
            } catch (e: Exception) { dest.delete(); throw e }
        }
        val result = when {
            cues != null -> WordLockedTimelineEngine(cues) to emptyList<Float>()
            info.audio -> withContext(Dispatchers.IO) {
                runCatching { OfflineSpeech.transcribe(this@MainActivity,dest,info.duration) }.getOrNull()
            }
            else -> null
        }
        if (result == null) message(R.string.speech_error)
        val track = result?.first ?: WordLockedTimelineEngine(listOf(CaptionCue(
            listOf(TimedWord(t(R.string.caption),0,minOf(info.duration,3000L))))))
        val p = CaptionProject(t(R.string.project)+" "+(projects.size+1),dest.name,info.duration,info.fps,
            minOf(info.width,info.height),track,CaptionStyle(StudioPreset.entries[style]),wave=result?.second.orEmpty())
        projects = listOf(p) + projects
        persist()
        edit(0)
    }
    private fun send(file: File, mime: String) {
        val uri = FileProvider.getUriForFile(this,"$packageName.share",file)
        val intent = Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM,uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(Intent.createChooser(intent,t(R.string.share)))
    }
    fun card(p: CaptionProject, at: Long) = job {
        val cue = p.timeline.cues.firstOrNull { at in it.startMs until it.endMs } ?: p.timeline.cues.first()
        send(withContext(Dispatchers.Default) {
            CaptionArtwork(this@MainActivity).shareCard(this@MainActivity,p,cue,at)
        },"image/png")
    }
    fun textExport(vtt: Boolean) = job {
        val file = outputFile(this,if (vtt) "vtt" else "srt")
        file.writeText(SrtVttCodec.serialize(project.timeline.cues,vtt))
        SrtVttCodec.parse(file.readText())
        send(file,if (vtt) "text/vtt" else "application/x-subrip")
    }
    fun videoExport() {
        if (!project.allowsVideo(store.pro,prefs.getBoolean("used",false))) {
            go(Screen.MODELS)
            return
        }
        job(R.string.export_error) {
            val out = NativeFPSVideoBurnInExporter.export(this,file(project),project,fps)
            val saved = lastExport(project)
            saved.parentFile?.mkdirs()
            check(out.renameTo(saved))
            if (!store.pro) prefs.edit().putBoolean("used",true).apply()
            update(project.copy(exported=true))
            send(saved,"video/mp4")
        }
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val local = Locale.getDefault()
        val code = when (local.language) {
            "zh" -> if (local.script == "Hant" || local.country in listOf("TW","HK","MO")) "zh-Hant" else "zh-Hans"
            "pt" -> "pt-BR"
            else -> languages.find { it == local.language } ?: "en"
        }
        language = prefs.getString("lang",code) ?: code
        fps = prefs.getInt("fps",0)
        style = prefs.getInt("style",0)
        val fixture = assets.open("sample_captions_fixture.json").bufferedReader().use { it.readText() }
        val demo = CaptionProject("Edit like a pro","demo.mp4",45000,60f,1080,json.decodeFromString(fixture),id="demo")
        if (!file(demo).exists()) assets.open("demo.mp4").use { input -> file(demo).outputStream().use { input.copyTo(it) } }
        projects = runCatching { json.decodeFromString<List<CaptionProject>>(index.readText()) }.getOrNull()
            ?.takeIf { it.isNotEmpty() } ?: listOf(demo)
        setContent { StudioApp() }
    }
    override fun onResume() { super.onResume(); store.refresh() }
    override fun onDestroy() { store.close(); super.onDestroy() }
}
