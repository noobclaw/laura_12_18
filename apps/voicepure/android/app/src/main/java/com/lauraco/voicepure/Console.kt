package com.lauraco.voicepure

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import kotlinx.coroutines.delay
import java.util.Locale
import kotlin.math.*

private val night = Color(0xff0d0a1a)
private val panel = Color(0xff17122b)
private val edge = Color(0xff352958)
private val violet = Color(0xff8b5cf6)
private val lavender = Color(0xffceb5ff)
private val mint = Color(0xff55edbb)
private val green = Color(0xff10b981)
private val muted = Color(0xffb9b0d3)
private val inter = FontFamily(Font(R.font.inter500),Font(R.font.inter700,FontWeight.Bold))
private val crown = ImageVector.Builder("Pro",24.dp,24.dp,24f,24f).apply {
    path(stroke=SolidColor(Color.Black),strokeLineWidth=1.8f,strokeLineJoin=StrokeJoin.Round,strokeLineCap=StrokeCap.Round) {
        moveTo(3f,6f); lineTo(8f,11f); lineTo(12f,3f); lineTo(16f,11f)
        lineTo(21f,6f); lineTo(19f,18f); lineTo(5f,18f); close()
        moveTo(6f,21f); lineTo(18f,21f)
    }
}.build()
private val presetKeys = listOf("podcast","outdoor","fan","room","custom_mix")
private fun time(s: Float) = "%02d:%02d".format(Locale.ROOT,s.toInt()/60,s.toInt()%60)
private fun db(r: Render) = "%+.1f".format(Locale.ROOT,r.reduction)

@Composable private fun Caption(value: String, size: Int = 14, color: Color = Color.White, bold: Boolean = false) {
    Text(value,color=color,fontSize=size.sp,fontFamily=inter,fontWeight=if(bold) FontWeight.Bold else FontWeight.Normal,
        lineHeight=(size+4).sp,overflow=TextOverflow.Ellipsis,maxLines=3)
}

@Composable private fun Key(label: String, icon: ImageVector?, modifier: Modifier = Modifier,
                           fill: Color = panel, tint: Color = lavender, height: Int = 46,
                           selected: Boolean = false, action: () -> Unit) {
    val shape=RoundedCornerShape(14.dp)
    Row(modifier.defaultMinSize(minHeight=height.dp).clip(shape).background(fill)
        .border(1.dp,if(selected) violet else edge,shape).clickable(onClick=action)
        .padding(horizontal=9.dp,vertical=5.dp),verticalAlignment=Alignment.CenterVertically,
        horizontalArrangement=Arrangement.spacedBy(6.dp,Alignment.CenterHorizontally)) {
        if(icon!=null) Icon(icon,null,Modifier.size(19.dp),tint=tint)
        Caption(label,if(height<40) 12 else 13,tint,true)
    }
}

@Composable private fun ConsolePanel(hero: Boolean = false, body: @Composable ColumnScope.() -> Unit) {
    val shape=RoundedCornerShape(22.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(
        Brush.linearGradient(listOf(if(hero) Color(0xff21193b) else panel,panel)))
        .border(1.dp,edge,shape).padding(horizontal=14.dp,vertical=12.dp),content=body)
}

@Composable private fun Waveform(a: MainActivity, r: Render) {
    val maxTime=r.source.seconds.toFloat()
    val scale=max(0.001f,max(r.before.maxOrNull() ?: 0f,r.after.maxOrNull() ?: 0f))
    val head=a.position/maxTime
    Box(Modifier.fillMaxWidth().height(100.dp)) {
        Canvas(Modifier.fillMaxSize()) {
            val mid=size.height/2
            for(i in 0..14) {
                val x=i*size.width/14
                drawLine(edge,Offset(x,0f),Offset(x,size.height),1f,pathEffect=PathEffect.dashPathEffect(floatArrayOf(4f,8f)))
            }
            fun bars(values: FloatArray, color: Color) {
                val dx=size.width/values.size
                values.forEachIndexed { i,v ->
                    val h=max(1f,v/scale*mid*0.91f)
                    val x=(i+0.5f)*dx
                    drawLine(color,Offset(x,mid-h),Offset(x,mid+h),dx*0.67f,StrokeCap.Round)
                }
            }
            bars(r.before,violet)
            bars(r.after,if(a.clean) mint else green.copy(alpha=0.38f))
            val x=size.width*head.coerceIn(0f,1f)
            drawLine(Color.White,Offset(x,6f),Offset(x,size.height),2.dp.toPx())
            drawCircle(Color.White,4.dp.toPx(),Offset(x,5.dp.toPx()))
        }
        val seekLabel=a.store.t("seek")
        Slider(a.position.coerceIn(0f,maxTime),a::seek,Modifier.fillMaxSize().semantics { contentDescription=seekLabel },valueRange=0f..maxTime,
            colors=SliderDefaults.colors(thumbColor=Color.Transparent,activeTrackColor=Color.Transparent,
                inactiveTrackColor=Color.Transparent))
    }
}

