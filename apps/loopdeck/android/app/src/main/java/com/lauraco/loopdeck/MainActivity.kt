package com.lauraco.loopdeck

import android.graphics.SurfaceTexture
import android.os.Bundle
import android.view.Surface as VideoSurface
import android.view.TextureView
import androidx.activity.ComponentActivity
import androidx.activity.compose.*
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.lifecycleScope
import java.util.Locale
import kotlin.math.*

val Night=Color(0xff111016)
val DeckColor=Color(0xff1b1924)
val Well=Color(0xff252232)
val Border=Color(0xff343046)
val Amber=Color(0xfff59e0b)
val Cyan=Color(0xff06b6d4)
val Green=Color(0xff22c55e)
val Ink=Color(0xfff8f7fc)
val Muted=Color(0xffaaa5b9)
val inter=FontFamily(Font(R.font.inter500,FontWeight.Medium),Font(R.font.inter700,FontWeight.Bold))
val rounded=RoundedCornerShape(14.dp)
fun Modifier.panel(selected:Boolean=false,color:Color=DeckColor)=clip(rounded)
    .background(if(selected) Amber.copy(alpha=0.16f) else color)
    .border(1.dp,if(selected) Amber else Border,rounded)

class MainActivity:ComponentActivity() {
    private lateinit var d:Deck
    override fun onCreate(state:Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge()
        d=Deck(Store(this),lifecycleScope)
        setContent {
            MaterialTheme(colorScheme=darkColorScheme(primary=Amber,surface=DeckColor,background=Night,onSurface=Ink)) {
                Surface(color=Night,modifier=Modifier.fillMaxSize()) {
                    Box(Modifier.safeDrawingPadding()) { Workbench(d) }
                }
            }
        }
    }
    override fun onResume() { super.onResume(); d.s.connect() }
    override fun onDestroy() { d.close(); super.onDestroy() }
}

@Composable fun Label(value:String,size:Int=14,color:Color=Ink,mod:Modifier=Modifier,bold:Boolean=true,lines:Int=1) {
    Text(value,mod,color=color,fontFamily=inter,fontWeight=if(bold) FontWeight.Bold else FontWeight.Medium,
        fontSize=size.sp,maxLines=lines,overflow=TextOverflow.Ellipsis,lineHeight=(size+4).sp)
}
@Composable fun Key(icon:ImageVector,text:String,color:Color=Ink,box:Int=38,glyph:Int=24,action:()->Unit) {
    Box(Modifier.size(box.dp).clip(CircleShape).clickable(onClick=action),contentAlignment=Alignment.Center) {
        Icon(icon,text,Modifier.size(glyph.dp),tint=color)
    }
}
@Composable fun Stepper(value:String,mod:Modifier=Modifier,title:String="",tint:Color=Cyan,
                        size:Int=15,change:(Int)->Unit) {
    Column(mod.panel(color=if(title.isEmpty()) Well else DeckColor).padding(vertical=if(title.isEmpty()) 1.dp else 8.dp),
        horizontalAlignment=Alignment.CenterHorizontally) {
        if(title.isNotEmpty()) Label(title.uppercase(),11,Muted)
        Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
            Key(Icons.Rounded.Remove,"−",box=34,glyph=19){ change(-1) }
            Box(Modifier.weight(1f),contentAlignment=Alignment.Center) { Label(value,size,tint) }
            Key(Icons.Rounded.Add,"+",box=34,glyph=19){ change(1) }
        }
    }
}

