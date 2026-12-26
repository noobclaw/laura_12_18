package com.lauraco.cueweave

import android.graphics.SurfaceTexture
import android.media.MediaPlayer
import android.view.Surface
import android.view.TextureView
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.CallMerge
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlinx.coroutines.delay
import kotlin.math.*

@Composable
fun MainActivity.CaptionStudioEditorView() {
    val p = project
    val track = p.timeline
    val i = track.cues.indexOfLast { it.startMs <= time }.coerceAtLeast(0)
    val cue = track.cues[i]
    val j = cue.words.indexOfLast { it.startMs <= time }.coerceAtLeast(0)
    val word = cue.words[j]
    val player = remember { MediaPlayer() }
    var ready by remember { mutableStateOf(false) }
    var playing by remember { mutableStateOf(false) }
    var ratio by remember { mutableFloatStateOf(9f/16f) }
    var safe by remember { mutableStateOf(true) }
    var editing by remember { mutableStateOf<TimedWord?>(null) }
    var changeText by remember { mutableStateOf("") }
    val art = remember { CaptionArtwork(this) }
    fun seek(ms: Long) {
        time = ms.coerceIn(0L,p.durationMs)
        if (ready) player.seekTo(time,MediaPlayer.SEEK_CLOSEST)
    }
    fun pause() {
        if (ready) player.pause()
        playing = false
    }
    fun startEditing(target: TimedWord) {
        pause()
        seek(target.startMs)
        editing = target
        changeText = target.text
    }
    fun step(delta: Int) {
        val all = track.words
        seek(all[(all.indexOf(word)+delta).coerceIn(all.indices)].startMs)
    }
    DisposableEffect(player) {
        val observer = LifecycleEventObserver { _,event -> if (event == Lifecycle.Event.ON_PAUSE) pause() }
        lifecycle.addObserver(observer)
        player.setOnPreparedListener {
            ready = true
            if (it.videoHeight > 0) ratio = it.videoWidth.toFloat()/it.videoHeight
            seek(time)
        }
        player.setOnCompletionListener { playing = false; time = p.durationMs }
        player.setOnErrorListener { _,_,_ -> ready=false; playing=false; message(R.string.file_error); true }
        runCatching {
            player.setDataSource(file(p).absolutePath)
            player.prepareAsync()
        }.onFailure { message(R.string.file_error) }
        onDispose { lifecycle.removeObserver(observer); ready=false; player.release() }
    }
    LaunchedEffect(playing) {
        while (playing && ready) {
            time = player.currentPosition.toLong()
            delay(16)
        }
    }
    LaunchedEffect(track.cues.first().id) { if (ready) seek(time) }
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f).fillMaxWidth().padding(horizontal=14.dp),contentAlignment=Alignment.Center) {
            Box(Modifier.aspectRatio(ratio,matchHeightConstraintsFirst=true).clip(RoundedCornerShape(13.dp)).background(Color.Black)) {
                AndroidView(factory={ ctx ->
                    TextureView(ctx).apply {
                        surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                            override fun onSurfaceTextureAvailable(texture: SurfaceTexture, w: Int, h: Int) {
                                val surface = Surface(texture)
                                player.setSurface(surface)
                                surface.release()
                            }
                            override fun onSurfaceTextureSizeChanged(texture: SurfaceTexture,w: Int,h: Int) {}
                            override fun onSurfaceTextureUpdated(texture: SurfaceTexture) {}
                            override fun onSurfaceTextureDestroyed(texture: SurfaceTexture) = true
                        }
                    }
                },modifier=Modifier.fillMaxSize())
                Canvas(Modifier.fillMaxSize()) {
                    if (time in cue.startMs until cue.endMs)
                        art.draw(drawContext.canvas.nativeCanvas,cue,p.style,time,size.width,size.height)
                    if (safe) drawRect(Gold,Offset(size.width*0.05f,size.height*0.07f),Size(size.width*0.84f,size.height*0.74f),
                        style=Stroke(width=1.5f,pathEffect=PathEffect.dashPathEffect(floatArrayOf(6f,5f))))
                }
                if (safe) Text(t(R.string.safe).uppercase(),Modifier.padding(11.dp).background(Color.Black.copy(0.5f)),
                    color=Gold,fontSize=9.sp,fontFamily=FontFamily.Monospace)
            }
        }
        Row(Modifier.padding(horizontal=13.dp),verticalAlignment=Alignment.CenterVertically) {
            Text(clock(time)+" / "+clock(p.durationMs),Modifier.weight(1f),fontFamily=FontFamily.Monospace,fontSize=12.sp)
            IconButton({ step(-1) },Modifier.width(37.dp)) { Icon(Icons.Outlined.SkipPrevious,null,tint=White) }
            IconButton({
                if (ready) {
                    if (playing) pause() else {
                        editing=null
                        if (time >= p.durationMs) seek(0)
                        player.start()
                        playing=true
                    }
                }
            }) { Icon(if (playing) Icons.Outlined.Pause else Icons.Outlined.PlayArrow,null,tint=White) }
            IconButton({ step(1) },Modifier.width(37.dp)) { Icon(Icons.Outlined.SkipNext,null,tint=White) }
            IconButton({ pause(); editing=null; pickText() }) { Icon(Icons.Outlined.FileOpen,t(R.string.import_srt),tint=White) }
        }
        Column(Modifier.background(Deck).padding(vertical=10.dp),verticalArrangement=Arrangement.spacedBy(9.dp)) {
            Row(Modifier.padding(horizontal=14.dp),verticalAlignment=Alignment.CenterVertically) {
                Title(t(R.string.track),15,Modifier.weight(1f))
                Icon(Icons.Outlined.Lock,null,Modifier.size(14.dp),tint=Gold)
                Text(" "+t(R.string.locked),color=Gold,fontSize=12.sp)
            }
            Canvas(Modifier.fillMaxWidth().height(56.dp).pointerInput(p.id) {
                detectHorizontalDragGestures(onDragStart={ pause(); editing=null }) { event,dx ->
                    event.consume()
                    seek(time-(dx*3600/size.width).roundToLong())
                }
            }) {
                val label = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                    color=Muted.toArgb()
                    textSize=10.sp.toPx()
                    typeface=android.graphics.Typeface.MONOSPACE
                }
                for (s in time/1000-2..time/1000+2) if (s >= 0) {
                    drawContext.canvas.nativeCanvas.drawText(clock(s*1000).dropLast(4),center.x+(s*1000-time)*size.width/3600, label.textSize,label)
                }
                for (n in -60..60) {
                    val at = time+n*30
                    if (at !in 0..p.durationMs) continue
                    val k = (at*32/1000).toInt()
                    val height = if (p.demo) abs(sin(k*0.43f)) else sqrt(p.wave.getOrNull(k) ?: 0f)
                    val peak = (2+height*12).dp.toPx()
                    val x = center.x+n*size.width/120
                    val y = size.height*0.65f
                    drawLine(if (at in word.startMs until word.endMs) Red else Muted,
                        Offset(x,y-peak),Offset(x,y+peak),1.5.dp.toPx())
                }
                drawLine(Red,Offset(center.x,0f),Offset(center.x,size.height),2.dp.toPx())
                drawCircle(Red,5.dp.toPx(),Offset(center.x,5.dp.toPx()))
            }
            val target = editing
            if (target == null) {
                val list = rememberLazyListState()
                LaunchedEffect(word.id) { list.scrollToItem(maxOf(0,j-2)) }
                LazyRow(Modifier.fillMaxWidth(),state=list,contentPadding=PaddingValues(horizontal=14.dp),
                    horizontalArrangement=Arrangement.spacedBy(5.dp)) {
                    itemsIndexed(cue.words,key={ _,w -> w.id }) { index,w ->
                        Text(w.text,Modifier.clip(RoundedCornerShape(7.dp)).background(if (index == j) Red else Edge)
                            .clickable { startEditing(w) }.padding(horizontal=12.dp,vertical=9.dp),fontWeight=FontWeight.Bold,fontSize=13.sp)
                    }
                }
            } else Row(Modifier.padding(horizontal=12.dp),verticalAlignment=Alignment.CenterVertically) {
                OutlinedTextField(changeText,{changeText=it},Modifier.weight(1f),singleLine=true)
                TextButton({
                    runCatching { change(track.editWordText(cue.id,target.id,changeText)); editing=null }
                        .onFailure { message(R.string.file_error) }
                }) { Text("OK") }
                IconButton({editing=null}) { Icon(Icons.Outlined.Close,null,tint=White) }
            }
            HorizontalDivider(color=Edge)
            Row {
                val controls = listOf(R.string.edit to Icons.Outlined.Edit,R.string.split to Icons.Outlined.ContentCut,
                    R.string.merge to Icons.AutoMirrored.Outlined.CallMerge,R.string.emphasis to Icons.Outlined.FormatBold,
                    R.string.style to Icons.Outlined.TextFields,R.string.safe to Icons.Outlined.CropFree)
                controls.forEachIndexed { idx,(label,icon) ->
                    val color = if (idx == 5 && safe || idx == 3 && word.isEmphasized) Gold else Muted
                    Column(Modifier.weight(1f).clickable {
                        editing = null
                        when (idx) {
                            0 -> startEditing(word)
                            1 -> change(track.splitCue(cue.id,j))
                            2 -> track.cues.getOrNull(i+1)?.let { change(track.mergeCues(cue.id,it.id)) }
                            3 -> change(track.copy(cues=track.cues.map { c ->
                                if (c.id != cue.id) c else c.copy(words=c.words.map {
                                    if (it.id == word.id) it.copy(isEmphasized = !it.isEmphasized) else it
                                })
                            }))
                            4 -> go(Screen.STYLE)
                            else -> safe = !safe
                        }
                    },horizontalAlignment=Alignment.CenterHorizontally) {
                        Icon(icon,null,Modifier.size(21.dp),tint=color)
                        Text(t(label),color=color,fontSize=11.sp,maxLines=2)
                    }
                }
            }
        }
    }
}
