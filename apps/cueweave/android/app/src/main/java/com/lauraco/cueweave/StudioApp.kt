package com.lauraco.cueweave

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.*
import java.text.DateFormat
import java.util.Date
import kotlin.math.roundToInt

val Ink = Color(0xFF101217)
val Deck = Color(0xFF191C24)
val Edge = Color(0xFF2A2F3D)
val Red = Color(0xFFFF4D2E)
val Gold = Color(0xFFF5B731)
val White = Color(0xFFF4F6FA)
val Muted = Color(0xFFA8AFBF)
val Inter = FontFamily(Font(R.font.inter500,FontWeight.Medium),Font(R.font.inter700,FontWeight.Bold))
val shape = RoundedCornerShape(17.dp)
fun Modifier.panel(active: Boolean = false) = clip(shape).background(if (active) Color(0xFF281C1E) else Deck)
    .border(1.dp, if (active) Red else Edge,shape)

@Composable
fun Title(label: String,size: Int = 19, modifier: Modifier = Modifier) {
    Text(label,modifier,color=White,fontSize=size.sp,fontWeight=FontWeight.Bold,maxLines=2,overflow=TextOverflow.Ellipsis)
}
@Composable
fun Action(label: String, icon: ImageVector? = null, primary: Boolean = true, click: () -> Unit) {
    Row(Modifier.fillMaxWidth().defaultMinSize(minHeight=if (primary) 56.dp else 48.dp).clip(shape)
        .background(if (primary) Red else Deck).border(1.dp,if (primary) Red else Edge,shape)
        .clickable(onClick=click).padding(10.dp),horizontalArrangement=Arrangement.Center,verticalAlignment=Alignment.CenterVertically) {
        if (icon != null) { Icon(icon,null,tint=White); Spacer(Modifier.width(8.dp)) }
        Title(label,if (primary) 17 else 15)
    }
}

@Composable
fun MainActivity.StudioApp() {
    BackHandler(screen != Screen.HOME || busy) { back() }
    MaterialTheme(colorScheme=darkColorScheme(primary=Red,background=Ink,surface=Deck,onSurface=White)) {
        ProvideTextStyle(TextStyle(fontFamily=Inter,fontWeight=FontWeight.Medium,fontSize=15.sp,color=White)) {
            Box(Modifier.fillMaxSize().background(Ink).safeDrawingPadding().imePadding()) {
                Column(Modifier.fillMaxSize()) {
                    if (screen != Screen.HOME) {
                        val title = when (screen) {
                            Screen.EDITOR -> R.string.editor
                            Screen.MODELS -> R.string.models
                            Screen.STYLE -> R.string.style_export
                            else -> R.string.settings
                        }
                        Box(Modifier.fillMaxWidth().height(52.dp),contentAlignment=Alignment.Center) {
                            IconButton(::back,Modifier.align(Alignment.CenterStart)) {
                                Icon(Icons.AutoMirrored.Outlined.ArrowBack,null,tint=White)
                            }
                            Title(t(title),18,Modifier.padding(horizontal=56.dp))
                            if (screen == Screen.EDITOR || screen == Screen.STYLE) {
                                IconButton({card(project,time)},Modifier.align(Alignment.CenterEnd)) {
                                    Icon(Icons.Outlined.IosShare,t(R.string.share),tint=if (screen == Screen.STYLE) Red else White)
                                }
                            }
                        }
                    }
                    when (screen) {
                        Screen.HOME -> ProjectsDeckView()
                        Screen.EDITOR -> CaptionStudioEditorView()
                        Screen.STYLE -> StyleAndExportSheet()
                        Screen.SETTINGS -> SettingsView()
                        Screen.MODELS -> ModelsAndPaywallView()
                    }
                }
                if (busy) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha=0.75f)).clickable { },
                    contentAlignment=Alignment.Center) {
                    Column(horizontalAlignment=Alignment.CenterHorizontally) {
                        CircularProgressIndicator()
                        Text(t(R.string.working),Modifier.padding(16.dp))
                    }
                }
            }
        }
    }
}