@Composable fun Workbench(d:Deck) {
    val s=d.s
    val video=d.prepared?.video==true
    LaunchedEffect(s.pro) {
        if(!s.pro) { d.training=false; d.gains=listOf(0,0,0); d.tune() }
    }
    BackHandler(d.full){ d.full=false }
    if(d.full) {
        Box(Modifier.fillMaxSize(),contentAlignment=Alignment.Center) {
            StageView(d,Modifier.fillMaxSize())
            Box(Modifier.align(Alignment.TopCenter)) { Play(d) }
        }
    } else {
        Column {
            Row(Modifier.fillMaxWidth().padding(horizontal=8.dp,vertical=7.dp),verticalAlignment=Alignment.CenterVertically) {
                Key(Icons.Rounded.LibraryMusic,s.t("library")) { s.modal="library" }
                Column(Modifier.weight(1f).clickable { if(video) d.collapsed=!d.collapsed else s.modal="library" }) {
                    Label(d.song.title,18)
                    Label(s.t(if(video)"video" else "audio")+"  ·  "+s.t("local")+if(video) "  ⌄" else "",11,Muted)
                }
                Key(Icons.Rounded.IosShare,s.t("share")){ s.modal="share" }
                Key(Icons.Rounded.Settings,s.t("settings")){ s.modal="settings" }
                Icon(painterResource(R.drawable.crown),"Pro",Modifier.size(38.dp).clickable { s.modal="pro" }
                    .padding(7.dp),tint=Amber)
            }
            if(d.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
            Column(Modifier.verticalScroll(rememberScrollState())) {
                AnimatedVisibility(video && !d.collapsed) { StageView(d,Modifier.fillMaxWidth().aspectRatio(2.28f)) }
                Waveform(d)
                Column(Modifier.padding(horizontal=15.dp),verticalArrangement=Arrangement.spacedBy(13.dp)) {
                    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween,verticalAlignment=Alignment.CenterVertically) {
                        Box(Modifier.panel(d.loop)) {
                            Key(Icons.Rounded.Repeat,s.t("loop"),if(d.loop) Amber else Ink,42) {
                                d.loop=!d.loop; d.training=false; d.seek(d.position)
                            }
                        }
                        Key(Icons.Rounded.Replay5,"−5s",box=46,glyph=32){ d.seek(d.position-5) }
                        Play(d)
                        Key(Icons.Rounded.Forward5,"+5s",box=46,glyph=32){ d.seek(d.position+5) }
                        Key(Icons.Rounded.BookmarkBorder,s.t("save"),box=42,glyph=28){ s.modal="save" }
                    }
                    Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Stepper("${d.tempo}%",Modifier.weight(1f),s.t("tempo"),size=22) {
                            d.training=false; d.tempo=speed(d.tempo+it); d.tune()
                        }
                        Stepper("${d.st} st",Modifier.weight(1f),s.t("pitch"),size=21) {
                            d.st=(d.st+it).coerceIn(-12,12); d.tune()
                        }
                    }
                    Row(verticalAlignment=Alignment.CenterVertically) {
                        Label(s.t("saved"),18,mod=Modifier.weight(1f))
                        Label("＋ "+s.t("save"),14,Amber,Modifier.clickable { s.modal="save" }.padding(5.dp))
                    }
                    Row(Modifier.horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(7.dp)) {
                        d.marks.forEachIndexed { i,m ->
                            val active=d.region==Region(m.startSec,m.endSec)
                            Row(Modifier.panel(active),verticalAlignment=Alignment.CenterVertically) {
                                Label(if(d.song.demo && m.title in listOf("intro","riff","solo")) s.t(m.title) else m.title,
                                    13,if(active) Amber else Ink,Modifier.clickable { d.apply(m) }.padding(12.dp))
                                Key(Icons.Rounded.Close,s.t("delete"),Muted,30,15) {
                                    d.removed=i to m; d.write(d.marks.filterIndexed { j,_ -> i!=j })
                                }
                            }
                        }
                        if(d.marks.isEmpty()) Label("A  —  B",color=Muted)
                    }
                    d.removed?.let { (index,mark) ->
                        Label("↶  "+s.t("undo")+"  ·  "+mark.title,14,Amber,Modifier.clickable {
                            if(allowed(d.marks.size,s.pro)) {
                                d.write(d.marks.toMutableList().apply { add(min(index,size),mark) }); d.removed=null
                            } else s.modal="pro"
                        }.padding(8.dp))
                    }
                    Row(Modifier.fillMaxWidth().panel().clickable { d.gate { s.modal="trainer" } }.padding(12.dp),
                        verticalAlignment=Alignment.CenterVertically) {
                        Icon(Icons.Rounded.TrendingUp,null,tint=Cyan)
                        Column(Modifier.weight(1f).padding(horizontal=8.dp)) {
                            Label(s.t("trainer"))
                            Label(s.t("interval").replace("{s}",d.ramp.step.toString()).replace("{n}",d.ramp.every.toString()),12,Muted,lines=2)
                        }
                        Label("${if(d.training)d.tempo else d.ramp.start}% → ${d.ramp.target}%",14,Cyan)
                        Icon(Icons.Rounded.ChevronRight,null,tint=Muted)
                    }
                    if(d.training) LinearProgressIndicator(progress={ (d.tempo-d.ramp.start).toFloat()/max(1,d.ramp.target-d.ramp.start) },
                        modifier=Modifier.fillMaxWidth(),color=Cyan)
                    Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                        Stepper("5%",Modifier.weight(1f),s.t("tempo")) {
                            d.training=false; d.tempo=speed(d.tempo+it*5); d.tune()
                        }
                        Stepper("${d.cents} ¢",Modifier.weight(1f),s.t("fine")) {
                            d.cents=(d.cents+it).coerceIn(-50,50); d.tune()
                        }
                    }
                    Label(s.t("eq")+"   ›",16,Cyan,Modifier.fillMaxWidth().panel().clickable { d.gate { s.modal="eq" } }.padding(14.dp))
                    Spacer(Modifier.height(14.dp))
                }
            }
        }
    }
    Panels(d)
}

