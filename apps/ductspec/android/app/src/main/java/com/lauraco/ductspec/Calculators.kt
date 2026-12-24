package com.lauraco.ductspec

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import kotlin.math.*

@Composable private fun ChargeDial(deviation:Double?) {
    Canvas(Modifier.fillMaxWidth().aspectRatio(1.54f)) {
        val r = min(size.width/2.38f,size.height/1.55f)
        val center = Offset(size.width/2,r*1.22f)
        fun point(degrees:Float,radius:Float):Offset {
            val a = degrees*PI/180
            return center + Offset(cos(a).toFloat(),sin(a).toFloat())*(r*radius)
        }
        for(i in 0..60) {
            val a = 168+3.4f*i
            drawLine(if(i%5==0) soft else soft.copy(alpha=0.42f),point(a,1.16f),
                point(a,if(i%5==0) 1.07f else 1.12f),1.5.dp.toPx())
        }
        fun segment(start:Float,sweep:Float,color:Color) {
            drawArc(color,start,sweep,false,center-Offset(r,r),Size(2*r,2*r),
                style=Stroke(r*0.085f,cap=StrokeCap.Round))
        }
        segment(168f,77f,ice)
        segment(252f,36f,mint)
        segment(295f,77f,copper)
        if(deviation!=null) {
            val a = 270f+(deviation*6).toFloat().coerceIn(-102f,102f)
            drawCircle(Color.White,8.dp.toPx(),point(a,1f))
            drawCircle(if(abs(deviation)<=3) mint else if(deviation<0) ice else copper,5.dp.toPx(),point(a,1f))
            val left=point(a-3,1.17f)
            val right=point(a+3,1.17f)
            val tip=point(a,1.06f)
            drawPath(Path().apply { moveTo(left.x,left.y); lineTo(right.x,right.y); lineTo(tip.x,tip.y); close() },Color.White)
        }
    }
}

@Composable private fun Store.Gauge(c:Charge?) {
    val u=scale("pressure",system)
    val p=v.getValue("pressure")
    fun step(sign:Int) {
        set("pressure",(if(p.isFinite()) p else 118.0)+sign*listOf(1.0,5.0,0.1)[system]/u.factor)
    }
    Box(Modifier.fillMaxWidth(),contentAlignment=Alignment.BottomCenter) {
        BoxWithConstraints(Modifier.fillMaxWidth().aspectRatio(1.54f)) {
            ChargeDial(c?.deviation)
            for(left in listOf(true,false)) {
                val caption=t(if(left) "under" else "over").uppercase()
                Text(caption,Modifier.offset(x=maxWidth*(if(left) 0.135f else 0.665f),y=maxHeight*0.45f-6.dp)
                    .width(maxWidth*0.2f).rotate(if(left) -48f else 48f),textAlign=TextAlign.Center,
                    color=if(left) light else copper,fontSize=if(caption.length>11) 7.sp else 9.sp,
                    lineHeight=12.sp,fontWeight=FontWeight.Bold,maxLines=1)
            }
        }
        Column(Modifier.clickable { modal="edit" }.padding(bottom=5.dp).padding(horizontal=42.dp),
            horizontalAlignment=Alignment.CenterHorizontally) {
            Text(t("pressure").uppercase()+" · "+u.unit,fontSize=10.sp,color=soft,letterSpacing=1.sp,maxLines=1)
            val value=u.display(p).substringBefore(" ")
            Digits(value,if(value.length<6) 46 else 34)
            Pill(t(c?.zone ?: "check"),c?.zone=="optimal")
        }
        Row(Modifier.fillMaxWidth().padding(bottom=6.dp),horizontalArrangement=Arrangement.SpaceBetween) {
            Chip(" − ") { step(-1) }
            Chip(" + ") { step(1) }
        }
    }
}