@Composable private fun Hero(a: MainActivity, r: Render) {
    val store=a.store
    ConsolePanel(true) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Caption(store.t(r.source.demo?.let { demos[it] } ?: "file_track"),15,bold=true)
                if(r.source.demo!=null) Caption(store.t("demo"),10,lavender,true)
            }
            Box(Modifier.background(Color(0xff103330),RoundedCornerShape(10.dp)).padding(8.dp)) {
                Caption(if(r.mix==a.mix) db(r)+" "+store.t("removed") else "…",12,mint,true)
            }
        }
        Waveform(a,r)
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
            Caption(time(a.position),12)
            Caption(time(r.source.seconds.toFloat()),12,muted)
        }
        Row(Modifier.fillMaxWidth().padding(bottom=9.dp),horizontalArrangement=Arrangement.spacedBy(24.dp,Alignment.CenterHorizontally),
            verticalAlignment=Alignment.CenterVertically) {
            IconButton({ a.seek(a.position-10) }) { Icon(Icons.Default.FastRewind,"−10 s") }
            FilledIconButton(a::toggle,Modifier.size(48.dp),colors=IconButtonDefaults.filledIconButtonColors(Color.White,night)) {
                Icon(if(a.playing) Icons.Default.Pause else Icons.Default.PlayArrow,store.t(if(a.playing) "pause" else "play"))
            }
            IconButton({ a.seek(a.position+10) }) { Icon(Icons.Default.FastForward,"+10 s") }
        }
        Row(Modifier.background(night,RoundedCornerShape(14.dp)).padding(3.dp)) {
            for(clean in listOf(false,true)) {
                val active=a.clean==clean
                Key(if(clean) "VoicePure" else store.t("original"),if(clean) Icons.Default.AutoAwesome else Icons.Default.GraphicEq,
                    Modifier.weight(1f),if(!active) night else if(clean) Color(0xff133c37) else Color(0xff352259),
                    if(!active) muted else if(clean) mint else lavender,38) { a.compare(clean) }
            }
        }
    }
}

@Composable private fun Dial(a: MainActivity, key: String, icon: ImageVector, value: Double, range: ClosedFloatingPointRange<Float>,
                             units: String, change: (Double) -> Mix) {
    val text=if(units==" dB") "+%.1f".format(Locale.ROOT,value) else value.roundToInt().toString()
    Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(7.dp)) {
        Icon(icon,null,Modifier.size(18.dp),lavender)
        Box(Modifier.weight(1f)) { Caption(a.store.t(key)) }
        Caption(text+units,13,lavender,true)
    }
    Slider(value.toFloat(),{
        val step=if(units==" dB") 10.0 else 1.0
        a.change(change(round(it*step)/step))
    },Modifier.height(36.dp),valueRange=range,colors=SliderDefaults.colors(thumbColor=Color.White,
        activeTrackColor=violet,inactiveTrackColor=edge))
}