@Composable fun Play(d:Deck) {
    Box(Modifier.shadow(12.dp,CircleShape,spotColor=Green).background(
        Brush.verticalGradient(listOf(Color(0xff4ade80),Green)),CircleShape)) {
        Key(if(d.playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
            d.s.t(if(d.playing)"pause" else "play"),Night,62,37) { if(d.playing) d.pause() else d.play() }
    }
}

@Composable fun Waveform(d:Deck) {
    Column(Modifier.background(DeckColor).padding(vertical=11.dp)) {
        Row(Modifier.padding(horizontal=16.dp),verticalAlignment=Alignment.CenterVertically) {
            Label(stamp(d.position),15)
            Label(" / "+stamp(d.length),13,Muted,Modifier.weight(1f))
            Label("↻  %.1f s ".format(Locale.US,d.region.b-d.region.a)+d.s.t("loop"),14,Amber)
        }
        Box(Modifier.fillMaxWidth().height(119.dp).pointerInput(d.song) {
            awaitEachGesture {
                val down=awaitFirstDown()
                val w=size.width.toDouble()
                val x=down.position.x
                val left=abs(x-w*d.region.a/d.length)
                val right=abs(x-w*d.region.b/d.length)
                val handle=min(left,right)<21.dp.toPx()
                fun update(px:Float) {
                    val t=(px/w).coerceIn(0.0,1.0)*d.length
                    if(handle) d.trim(left<right,t) else d.seek(t)
                }
                val resume=d.playing
                if(resume) d.pause()
                update(x)
                drag(down.id) { it.consume(); update(it.position.x) }
                if(resume) d.play()
            }
        }) {
            Canvas(Modifier.fillMaxSize()) {
                val w=size.width
                val h=size.height
                val top=15.dp.toPx()
                val bottom=h-12.dp.toPx()
                val a=(d.region.a/d.length*w).toFloat()
                val b=(d.region.b/d.length*w).toFloat()
                val mid=(top+bottom)/2
                for(i in 0..50) {
                    val x=w*i/50
                    if(i%5==0) drawLine(Border,Offset(x,top),Offset(x,bottom),1.dp.toPx())
                    drawLine(Muted.copy(alpha=.55f),Offset(x,h),Offset(x,h-(if(i%5==0)7 else 3).dp.toPx()))
                }
                drawRect(Amber.copy(alpha=.09f),Offset(a,top),Size(b-a,bottom-top))
                d.prepared?.peaks?.forEachIndexed { i,v ->
                    val x=(i+.5f)*w/160
                    val amp=1.dp.toPx()+v*(bottom-top)*.43f
                    drawLine(if(x in a..b) Amber else Color(0xff716b88),Offset(x,mid-amp),Offset(x,mid+amp),w/235,StrokeCap.Round)
                }
                for(sw in listOf(6f,1.6f)) drawRect(if(sw>2) Amber.copy(alpha=.1f) else Amber,Offset(a,top),
                    Size(b-a,bottom-top),style=androidx.compose.ui.graphics.drawscope.Stroke(sw.dp.toPx()))
                val x=(w*d.position/d.length).toFloat()
                drawLine(Ink,Offset(x,top-6.dp.toPx()),Offset(x,bottom+3.dp.toPx()),2.dp.toPx())
                val head=Path().apply { moveTo(x-6.dp.toPx(),top-7.dp.toPx());lineTo(x+6.dp.toPx(),top-7.dp.toPx());lineTo(x,top+2.dp.toPx());close() }
                drawPath(head,Ink)
            }
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val width=maxWidth
                listOf(d.region.a,d.region.b).forEachIndexed { i,t ->
                    val x=width*(t/d.length).toFloat()-(if(i==0)20.dp else 0.dp)
                    Box(Modifier.offset(x.coerceIn(0.dp,width-22.dp),5.dp).size(22.dp).background(Amber,RoundedCornerShape(5.dp)),contentAlignment=Alignment.Center) {
                        Label(if(i==0)"A" else "B",14,Night)
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal=11.dp),horizontalArrangement=Arrangement.SpaceBetween) {
            for(i in 0..4) Label(stamp(d.length*i/4).dropLast(2),11,Muted)
        }
        Row(Modifier.padding(start=14.dp,end=14.dp,top=7.dp),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            Stepper("A  "+stamp(d.region.a),Modifier.weight(1f),tint=Amber,size=13){ d.trim(true,d.region.a+it*0.1) }
            Stepper("B  "+stamp(d.region.b),Modifier.weight(1f),tint=Amber,size=13){ d.trim(false,d.region.b+it*0.1) }
        }
    }
}

@Composable fun StageView(d:Deck,mod:Modifier) {
    Box(mod.background(Color.Black).clipToBounds().pointerInput(Unit) {
        detectTransformGestures { _,_,zoom,_ -> d.stage=d.stage.scaled(d.stage.zoom*zoom) }
    },contentAlignment=Alignment.Center) {
        AndroidView(modifier=Modifier.aspectRatio(d.engine.aspect).graphicsLayer {
            scaleX=d.stage.scaleX; scaleY=d.stage.zoom
        },factory={ context ->
            TextureView(context).apply {
                surfaceTextureListener=object:TextureView.SurfaceTextureListener {
                    private var output:VideoSurface?=null
                    override fun onSurfaceTextureAvailable(texture:SurfaceTexture,w:Int,h:Int) {
                        output=VideoSurface(texture); d.engine.attach(output)
                    }
                    override fun onSurfaceTextureDestroyed(texture:SurfaceTexture):Boolean {
                        d.engine.detach(output); output?.release(); return true
                    }
                    override fun onSurfaceTextureSizeChanged(t:SurfaceTexture,w:Int,h:Int) {}
                    override fun onSurfaceTextureUpdated(t:SurfaceTexture) {}
                }
            }
        })
        Row(Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(12.dp),
            horizontalArrangement=Arrangement.SpaceBetween,verticalAlignment=Alignment.CenterVertically) {
            Label("◭  "+d.s.t("mirror"),13,if(d.stage.mirror) Amber else Ink,
                Modifier.clip(CircleShape).background(Night.copy(alpha=.8f)).clickable {
                    d.stage=d.stage.copy(mirror=!d.stage.mirror)
                }.padding(10.dp))
            Stepper("%.1f×".format(Locale.US,d.stage.zoom),Modifier.width(115.dp),tint=Ink,size=13) {
                d.stage=d.stage.scaled(d.stage.zoom+it*.1f)
            }
            Box(Modifier.background(Night.copy(alpha=.8f),CircleShape)) {
                Key(if(d.full) Icons.Rounded.FullscreenExit else Icons.Rounded.Fullscreen,d.s.t("expand")){ d.full=!d.full }
            }
        }
    }
}