@Composable private fun Store.Point(key:String,x:Double?,liquid:Boolean,select:()->Unit) {
    Column(Modifier.fillMaxWidth().clickable(onClick=select),horizontalAlignment=Alignment.CenterHorizontally,
        verticalArrangement=Arrangement.spacedBy(4.dp)) {
        Text((if(liquid) "◉ " else "≋ ")+t(key),color=if(liquid) light else copper,fontSize=14.sp)
        Digits(x?.let { show(key,it) } ?: "—",25)
        Text(t(if(liquid) "fluid" else "vapor")+" · "+t(if(liquid) "sc" else "sh"),
            color=soft,fontSize=11.sp,textAlign=TextAlign.Center)
    }
}

@Composable private fun Store.Diagnostic(key:String,x:Double?,target:Double?) {
    val good = x!=null && target!=null && abs(x-target)<=3
    Column(Modifier.clickable { modal="edit" },verticalArrangement=Arrangement.spacedBy(4.dp)) {
        Text(t(key),fontSize=14.sp,fontWeight=FontWeight.Bold)
        Digits(x?.let { show(key,it) } ?: "—",26,if(key=="sh") copper else light)
        Text(t("target")+" "+(target?.let { show(key,it) } ?: "—")+"  ›",color=soft,fontSize=12.sp)
        Pill(t(if(good) "good" else "check"),good)
    }
}

@Composable fun Store.ChargeScreen() {
    val c = charge
    val a = air
    val pair = sat
    var reverse by remember { mutableStateOf("") }
    var temp by remember { mutableStateOf("") }
    Panel {
        Line { Text(t("charge"),Modifier.weight(1f),fontWeight=FontWeight.Bold,fontSize=18.sp); Units() }
        Gauge(c)
        Box(Modifier.fillMaxWidth(),contentAlignment=Alignment.Center) {
            HorizontalDivider(color=rule)
            Text("ΔT   "+t("glide")+"   "+(pair?.let { show("glide",it.glide) } ?: "—"),
                Modifier.background(rule,RoundedCornerShape(20.dp)).padding(horizontal=12.dp,vertical=5.dp),fontSize=12.sp)
        }
        Line {
            Box(Modifier.weight(1f)) { Point("bubble",pair?.bubble,true) { reverse="bubble"; temp="" } }
            VerticalDivider(Modifier.height(73.dp),color=rule)
            Box(Modifier.weight(1f)) { Point("dew",pair?.dew,false) { reverse="dew"; temp="" } }
        }
        if(pair==null) Text(t("invalid"),color=copper)
    }
    if(reverse.isNotEmpty()) {
        val u=scale("bubble",system)
        AlertDialog(onDismissRequest={ reverse="" },title={ Text(t(reverse)+" · "+u.unit) },text={
            OutlinedTextField(temp,{ temp=it.take(14) },singleLine=true)
        },confirmButton={
            TextButton({
                val f=u.base(temp.replace(',','.').toDoubleOrNull() ?: Double.NaN)
                val p=pt.pressure(fluid,f,reverse=="dew",ft)
                if(p!=null) { set("pressure",p); reverse="" } else notifyUser("invalid")
            }) { Text(t("done")) }
        },dismissButton={ TextButton({ reverse="" }) { Text(t("cancel")) } })
    }
    Line {
        Text(t("diagnosis"),Modifier.weight(1f),fontWeight=FontWeight.Bold,fontSize=17.sp)
        Chip(t(if(fixed) "fixed" else "txv")+" ﹀") { fixed=!fixed }
    }
    Panel {
        Line {
            Box(Modifier.weight(1f)) { Diagnostic("sh",c?.sh,c?.shTarget) }
            VerticalDivider(Modifier.height(94.dp),color=rule)
            Box(Modifier.weight(1f)) { Diagnostic("sc",c?.sc,c?.scTarget) }
        }
    }
    Box(Modifier.clickable { modal="air" }) {
        Panel {
            Line {
                Icon(Icons.Outlined.Air,null,tint=light)
                Text(t("air"),Modifier.weight(1f))
                Digits(a?.let { show("air",it.delta) } ?: "—",17)
                Pill(t(if(a?.passes==true) "good" else "check"),a?.passes==true)
                Text("›")
            }
        }
    }
    TextButton({ modal="edit" }) { Text(t("edit")) }
    Text(t("guide"),fontSize=12.sp,color=soft)
}