@Composable private fun Controls(a: MainActivity) {
    val s=a.store
    val mix=a.mix
    Row(verticalAlignment=Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { Caption(s.t("studio"),18,bold=true) }
        TextButton({ a.change(presets[1]) }) {
            Icon(Icons.Default.RestartAlt,null,Modifier.size(17.dp))
            Caption(s.t("reset"),13,lavender)
        }
    }
    Row(Modifier.horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        presetKeys.forEachIndexed { i,key ->
            val on=if(i==4) mix !in presets else mix==presets[i]
            Key(s.t(key),null,fill=if(on) Color(0xff382463) else panel,height=35,selected=on) {
                if(i<4) a.change(presets[i]) else a.sheet="custom_mix"
            }
        }
    }
    ConsolePanel {
        Dial(a,"strength",Icons.Default.GraphicEq,mix.strength,0f..100f,"%") { mix.copy(strength=it) }
        Dial(a,"natural",Icons.Default.Waves,mix.natural,0f..100f,"%") { mix.copy(natural=it) }
        Dial(a,"rumble",Icons.Default.Air,mix.wind,40f..200f," Hz") { mix.copy(wind=it) }
        Dial(a,"clarity",Icons.Default.AutoAwesome,mix.presence,0f..6f," dB") { mix.copy(presence=it) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun Sheet(a: MainActivity) {
    val s=a.store
    val which=a.sheet
    if(which.isEmpty()) return
    ModalBottomSheet(onDismissRequest={a.sheet=""},containerColor=panel,
        sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal=18.dp,vertical=10.dp)
            .navigationBarsPadding(),verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Caption(when(which) { "pro" -> "VoicePure Pro"; "export" -> s.t("export_audio"); else -> s.t(which) },21,bold=true)
            when(which) {
                "try_demo" -> demos.forEachIndexed { i,key ->
                    Key(s.t(key),Icons.Default.PlayArrow,Modifier.fillMaxWidth()) { a.load(kind=i,autoplay=true) }
                }
                "settings" -> {
                    Key(s.t("language")+" · "+languageNames[languages.indexOf(s.lang)],Icons.Default.Language,Modifier.fillMaxWidth()) { a.sheet="language" }
                    Key(s.t("privacy"),Icons.Default.Shield,Modifier.fillMaxWidth()) { s.privacy() }
                    Key(s.t("default_format")+" · "+if(s.wav) "WAV" else "M4A",Icons.Default.AudioFile,Modifier.fillMaxWidth()) {
                        if(!s.wav && !s.pro) a.sheet="pro" else { s.wav=!s.wav; s.persist() }
                    }
                    Row(verticalAlignment=Alignment.CenterVertically) {
                        Box(Modifier.weight(1f)) { Caption(s.t("strip")) }
                        Switch(s.strip,{s.strip=it; s.persist()})
                    }
                    Key(s.t("restore"),Icons.Default.Restore,Modifier.fillMaxWidth()) { s.connect(true) }
                    Key(s.t("rate"),Icons.Default.Star,Modifier.fillMaxWidth()) { a.sheet=""; a.review() }
                }
                "language" -> languageNames.forEachIndexed { i,name ->
                    Key(name,if(languages[i]==s.lang) Icons.Default.Check else null,Modifier.fillMaxWidth()) {
                        s.settings(languages[i]); a.sheet="settings"
                    }
                }
                "pro" -> {
                    Caption(s.t("benefits"),16)
                    if(s.pro) Caption(s.t("forever"),17,mint,true)
                    else {
                        val price=s.product?.oneTimePurchaseOfferDetails?.formattedPrice
                        Key(if(price==null) s.t("retry") else s.t("unlock")+" · "+price,crown,
                            Modifier.fillMaxWidth(),violet,Color.White) { if(price==null) s.connect() else s.buy() }
                    }
                    Key(s.t("restore"),Icons.Default.Restore,Modifier.fillMaxWidth()) { s.connect(true) }
                }
                "custom_mix" -> {
                    Caption(s.t("notch"))
                    for(hz in listOf(50,60)) Key("$hz Hz",if(hz==a.mix.hum) Icons.Default.Check else null,Modifier.fillMaxWidth()) {
                        a.change(a.mix.copy(hum=hz)); a.sheet=""
                    }
                }
                "export" -> {
                    if(!s.pro) Caption(s.t("free_limit")+" · "+(3-s.used).coerceAtLeast(0),14,muted)
                    formats.forEachIndexed { i,name ->
                        if(i<3 || a.result?.source?.video==true) {
                            val title=(if(i==3) s.t("video")+" · " else "")+name+if(i!=0 && !s.pro) "  Pro" else ""
                            Key(title,if(i==a.format) Icons.Default.Check else null,Modifier.fillMaxWidth(),selected=i==a.format) { a.format=i }
                        }
                    }
                    Key(s.t("save"),Icons.Default.FileDownload,Modifier.fillMaxWidth(),violet,Color.White) { a.destination() }
                }
            }
            Spacer(Modifier.height(14.dp))
        }
    }
}

@Composable fun Console(a: MainActivity) {
    val s=a.store
    val r=a.result
    val ready=r!=null && r.mix==a.mix && a.progress.isEmpty()
    LaunchedEffect(a.playing) { while(a.playing) { a.tick(); delay(50) } }
    MaterialTheme(colorScheme=darkColorScheme(primary=lavender,background=night,surface=panel,onSurface=Color.White)) {
        Surface(Modifier.fillMaxSize(),color=night) {
            Column(Modifier.background(Brush.radialGradient(listOf(Color(0xff251840),night),Offset.Zero,900f))
                .safeDrawingPadding().verticalScroll(rememberScrollState()).padding(horizontal=14.dp,vertical=8.dp),
                verticalArrangement=Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically) {
                    Image(painterResource(R.mipmap.ic_launcher),null,Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)))
                    Box(Modifier.weight(1f).padding(start=6.dp)) { Caption("VoicePure",21,bold=true) }
                    IconButton(a::share,enabled=ready) { Icon(Icons.Default.IosShare,s.t("share")) }
                    Key("Pro",crown,fill=Color(0xff342354),height=34) { a.sheet="pro" }
                    IconButton({a.sheet="settings"}) { Icon(Icons.Default.Settings,s.t("settings")) }
                }
                if(r!=null) Hero(a,r)
                Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                    Key(s.t("import_file"),Icons.Default.CreateNewFolder,Modifier.weight(1.4f),Color(0xff2c1d50)) { a.pick() }
                    Key(s.t("try_demo"),Icons.Default.GraphicEq,Modifier.weight(1f),panel,Color.White) { a.sheet="try_demo" }
                }
                Controls(a)
                Row(horizontalArrangement=Arrangement.spacedBy(9.dp)) {
                    Button(a::exportSheet,Modifier.weight(1f).height(54.dp).clip(RoundedCornerShape(16.dp))
                        .background(Brush.horizontalGradient(listOf(Color(0xff956aff),Color(0xff7544e7)))),
                        enabled=ready,colors=ButtonDefaults.buttonColors(containerColor=Color.Transparent,contentColor=Color.White)) {
                        Icon(Icons.Default.FileDownload,null)
                        Caption(if(r!=null && r.mix!=a.mix) s.t("processing") else s.t("export_audio"),16,bold=true)
                    }
                    OutlinedIconButton(a::queue,Modifier.size(54.dp),enabled=a.progress.isEmpty(),shape=RoundedCornerShape(16.dp)) {
                        Icon(Icons.Default.Layers,s.t("batch"))
                    }
                }
            }
            Sheet(a)
            if(a.progress.isNotEmpty()) androidx.compose.ui.window.Dialog(onDismissRequest={}) {
                ConsolePanel {
                    LinearProgressIndicator(Modifier.fillMaxWidth())
                    Spacer(Modifier.height(12.dp))
                    Caption(s.t("processing")+" "+a.progress)
                }
            }
        }
    }
}