private fun MediaMetadataRetriever.projectThumbnail(): Bitmap? {
    val maxWidth = 300
    val maxHeight = 440
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
        return getScaledFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, maxWidth, maxHeight)
    }

    val source = getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC) ?: return null
    if (source.width <= maxWidth && source.height <= maxHeight) return source

    val scale = minOf(maxWidth.toDouble() / source.width, maxHeight.toDouble() / source.height)
    val width = (source.width * scale).roundToInt().coerceAtLeast(1)
    val height = (source.height * scale).roundToInt().coerceAtLeast(1)
    var scaled: Bitmap? = null
    try {
        scaled = Bitmap.createScaledBitmap(source, width, height, true)
        return scaled
    } finally {
        if (scaled !== source) source.recycle()
    }
}

@Composable
fun MainActivity.ProjectsDeckView() {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement=Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Title(t(R.string.projects),34,Modifier.weight(1f))
            IconButton({ card(projects.first(),if (projects.first().demo) 12480L else 0L) }) {
                Icon(Icons.Outlined.IosShare,t(R.string.share),tint=White)
            }
            IconButton({ go(Screen.SETTINGS) }) { Icon(Icons.Outlined.Settings,t(R.string.settings),tint=White) }
        }
        Spacer(Modifier.height(3.dp))
        Action(t(R.string.new_video),Icons.Outlined.Add,click=::pickMovie)
        Action(t(R.string.import_srt),Icons.Outlined.FileOpen,false,::pickText)
        Row(Modifier.padding(top=18.dp),verticalAlignment=Alignment.CenterVertically) {
            Title(t(R.string.recent),18,Modifier.weight(1f))
            Row(Modifier.panel().clickable { go(Screen.MODELS) }.padding(7.dp),verticalAlignment=Alignment.CenterVertically) {
                Icon(Icons.Outlined.VerifiedUser,null,Modifier.size(15.dp),tint=Muted)
                Text(" "+t(R.string.local),color=Muted,fontSize=12.sp)
            }
        }
        projects.forEachIndexed { index,p ->
            key(p.id) {
                var more by remember { mutableStateOf(false) }
                val frame by produceState<ImageBitmap?>(null,p.file) {
                    value = withContext(Dispatchers.IO) {
                        val reader = MediaMetadataRetriever()
                        try {
                            reader.setDataSource(file(p).absolutePath)
                            reader.projectThumbnail()?.asImageBitmap()
                        } catch (_: Exception) { null } finally { reader.release() }
                    }
                }
                Row(Modifier.fillMaxWidth().panel().clickable { edit(index) }.padding(11.dp),
                    verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(14.dp)) {
                    Box(Modifier.size(80.dp,128.dp).clip(RoundedCornerShape(11.dp)).background(Edge)) {
                        frame?.let { Image(it,null,Modifier.fillMaxSize(),contentScale=ContentScale.Crop) }
                        Text(clock(p.durationMs).dropLast(4),Modifier.align(Alignment.BottomEnd).background(Color.Black.copy(0.65f))
                            .padding(5.dp),fontSize=11.sp,fontFamily=FontFamily.Monospace)
                    }
                    Column(Modifier.weight(1f),verticalArrangement=Arrangement.spacedBy(12.dp)) {
                        Row(verticalAlignment=Alignment.CenterVertically) {
                            Title(if (p.demo) t(R.string.demo) else p.title,17,Modifier.weight(1f))
                            Box {
                                Icon(Icons.Outlined.MoreHoriz,null,Modifier.clickable { more = true },tint=Muted)
                                DropdownMenu(more,{ more=false }) {
                                    DropdownMenuItem({Text(t(R.string.share))},{ more=false; card(p,p.timeline.cues.first().startMs) })
                                    if (!p.demo) DropdownMenuItem({Text(t(R.string.delete))},{ more=false; remove(p) })
                                }
                            }
                        }
                        Row(verticalAlignment=Alignment.CenterVertically) {
                            Text(p.fps.roundToInt().toString()+" FPS · "+p.resolution+"p",
                                Modifier.background(Edge,RoundedCornerShape(6.dp)).padding(5.dp),fontSize=12.sp,fontWeight=FontWeight.Bold)
                            Text("   "+p.timeline.words.size+" "+t(R.string.words),fontSize=12.sp,color=Muted)
                        }
                        Text((if (p.exported) "✓ "+t(R.string.exported) else "✎ "+t(R.string.draft))+
                            "  ·  "+DateFormat.getDateInstance(DateFormat.SHORT).format(Date(p.modified)),color=Muted,fontSize=12.sp)
                    }
                }
            }
        }
    }
}

