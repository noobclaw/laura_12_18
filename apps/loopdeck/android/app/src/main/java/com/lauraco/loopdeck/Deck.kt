package com.lauraco.loopdeck

import android.content.*
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.media.*
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.provider.OpenableColumns
import androidx.compose.runtime.*
import androidx.core.content.FileProvider
import kotlinx.coroutines.*
import kotlinx.serialization.*
import kotlinx.serialization.json.Json
import java.io.File
import java.util.*

fun stamp(sec:Double):String {
    val ticks=(sec*10+0.5).toLong()
    return "%02d:%02d.%d".format(Locale.US,ticks/600,ticks/10%60,ticks%10)
}
class Deck(val s:Store,val scope:CoroutineScope) {
    val host=s.host
    private val prefs=host.getSharedPreferences("deck",Context.MODE_PRIVATE)
    private val root=host.noBackupFilesDir
    var tracks by mutableStateOf(Json.decodeFromString<List<Song>>(prefs.getString("tracks","[]")!!))
    var song by mutableStateOf(demos.first())
    var prepared by mutableStateOf<Prepared?>(null)
    var busy by mutableStateOf(false)
    var stage by mutableStateOf(Stage())
    var collapsed by mutableStateOf(false)
    var full by mutableStateOf(false)
    var region by mutableStateOf(Region(3.0,13.0))
    val length get()=prepared?.length ?: 16.0
    var position by mutableDoubleStateOf(3.0)
    var loop by mutableStateOf(true)
    var playing by mutableStateOf(false)
    var tempo by mutableIntStateOf(75)
    var st by mutableIntStateOf(-2)
    var cents by mutableIntStateOf(0)
    var gains by mutableStateOf(listOf(0,0,0))
    var marks by mutableStateOf<List<Section>>(emptyList())
    var removed by mutableStateOf<Pair<Int,Section>?>(null)
    var ramp by mutableStateOf(Ramp())
    var training by mutableStateOf(false)
    var wraps by mutableIntStateOf(0)
    val engine:Transport=Transport(scope) { sec,delta,end ->
        if(playing) {
            position=sec
            if(end) pause()
            else if(delta>0) {
                wraps+=delta
                if(training && s.pro) { tempo=ramp.rate(wraps); tune() }
                publish()
            }
        }
    }
    private val session=MediaSession(host,"LoopDeck")
    private val audioManager=requireNotNull(host.getSystemService(AudioManager::class.java))
    private val focus=AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
        .setOnAudioFocusChangeListener { change -> if(change<0 && playing) pause() }.build()
    init {
        session.setCallback(object: MediaSession.Callback() {
            override fun onPlay()=play()
            override fun onPause()=pause()
            override fun onFastForward()=seek(position+5)
            override fun onRewind()=seek(position-5)
            override fun onSeekTo(pos:Long)=seek(pos/1000.0)
        })
        session.isActive=true
        if(!prefs.getBoolean("welcome",false)) s.modal="library"
        load(demos.first())
        scope.launch {
            while(isActive) {
                if(playing) runCatching { engine.poll() }.onFailure { fail() }
                delay(if(playing) 8L else 120L)
            }
        }
    }
    fun dismiss() { prefs.edit().putBoolean("welcome",true).apply(); s.modal="" }
    fun close() { audioManager.abandonAudioFocusRequest(focus); session.release(); engine.close(); s.close() }
    private fun publish() {
        session.setPlaybackState(PlaybackState.Builder().setActions(PlaybackState.ACTION_PLAY or
            PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_REWIND or
            PlaybackState.ACTION_FAST_FORWARD or PlaybackState.ACTION_SEEK_TO)
            .setState(if(playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                (position*1000).toLong(),if(playing) tempo/100f else 0f).build())
    }
    private fun fail() { pause(); s.notifyUser("fileerror") }
    private fun task(block:suspend ()->Unit) {
        if(busy) return
        busy=true
        scope.launch {
            try { block() }
            catch(e:Exception) { if(e is CancellationException) throw e; fail() }
            finally { busy=false }
        }
    }
    fun gate(block:()->Unit) { if(s.pro) block() else s.modal="pro" }
    private fun persist(next:List<Song>) {
        prefs.edit().putString("tracks",Json.encodeToString(next)).apply()
        tracks=next
    }
    fun remove(track:Song) {
        if(busy || track.demo) return
        if(song==track) { pause(); load(demos.first()) }
        persist(tracks-track)
        prefs.edit().remove(track.id).apply()
        File(root,track.id).delete()
    }
    fun load(item:Song?,uri:Uri?=null) {
        if(busy) return
        if(uri!=null && !allowed(tracks.size,s.pro)) { s.modal="pro"; return }
        pause()
        task {
            val track=item ?: withContext(Dispatchers.IO) {
                val name=host.contentResolver.query(requireNotNull(uri),arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)
                    ?.use { if(it.moveToFirst()) it.getString(0) else null } ?: s.t("local")
                Song(UUID.randomUUID().toString(),name)
            }
            val file=File(root,track.id)
            try {
                val (p,player)=withContext(Dispatchers.IO) {
                    if(uri!=null) host.contentResolver.openInputStream(uri)!!.use { input ->
                        file.outputStream().use { input.copyTo(it) }
                    }
                    if(track.demo && file.length()!=44L+2L*Sound.hz*lengths[demos.indexOf(track)])
                        Sound.demo(demos.indexOf(track),file)
                    val next=Prepared.load(file,host.cacheDir,track.demo)
                    try { next to engine.prepare(next) }
                    catch(e:Exception) { next.discard(); throw e }
                }
                engine.open(p,player)
                prepared=p; song=track
                if(uri!=null) persist(tracks+track)
                stage=Stage(); collapsed=false; full=false
                removed=null; training=false; wraps=0
                tempo=if(track.demo) 75 else 100
                st=if(track.demo) -2 else 0
                cents=0; gains=listOf(0,0,0)
                loop=track.demo
                region=if(track.demo) Region(length*0.2,length*0.8) else Region(0.0,length)
                position=region.a
                val initial=if(track.demo) listOf(
                    Section("intro",0.0,length/4,100,0,"0,0,0"),snapshot("riff"),
                    Section("solo",length*0.7,length,85,0,"0,0,0")) else emptyList()
                marks=prefs.getString(track.id,null)?.let { Json.decodeFromString<List<Section>>(it) } ?: initial
                if(p.video) engine.preview(position)
                session.setMetadata(MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE,song.title)
                    .putLong(MediaMetadata.METADATA_KEY_DURATION,(length*1000).toLong()).build())
                publish()
                if(item!=demos.first() || uri!=null) dismiss()
            } catch(e:Exception) { if(uri!=null && track !in tracks) file.delete(); throw e }
        }
    }
    fun pause() {
        if(playing) audioManager.abandonAudioFocusRequest(focus)
        playing=false; engine.stop(); publish()
    }
    fun tune() {
        try { engine.tune(tempo,st,cents,if(s.pro) gains else listOf(0,0,0)); publish() }
        catch(e:Exception) { fail() }
    }
    fun play() {
        val p=prepared ?: return
        if(busy) return
        if(!playing && audioManager.requestAudioFocus(focus)!=AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            s.notifyUser("fileerror"); return
        }
        engine.stop()
        if(position>=length || loop && (position<region.a || position>=region.b)) position=if(loop) region.a else 0.0
        val pos=position
        val r=region
        playing=true
        val stream=loop && !p.video && p.pcm!=null
        try {
            tune()
            try { engine.start(pos,r,loop,stream) }
            catch(e:Exception) {
                if(!stream) throw e
                engine.start(pos,r,loop,false)
            }
        } catch(e:Exception) { fail() }
    }
    fun seek(to:Double) {
        position=if(loop) to.coerceIn(region.a,maxOf(region.a,region.b-0.001)) else to.coerceIn(0.0,length)
        if(playing) play() else {
            if(prepared?.video==true) engine.preview(position)
            publish()
        }
    }
    fun trim(first:Boolean,to:Double) { region=region.move(first,to,length); seek(position) }
    fun snapshot(title:String)=Section(title,region.a,region.b,tempo,st,gains.joinToString(","),cents)
    fun write(next:List<Section>) {
        prefs.edit().putString(song.id,Json.encodeToString(next)).apply()
        marks=next
    }
    fun apply(m:Section) {
        training=false; wraps=0; loop=true
        region=Region(m.startSec,minOf(length,m.endSec))
        tempo=m.tempoPct; st=m.pitchSemitones; cents=m.cents
        gains=if(s.pro) m.gains() else listOf(0,0,0)
        tune(); seek(region.a)
    }
    fun merge(uri:Uri) = gate {
        task {
            val data=withContext(Dispatchers.IO) {
                host.contentResolver.openInputStream(uri)!!.use { input ->
                    val bytes=ByteArray(4194305)
                    var n=0
                    while(n<bytes.size) {
                        val read=input.read(bytes,n,bytes.size-n)
                        if(read<=0) break
                        n+=read
                    }
                    Pack.merge(bytes.copyOf(n),length,marks)
                }
            }
            write(data); s.notifyUser("done"); dismiss()
        }
    }
    fun share(type:String) {
        val p=prepared ?: return
        if(type!="png" && !s.pro) { s.modal="pro"; return }
        val r=if(loop) region else Region(0.0,length)
        val mark=snapshot(song.title)
        val file=File(File(host.cacheDir,"share").apply { mkdirs() },"LoopDeck.$type")
        task {
            withContext(Dispatchers.IO) {
                when(type) {
                    "wav" -> p.samples().use { it.export(file,r,mark.tempoPct,mark.pitchSemitones,mark.cents,mark.gains()) }
                    "loopdeck" -> file.writeBytes(Pack(song.title,marks.ifEmpty { listOf(snapshot(s.t("loop"))) }).bytes())
                    else -> card(file,p,mark)
                }
            }
            val uri=FileProvider.getUriForFile(host,host.packageName+".sheets",file)
            val intent=Intent(Intent.ACTION_SEND).setType(when(type) {
                "wav" -> "audio/wav"; "png" -> "image/png"; else -> "application/octet-stream"
            }).putExtra(Intent.EXTRA_STREAM,uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            host.startActivity(Intent.createChooser(intent,s.t("share")))
            dismiss()
        }
    }
    private fun card(file:File,p:Prepared,m:Section) {
        val b=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
        val c=Canvas(b)
        c.drawColor(0xff111016.toInt())
        val pen=Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface=Typeface.DEFAULT_BOLD }
        fun line(text:String,y:Float,size:Float,color:Long=0xfff8f7fc) {
            pen.textSize=size; pen.color=color.toInt()
            c.drawText(text.take(pen.breakText(text,true,940f,null)),70f,y,pen)
        }
        line("LoopDeck",150f,74f,0xfff59e0b)
        line(s.t("card"),300f,48f)
        line(m.title,420f,82f)
        pen.strokeWidth=4f
        p.peaks.forEachIndexed { i,v ->
            val sec=i*p.length/160
            pen.color=if(sec in m.startSec..m.endSec) 0xfff59e0b.toInt() else 0xff645e78.toInt()
            c.drawLine(70+i*5.9f,685-v*174,70+i*5.9f,688+v*174,pen)
        }
        line(stamp(m.startSec)+"  —  "+stamp(m.endSec),980f,66f)
        line("${m.tempoPct}%   ${m.pitchSemitones} st   ${m.cents} ¢",1160f,76f,0xff06b6d4)
        line(s.t("loop")+" × "+wraps,1270f,48f)
        file.outputStream().use { check(b.compress(Bitmap.CompressFormat.PNG,100,it)) }
        b.recycle()
    }
}