@Composable fun Store.ChargeFields() {
    Panel {
        Field("pressure")
        Field("suction")
        Field("liquidp")
        Field("liquid")
        if(fixed) { Field("outdoor"); Field("wet") } else Field("sht")
        Field("sct")
        val c=charge
        if(c==null) Text(t("invalid"),color=copper) else {
            Digits("SH "+show("sh",c.sh)+" · SC "+show("sc",c.sc),18)
            Text(t("sht")+" "+show("sh",c.shTarget))
        }
    }
}
@Composable fun Store.AirFields() {
    Panel {
        Field("returnair")
        Field("supply")
        Field("tons")
        Field("flow")
        val a=air
        if(a==null) Text(t("invalid"),color=copper) else {
            Text("ΔT "+show("air",a.delta)+" · "+t("target")+" "+show("flow",a.expected))
            Pill(t(if(a.passes) "good" else "check"),a.passes)
        }
    }
}

@Composable private fun Blueprint(d:Duct) {
    Canvas(Modifier.fillMaxWidth().height(150.dp).background(slate)) {
        var i=0f
        while(i<max(size.width,size.height)) {
            drawLine(rule,Offset(i,0f),Offset(i,size.height))
            drawLine(rule,Offset(0f,i),Offset(size.width,i))
            i+=16.dp.toPx()
        }
        val scale=min(size.width*0.84/(d.diameter+d.width),size.height*0.84/max(d.height,d.diameter))
        val dia=(d.diameter*scale).toFloat()
        val w=(d.width*scale).toFloat()
        val h=(d.height*scale).toFloat()
        val center=Offset(size.width*0.04f+dia/2,size.height/2)
        val origin=Offset(size.width*0.96f-w,(size.height-h)/2)
        val stroke=Stroke(2.dp.toPx())
        drawCircle(ice.copy(alpha=0.14f),dia/2,center)
        drawCircle(ice,dia/2,center,style=stroke)
        drawRect(copper.copy(alpha=0.12f),origin,Size(w,h))
        drawRect(copper,origin,Size(w,h),style=stroke)
    }
}

@Composable fun Store.DuctScreen() {
    Line { Text(t("duct"),Modifier.weight(1f),fontSize=21.sp,fontWeight=FontWeight.Bold); Units() }
    Panel {
        val modes=listOf("size","round","rect")
        Line {
            Options(t(mode),modes.map { t(it) }) { mode=modes[it] }
            Chip(t(if(branch) "branch" else "trunk")+" ﹀") { branch=!branch }
        }
        Chip(t(if(flex) "flex" else "metal")+" ﹀",true) { flex=!flex }
        Field("flow")
        if(mode=="size") Field("friction")
        if(mode=="round") Field("diameter")
        if(mode=="rect") { Field("width"); Field("height") } else Field("ratio")
    }
    val d=duct
    if(d==null) Text(t("invalid"),color=copper) else Panel {
        Blueprint(d)
        Digits("Ø "+show("diameter",d.diameter),21,light)
        Digits(show("width",d.width)+" × "+show("height",d.height),20,copper)
        HorizontalDivider(color=rule)
        for((k,x) in listOf("speed" to d.speed,"friction" to d.friction,"vp" to d.vp)) {
            Line { Text(t(k),Modifier.weight(1f)); Digits(show(k,x),17) }
        }
        Pill(t(if(d.noisy) "noise" else "good")+" · "+show("speed",if(branch) 600.0 else 900.0),!d.noisy)
    }
}