fun clock(ms: Long): String = SrtVttCodec.timestamp(ms,true).let { if (ms < 3600000) it.drop(3) else it }

@Composable
fun MainActivity.StyleAndExportSheet() {
    val image = remember { assets.open("alpine.jpg").use { requireNotNull(BitmapFactory.decodeStream(it)).asImageBitmap() } }
    val art = remember { CaptionArtwork(this) }
    val sample = remember { CaptionCue(listOf(TimedWord("Keep",0,500),TimedWord("going",500,1000))) }
    val style = project.style
    fun applyStyle(s: CaptionStyle, save: Boolean = true) = update(project.copy(style=s,exported=false),save)
    Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp),verticalArrangement=Arrangement.spacedBy(15.dp)) {
        Title(t(R.string.caption_style))
        StudioPreset.entries.chunked(3).forEach { group ->
            Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                group.forEach { preset ->
                    val selected = preset == style.preset
                    Column(Modifier.weight(1f).clickable { applyStyle(style.copy(preset=preset)) },
                        horizontalAlignment=Alignment.CenterHorizontally) {
                        Box(Modifier.fillMaxWidth().height(72.dp).clip(shape).border(2.dp,if (selected) Red else Edge,shape)) {
                            Image(image,null,Modifier.fillMaxSize(),alpha=0.53f,contentScale=ContentScale.Crop)
                            Canvas(Modifier.fillMaxSize()) {
                                art.draw(drawContext.canvas.nativeCanvas,sample,CaptionStyle(preset,55f,50f),
                                    if (preset == StudioPreset.GOLD) 700L else -1L,size.width,size.height)
                            }
                            if (selected) Icon(Icons.Outlined.CheckCircle,null,Modifier.align(Alignment.TopEnd).padding(5.dp).size(16.dp),tint=Red)
                        }
                        Text(t(presetNames[preset.ordinal]),Modifier.padding(top=5.dp),fontSize=12.sp,color=if (selected) White else Muted)
                    }
                }
            }
        }
        Column(Modifier.panel().padding(14.dp)) {
            listOf(true,false).forEach { size ->
                val value = if (size) style.size else style.y
                Row(verticalAlignment=Alignment.CenterVertically) {
                    Text(t(if (size) R.string.size else R.string.position),Modifier.width(90.dp),fontSize=13.sp)
                    Slider(value,{ applyStyle(if (size) style.copy(size=it) else style.copy(y=it),false) },
                        Modifier.weight(1f),valueRange=if (size) 18f..72f else 12f..90f,onValueChangeFinished={update(project)})
                    Text(" "+value.roundToInt()+(if (size) " pt" else "%"),fontFamily=FontFamily.Monospace,fontSize=12.sp)
                }
            }
        }
        Title(t(R.string.checklist))
        val rate = project.fps.roundToInt()
        Column(Modifier.panel().padding(horizontal=15.dp)) {
            listOf(R.string.rate_fps to ((if (fps == 0 || fps >= rate) t(R.string.original)+" "+rate else fps.toString())+" FPS"),
                R.string.formats to "MP4 + SRT + VTT",R.string.integrity to "✓ "+t(R.string.on_label),R.string.cost to t(R.string.zero))
                .forEach { (key,value) ->
                    Row(Modifier.padding(vertical=13.dp)) {
                        Text(t(key),Modifier.weight(1f),color=Muted,fontSize=14.sp)
                        Text(value,color=if (key == R.string.integrity) Gold else White,fontSize=14.sp,fontWeight=FontWeight.Bold)
                    }
                    if (key != R.string.cost) HorizontalDivider(color=Edge)
                }
        }
        Action(t(R.string.export_video),Icons.Outlined.IosShare,click=::videoExport)
        if (lastExport(project).isFile) {
            Action(t(R.string.share)+" · "+t(R.string.exported)+" MP4",Icons.Outlined.IosShare,false,::reshare)
        }
        Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            listOf(false,true).forEach { vtt ->
                Box(Modifier.weight(1f)) { Action(t(R.string.export)+(if (vtt) " VTT" else " SRT"),primary=false) { textExport(vtt) } }
            }
        }
    }
}