fun report(s: Store, r: Render): android.graphics.Bitmap {
    val image=android.graphics.Bitmap.createBitmap(1080,1350,android.graphics.Bitmap.Config.ARGB_8888)
    val canvas=android.graphics.Canvas(image)
    val paint=android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
    canvas.drawColor(night.toArgb())
    paint.typeface=s.host.resources.getFont(R.font.inter700)
    fun line(label: String, y: Float, size: Float, color: Color) {
        paint.color=color.toArgb()
        paint.textSize=size
        paint.textSize=size*min(1f,914f/max(1f,paint.measureText(label)))
        canvas.drawText(label,82f,y,paint)
    }
    line("VoicePure",155f,78f,Color.White)
    line(s.t("report"),237f,42f,lavender)
    line(db(r)+" "+s.t("removed"),424f,94f,mint)
    val peak=max(0.001f,max(r.before.maxOrNull() ?: 0f,r.after.maxOrNull() ?: 0f))
    fun bars(values: FloatArray,y: Float,color: Color) {
        paint.color=color.toArgb()
        paint.strokeWidth=4f
        paint.strokeCap=android.graphics.Paint.Cap.ROUND
        values.forEachIndexed { i,v ->
            val h=max(2f,130f*v/peak)
            canvas.drawLine(84f+i*6.35f,y-h,84f+i*6.35f,y+h,paint)
        }
    }
    line(s.t("original"),547f,38f,lavender)
    bars(r.before,716f,violet)
    line("VoicePure",917f,38f,mint)
    bars(r.after,1080f,green)
    line(s.t("offline"),1283f,32f,muted)
    return image
}
