package com.lauraco.rigvolt

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*
import android.graphics.Canvas as NativeCanvas
import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas

@Composable fun Diagram(s: Store,selected: Int,choose: (Int)->Unit,zoom: ()->Unit, modifier:Modifier=Modifier) {
    val shape=RoundedCornerShape(18.dp)
    val rig=s.rig
    key(s.lang) {
        BoxWithConstraints(modifier.fillMaxWidth().aspectRatio(496f/460).clip(shape)
            .background(androidx.compose.ui.graphics.Brush.linearGradient(listOf(Color(0xFF152A1E),Color(0xFF102017))))
            .border(1.dp,rule,shape)) {
            Canvas(Modifier.fillMaxSize()) {
                drawIntoCanvas {
                    val cg=it.nativeCanvas
                    cg.save()
                    cg.scale(size.width/496,size.height/460)
                    drawFlow(cg,s,rig,selected)
                    cg.restore()
                }
            }
            val xs=listOf(168,187,352,144,352)
            val ys=listOf(58,192,192,267,267)
            for(i in xs.indices) {
                Box(Modifier.offset(maxWidth*(xs[i]-52)/496,maxHeight*(ys[i]-34)/460)
                    .size(maxWidth*.21f,maxHeight*.15f).clickable(onClickLabel=s.t(branches[i])) { choose(i) })
            }
            IconButton(onClick=zoom,modifier=Modifier.align(Alignment.TopEnd)) {
                Icon(Icons.Default.Fullscreen,s.t("expand"),tint=dim)
            }
        }
    }
}
fun drawFlow(cg:NativeCanvas,s:Store,r:Rig,selected:Int) {
    val p=Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface=Typeface.DEFAULT_BOLD
        textAlign=Paint.Align.CENTER
    }
    fun rect(x:Int,y:Int,w:Int,h:Int,radius:Int,c:Int) {
        p.color=c
        cg.drawRoundRect(x.toFloat(),y.toFloat(),(x+w).toFloat(),(y+h).toFloat(),radius.toFloat(),radius.toFloat(),p)
    }
    fun dot(x:Int,y:Int,radius:Int,c:Int) {
        p.color=c
        cg.drawCircle(x.toFloat(),y.toFloat(),radius.toFloat(),p)
    }
    fun line(x:Int,y:Int,a:Int,b:Int,c:Int,w:Int) {
        p.color=c
        p.strokeWidth=w.toFloat()
        cg.drawLine(x.toFloat(),y.toFloat(),a.toFloat(),b.toFloat(),p)
    }
    fun label(text:String,x:Int,y:Int,size:Int,c:Int,width:Int) {
        p.color=c
        p.textSize=size.toFloat()
        p.textScaleX=1f
        p.textScaleX=minOf(1f,width/p.measureText(text).coerceAtLeast(1f))
        cg.drawText(text,x.toFloat(),y-(p.ascent()+p.descent())/2,p)
    }
    val solarInk = 0xffEAB308.toInt()
    val safe = 0xff22C55E.toInt()
    val sun = 0xffFFCF48.toInt()
    val metal = 0xff52685C.toInt()
    val ink = 0xff09160F.toInt()
    val light = 0xffBCD2C7.toInt()
    val blue = 0xff254767.toInt()
    val red = 0xffFF7359.toInt()
    val white = 0xffF3FBF5.toInt()
    val muted = 0xff86E9A8.toInt()
    val faint = 0xff1C3628.toInt()
    val active = 0xff284E38.toInt()
    // Set B geometry in a common 496 × 460 coordinate space.
    for (i in 0..31) for (j in 0..29) dot(i*16,j*16,1,faint)
    line(120,84,215,84,solarInk,4)
    line(248,170,248,230,solarInk,4)
    line(414,170,414,230,safe,4)
    line(82,230,414,230,safe,4)
    line(82,230,82,305,safe,4)
    line(414,230,414,305,safe,4)
    dot(414,230,6,safe)
    line(161,78,168,84,sun,3)
    line(161,90,168,84,sun,3)
    for (x in listOf(82,414)) {
        line(x-6,288,x,295,muted,3)
        line(x+6,288,x,295,muted,3)
    }
    for (x in listOf(248,414)) {
        line(x-6,193,x,200,white,3)
        line(x+6,193,x,200,white,3)
    }
    // PV module and frame
    dot(100,64,15,sun)
    line(100,39,100,44,sun,3)
    line(122,44,117,49,sun,3)
    line(125,63,131,63,sun,3)
    rect(76,103,12,13,2,metal)
    rect(61,114,42,4,1,metal)
    rect(41,64,82,44,4,light)
    rect(44,67,76,38,2,blue)
    for (x in listOf(63,82,101)) {
        line(x,67,x,105,light,1)
    }
    line(44,80,120,80,light,1)
    line(44,93,120,93,light,1)
    // Charge controller
    rect(212,52,72,65,7,metal)
    rect(215,54,66,61,6,ink)
    rect(222,49,52,64,5,sun)
    rect(226,57,44,23,4,ink)
    label(num(r.voltage*1.2),248,68,14,muted,42)
    for (x in listOf(238,248,258)) {
        dot(x,89,3,ink)
    }
    rect(227,100,42,14,2,ink)
    for (x in listOf(234,243,252,261)) {
        line(x,104,x,111,light,4)
    }
    // Battery
    rect(382,48,14,12,2,red)
    rect(432,48,14,12,2,metal)
    rect(374,58,80,55,5,metal)
    rect(372,57,84,12,3,light)
    rect(379,73,70,35,3,ink)
    rect(384,78,60,25,1,safe)
    line(397,78,397,103,ink,2)
    line(431,78,431,103,ink,2)
    line(417,82,409,91,white,3)
    line(409,91,418,91,white,3)
    line(418,91,411,100,white,3)
    line(385,63,393,63,ink,2)
    line(389,59,389,67,ink,2)
    line(435,63,443,63,ink,2)
    // Busbar
    rect(172,216,152,28,6,ink)
    rect(178,220,140,20,4,sun)
    for (x in listOf(194,221,248,275,302)) {
        dot(x,230,7,metal)
        dot(x,230,5,light)
        line(x-2,232,x+2,228,metal,2)
    }
    // Inverter
    rect(36,305,92,60,6,metal)
    for (x in listOf(311,317,353,359)) {
        line(42,x,122,x,ink,3)
    }
    rect(42,323,80,24,3,ink)
    line(58,335,66,328,safe,3)
    line(66,328,80,342,safe,3)
    line(80,342,89,335,safe,3)
    dot(110,335,3,safe)
    // Blade fuse block
    rect(374,305,80,60,6,metal)
    rect(380,310,68,50,3,ink)
    for (x in listOf(387,403,419,435)) {
        rect(x,315,11,17,2,when(x) { 387->red; 403->blue; 419->sun; else->safe })
        rect(x,338,11,17,2,when(x) { 435->red; 419->blue; 403->sun; else->safe })
        line(x+5,319,x+5,328,white,2)
        line(x+5,342,x+5,351,white,2)
    }
    dot(21,23,5,safe)
    label(s.t("live"),103,23,13,muted,140)
    label(s.t("solar"),82,139,17,white,150)
    label("MPPT",248,139,17,white,140)
    label(s.t("bank"),414,139,17,white,150)
    label(num(r.solar)+" W",82,160,16,sun,145)
    label(num(r.mppt)+" A",248,160,16,sun,145)
    label(num(r.bank)+" Ah · "+(if(r.lithium) "LiFePO₄" else "AGM"),414,160,15,muted,151)
    label(s.t("bus"),248,265,13,light,122)
    label(s.t("inverter"),82,392,17,white,151)
    label(s.t("block"),414,392,17,white,151)
    label(num(r.inverter)+" W",82,416,16,muted,150)
    label(r.loads.count { !it.ac }.toString()+" "+s.t("circuits"),414,416,16,muted,150)
    val runs = r.runs
    fun tag(i:Int,x:Int,y:Int,w:Int) {
        val run = runs[i]
        val result = run.solution
        val gauge = result?.let { it.cable.awg+" AWG" } ?: if(run.amps==0.0) "—" else "⚠"
        val info = result?.let { it.fuse.toString()+" A · "+num(it.percent,1)+"%" } ?: "—"
        if (selected == i) {
            rect(x-w/2,y-20,w,40,8,active)
        }
        label(gauge,x,y-8,15,white,w-6)
        label(info,x,y+9,14,light,w-6)
    }
    tag(0,168,58,86)
    tag(1,187,192,110)
    tag(2,352,192,110)
    tag(3,144,267,110)
    tag(4,352,267,110)
}
