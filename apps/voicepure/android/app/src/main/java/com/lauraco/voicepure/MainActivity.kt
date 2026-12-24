package com.lauraco.voicepure

import android.content.Intent
import android.media.MediaPlayer
import android.net.Uri
import android.os.Bundle
import android.provider.DocumentsContract
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts.*
import androidx.compose.runtime.*
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import com.google.android.play.core.review.ReviewManagerFactory
import java.io.File
import java.util.UUID
import kotlinx.coroutines.*

val demos = listOf("wind","hum","cafe")
val formats = listOf("M4A · AAC","WAV · 16-bit","WAV · 24-bit","MP4")
private val extensions = listOf("m4a","wav","wav","mp4")
private val types = listOf("audio/mp4","audio/wav","audio/wav","video/mp4")
private val accepted = arrayOf("audio/*","video/*")

class MainActivity : ComponentActivity() {
    companion object { private var cleanedCache = false }
    lateinit var store: Store
    var sheet by mutableStateOf("")
    var result by mutableStateOf<Render?>(null)
    var mix by mutableStateOf(presets[1])
    var playing by mutableStateOf(false)
    var clean by mutableStateOf(true)
    var position by mutableFloatStateOf(0f)
    var progress by mutableStateOf("")
    var format by mutableIntStateOf(0)
    private var players = listOf<MediaPlayer>()
    private var pending = emptyList<Uri>()
    private var update: Job? = null
    private lateinit var session: File
    private val picker = registerForActivityResult(OpenDocument()) { uri ->
        if(uri!=null) load(uri)
    }
    private val folder = registerForActivityResult(OpenDocumentTree()) { tree ->
        if(tree!=null && pending.isNotEmpty() && store.pro) batch(tree,pending)
        pending = emptyList()
    }
    private val multi = registerForActivityResult(OpenMultipleDocuments()) { uris ->
        if(uris.isNotEmpty()) { pending=uris; folder.launch(null) }
    }
    private val targets = types.mapIndexed { index, mime ->
        registerForActivityResult(CreateDocument(mime)) { uri ->
            if(uri!=null) save(uri,index)
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge()
        store = Store(this)
        val root = File(cacheDir,"studio")
        if(!cleanedCache) {
            cleanedCache=true
            root.deleteRecursively()
        }
        session = File(root,UUID.randomUUID().toString()).apply { mkdirs() }
        setContent { Console(this) }
        load()
    }
    override fun onResume() { super.onResume(); store.connect() }
    override fun onStop() { pauseAudio(); super.onStop() }
    override fun onDestroy() {
        update?.cancel()
        players.forEach { it.release() }
        store.close()
        super.onDestroy()
        session.deleteRecursively()
    }
    private fun directory() = File(session,UUID.randomUUID().toString()).apply { check(mkdirs()) }
    private fun work(task: suspend () -> Unit) {
        if(progress.isNotEmpty()) return
        sheet=""
        update?.cancel()
        pauseAudio()
        progress="…"
        lifecycleScope.launch {
            try { task() }
            catch(e: CancellationException) { throw e }
            catch(_: Exception) { store.notifyUser("fileerror") }
            finally {
                result?.let { mix=it.mix }
                progress=""
            }
        }
    }
    fun pick() = picker.launch(accepted)
    fun queue() {
        if(!store.pro) { sheet="pro"; return }
        multi.launch(accepted)
    }
    private suspend fun process(source: Source, params: Mix, bits: Int = 16): Render {
        val target = File.createTempFile("clean",".wav",source.raw.parentFile)
        val context = currentCoroutineContext()
        return try { render(source,target,params,bits) { context.ensureActive() } }
        catch(e: Exception) { target.delete(); throw e }
    }
    fun load(uri: Uri? = null, kind: Int = 0, autoplay: Boolean = false) = work {
        val dir = directory()
        val params = if(uri==null) presets[listOf(1,2,0)[kind]] else mix
        try {
            val next = withContext(Dispatchers.IO) {
                val source = if(uri==null) generate(File(dir,"original.wav"),kind) else decode(this@MainActivity,uri,dir)
                process(source,params)
            }
            install(next,true)
            mix = params
            if(autoplay) toggle()
        } catch(e: Exception) {
            if(result?.source?.raw?.parentFile!=dir) dir.deleteRecursively()
            throw e
        }
    }
    private fun install(next: Render, reset: Boolean) {
        val old = result
        val keepPlaying = playing && !reset
        val saved = if(reset) 0 else players.firstOrNull()?.currentPosition ?: 0
        val pair = mutableListOf<MediaPlayer>()
        try {
            for(file in listOf(next.source.raw,next.clean)) {
                val p = MediaPlayer()
                pair.add(p)
                p.setDataSource(file.path)
                p.setOnErrorListener { _,_,_ -> pauseAudio(); store.notifyUser("fileerror"); true }
                p.prepare()
            }
        } catch(e: Exception) { pair.forEach { it.release() }; throw e }
        players.forEach { it.release() }
        players=pair
        playing=false
        result=next
        if(reset) clean=true
        compare(clean)
        seek(saved/1000f)
        pair.first().setOnCompletionListener { if(it===players.firstOrNull()) { pauseAudio(); seek(0f) } }
        if(keepPlaying) toggle()
        if(reset) old?.source?.raw?.parentFile?.deleteRecursively() else old?.clean?.delete()
    }
    fun change(params: Mix) {
        mix=params
        update?.cancel()
        val current=result ?: return
        if(current.mix==params) return
        update=lifecycleScope.launch {
            try {
                delay(180)
                val next=withContext(Dispatchers.Default) { process(current.source,params) }
                install(next,false)
            } catch(e: CancellationException) { throw e }
            catch(_: Exception) { mix=current.mix; store.notifyUser("fileerror") }
        }
    }
    fun compare(processed: Boolean) {
        clean=processed
        players.forEachIndexed { i,p ->
            val v=if(processed==(i==1)) 1f else 0f
            runCatching { p.setVolume(v,v) }
        }
    }
    fun seek(seconds: Float) {
        position=seconds.coerceIn(0f,result?.source?.seconds?.toFloat() ?: 0f)
        players.forEach { p -> runCatching { p.seekTo((position*1000).toLong(),MediaPlayer.SEEK_CLOSEST) } }
    }
    fun tick() {
        if(playing) runCatching { position=players.first().currentPosition/1000f }
    }
    private fun pauseAudio() {
        players.forEach { p -> runCatching { if(p.isPlaying) p.pause() } }
        playing=false
    }
    fun toggle() {
        if(playing) pauseAudio()
        else if(players.size==2) runCatching {
            players.forEach { it.start() }
            playing=true
        }.onFailure { pauseAudio(); store.notifyUser("fileerror") }
    }
    fun exportSheet() {
        format=if(store.wav && store.pro) 1 else 0
        sheet="export"
    }
    private fun allowed(r: Render, f: Int) = store.pro || (f==0 && store.used<3 && r.source.seconds<=90)
    fun destination() {
        val r=result ?: return
        if(!allowed(r,format)) { sheet="pro"; return }
        sheet=""
        targets[format].launch("VoicePure."+extensions[format])
    }
    private suspend fun write(r: Render, f: Int, uri: Uri, strip: Boolean) {
        val out = File(r.clean.parentFile,"out."+extensions[f])
        try {
            val file = when(f) {
                1 -> r.clean
                2 -> process(r.source,r.mix,24).clean
                else -> { encode(r,out,f==3,strip); out }
            }
            try {
                requireNotNull(contentResolver.openOutputStream(uri,"wt")).use { dest ->
                    file.inputStream().use { it.copyTo(dest) }
                }
            } finally { if(f==2) file.delete() }
        } finally { out.delete() }
    }
    private fun save(uri: Uri, f: Int) {
        val r=result ?: return
        if(!allowed(r,f) || r.mix!=mix) return
        val strip=store.strip
        work {
            withContext(Dispatchers.IO) { write(r,f,uri,strip) }
            if(!store.pro) { store.used++; store.persist() }
            store.notifyUser("saved")
        }
    }
    private fun batch(tree: Uri, items: List<Uri>) = work {
        val f=if(store.wav) 1 else 0
        val strip=store.strip
        val parent=DocumentsContract.buildDocumentUriUsingTree(tree,DocumentsContract.getTreeDocumentId(tree))
        val params=mix
        var failed=false
        for((i,uri) in items.withIndex()) {
            progress="${i+1} / ${items.size}"
            val dir=directory()
            try {
                withContext(Dispatchers.IO) {
                    val r=process(decode(this@MainActivity,uri,dir),params)
                    val dest=requireNotNull(DocumentsContract.createDocument(contentResolver,parent,types[f],
                        "VoicePure-${i+1}."+extensions[f]))
                    write(r,f,dest,strip)
                }
            } catch(e: CancellationException) { throw e }
            catch(_: Exception) { failed=true }
            finally { dir.deleteRecursively() }
        }
        store.notifyUser(if(failed) "fileerror" else "saved")
    }
    fun share() {
        val r=result ?: return
        work {
            val file=File(File(cacheDir,"exports").apply { mkdirs() },"VoicePure.png")
            val image=report(store,r)
            withContext(Dispatchers.IO) {
                file.outputStream().use { check(image.compress(android.graphics.Bitmap.CompressFormat.PNG,100,it)) }
                image.recycle()
            }
            val uri=FileProvider.getUriForFile(this@MainActivity,"$packageName.reports",file)
            startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                type="image/png"
                putExtra(Intent.EXTRA_STREAM,uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            },store.t("share")))
        }
    }
    fun review() {
        val manager=ReviewManagerFactory.create(this)
        manager.requestReviewFlow().addOnCompleteListener(this) {
            if(it.isSuccessful) manager.launchReviewFlow(this,it.result) else store.notifyUser("storeerror")
        }
    }
}
