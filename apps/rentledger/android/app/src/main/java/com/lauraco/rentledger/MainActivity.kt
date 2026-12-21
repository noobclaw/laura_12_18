package com.lauraco.rentledger

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.semantics.clearAndSetSemantics
import android.view.WindowManager
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.*

val forest=Color(0xFF0D1512)
val surface=Color(0xFF14211C)
val raised=Color(0xFF1B2D26)
val border=Color(0xFF273E35)
val ink=Color(0xFFF0F6F3)
val muted=Color(0xFF8EA89E)
val mint=Color(0xFF10B981)
val gold=Color(0xFFD9A441)
val red=Color(0xFFEF4444)
val bright=Color(0xFF30DAA5)
fun tone(key:String)=when(key) {
    "prepaid"->Color(0xFF71C7E8)
    "partial","due"->Color(0xFFF7C45D)
    "overdue"->red
    else->bright
}
val tabs=listOf("roll","expenses","properties","tax")
val icons=listOf(Icons.Outlined.MenuBook,Icons.Outlined.ReceiptLong,Icons.Outlined.Business,Icons.Outlined.Description)
val inter=FontFamily(Font(R.font.inter500,FontWeight.Medium),Font(R.font.inter700,FontWeight.Bold))
fun Store.monthName(d:String=month,pattern:String="MMMM yyyy"):String =
    LocalDate.parse(d).format(DateTimeFormatter.ofPattern(pattern,Locale.forLanguageTag(lang)))
fun Modifier.panel()=clip(RoundedCornerShape(17.dp)).background(surface)
    .border(1.dp,border,RoundedCornerShape(17.dp)).padding(14.dp)

class MainActivity:ComponentActivity() {
    private lateinit var s:Store
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        s=Store(this)
        setContent {
            MaterialTheme(colorScheme=darkColorScheme(primary=mint,background=forest,surface=surface,onSurface=ink)) {
                Box(Modifier.fillMaxSize().background(forest).safeDrawingPadding().imePadding()) {
                    SideEffect {
                        val flag=WindowManager.LayoutParams.FLAG_SECURE
                        if(s.enabled) window.addFlags(flag) else window.clearFlags(flag)
                    }
                    Box(if(s.locked) Modifier.clearAndSetSemantics {} else Modifier) { Main(s) }
                    if(s.locked) {
                        BackHandler { finish() }
                        Box(Modifier.fillMaxSize().background(forest).clickable {}) { Pin(s) }
                    }
                }
            }
        }
    }
    override fun onResume() { super.onResume(); s.connect() }
    override fun onStop() {
        if(s.enabled) s.locked=true
        super.onStop()
    }
    override fun onDestroy() { s.close(); super.onDestroy() }
}
@Composable fun Label(value:String,size:Int=14,color:Color=ink,bold:Boolean=false,mod:Modifier=Modifier,lines:Int=1,align:TextAlign=TextAlign.Start) {
    Text(value,mod,color,fontSize=size.sp,fontFamily=inter,fontWeight=if(bold) FontWeight.Bold else FontWeight.Medium,
        lineHeight=(size+4).sp,textAlign=align,maxLines=lines,overflow=TextOverflow.Ellipsis)
}
@Composable fun Pill(value:String,color:Color) {
    Label(value,11,color,true,Modifier.clip(RoundedCornerShape(8.dp)).background(color.copy(alpha=.15f)).padding(horizontal=8.dp,vertical=6.dp))
}
@Composable fun Action(value:String,primary:Boolean=false,click:()->Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(13.dp)).background(if(primary) mint else surface)
        .clickable(onClick=click).padding(14.dp),verticalAlignment=Alignment.CenterVertically) {
        Label(value,15,if(primary) forest else ink,true,Modifier.weight(1f),4)
        Icon(Icons.Outlined.ChevronRight,null,tint=if(primary) forest else muted)
    }
}
@Composable fun Main(s:Store) {
    BackHandler(s.page!=s.tab) { s.page=s.tab }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(start=18.dp,end=8.dp,top=6.dp,bottom=6.dp),verticalAlignment=Alignment.CenterVertically) {
            if(s.page !in tabs) IconButton({ s.page=s.tab },Modifier.size(32.dp)) { Icon(Icons.Outlined.ChevronLeft,null,tint=ink) }
            Label(if(s.page in tabs) "RentLedger" else s.t(s.page),if(s.page in tabs) 26 else 19,ink,true,Modifier.weight(1f))
            IconButton({s.page="share"},Modifier.size(40.dp)) { Icon(Icons.Outlined.IosShare,s.t("share"),tint=ink) }
            IconButton({s.page="settings"},Modifier.size(40.dp)) { Icon(Icons.Outlined.Settings,s.t("settings"),tint=ink) }
            IconButton({s.page="pro"},Modifier.size(40.dp)) { Label("♕",27,gold,true) }
        }
        key(s.page) {
            Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal=17.dp),
                verticalArrangement=Arrangement.spacedBy(13.dp)) {
                if(s.page in tabs) MonthRow(s)
                if(s.page=="roll") Dashboard(s) else Pages(s)
                Spacer(Modifier.height(12.dp))
            }
        }
        HorizontalDivider(color=border)
        Row(Modifier.fillMaxWidth().background(surface)) {
            tabs.forEachIndexed { i,tab ->
                val tint=if(tab==s.tab) bright else muted
                Column(Modifier.weight(1f).clickable {s.tab=tab;s.page=tab}.padding(vertical=10.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                    Icon(icons[i],null,tint=tint)
                    Label(s.t(tab),11,tint,true,Modifier.padding(top=4.dp))
                }
            }
        }
    }
}
@Composable fun MonthRow(s:Store) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(vertical=5.dp),verticalAlignment=Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            Row(Modifier.clickable { open=true },verticalAlignment=Alignment.CenterVertically) {
                Label(s.monthName(),17,ink,true,Modifier.weight(1f,fill=false))
                Icon(Icons.Outlined.KeyboardArrowDown,null,tint=muted)
            }
            DropdownMenu(expanded=open,onDismissRequest={open=false}) {
                DropdownMenuItem(text={Text(s.t("today"))},onClick={s.month=first(today); open=false})
                (-6..6).forEach { i ->
                    val d=shift(s.month,months=i)
                    DropdownMenuItem(text={Text(s.monthName(d))},onClick={s.month=d;open=false})
                }
            }
        }
        Row(Modifier.clip(RoundedCornerShape(22.dp)).background(mint.copy(alpha=.12f))
            .border(1.dp,mint.copy(alpha=.32f),RoundedCornerShape(22.dp)).clickable {s.page="about"}
            .padding(horizontal=9.dp,vertical=6.dp),verticalAlignment=Alignment.CenterVertically) {
            Icon(Icons.Outlined.VerifiedUser,null,Modifier.size(15.dp),tint=bright)
            Label(" "+s.t("offline"),11,bright,true)
        }
    }
}
@Composable fun RowScope.Kpi(s:Store,key:String,n:Long,color:Color) {
    Column(Modifier.weight(1f)) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Box(Modifier.size(9.dp).background(color,RoundedCornerShape(2.dp)))
            Label("  "+s.t(key),12,muted,true)
        }
        val text=s.book.money(n,true)
        Label(text,if(text.length>9) 18 else 27,if(color==mint) ink else gold,true,Modifier.padding(top=6.dp))
    }
}
@Composable fun Graph(s:Store) {
    val dates=(-5..0).map { shift(s.month,months=it) }
    val labels=dates.map { s.monthName(it,"MMM") }
    val values=dates.map { s.book.totals(it.take(7)) }
    val all=values.flatMap { listOf(it.noi,it.flow) }
    val peak=max(100L,all.maxOf { abs(it) })
    val step=10.0.pow(floor(log10(peak/3.0))).toLong()
    val top=max(step,((max(0L,all.max())+3*step-1)/(3*step))*3*step)
    val bottom=min(0L,all.min())
    val prev=values[4].noi
    val diff=values[5].noi-prev
    val delta=if(prev==0L) "—" else "%.1f%%".format(Locale.US,100.0*diff/abs(prev))
    Column(Modifier.fillMaxWidth().panel(),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Kpi(s,"flow",values[5].flow,mint)
            Box(Modifier.width(1.dp).height(55.dp).background(border))
            Kpi(s,"noi",values[5].noi,gold)
        }
        Canvas(Modifier.fillMaxWidth().height(145.dp)) {
            val pad=35.dp.toPx()
            val h=size.height-27.dp.toPx()
            val w=(size.width-pad)/6
            fun y(n:Long)=h*(top-n)/(top-bottom)+5.dp.toPx()
            val paint=android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                color=muted.toArgb(); textSize=10.dp.toPx(); textAlign=android.graphics.Paint.Align.RIGHT
            }
            for(j in 0..3) {
                val n=top*j/3
                val label=if(n>=100000 && n%100000==0L) s.book.money(n/1000,true)+"k" else s.book.money(n,true)
                drawContext.canvas.nativeCanvas.drawText(label,pad-6.dp.toPx(),y(n)+3.dp.toPx(),paint)
                drawLine(border,Offset(pad,y(n)),Offset(size.width,y(n)),1.dp.toPx(),pathEffect=PathEffect.dashPathEffect(floatArrayOf(8f,7f)))
            }
            paint.textAlign=android.graphics.Paint.Align.CENTER
            paint.textSize=11.dp.toPx()
            values.forEachIndexed { i,t ->
                val x=pad+w*(i+.5f)
                if(i==5) drawRoundRect(ink.copy(alpha=.045f),Offset(x-w*.46f,0f),Size(w*.92f,size.height),CornerRadius(9.dp.toPx()))
                listOf(t.flow,t.noi).forEachIndexed { j,n ->
                    val c=if(j==0) mint else gold
                    val start=min(y(0),y(n))
                    val end=max(y(0),y(n))
                    if(end>start) drawRoundRect(Brush.verticalGradient(listOf(c.copy(alpha=if(i==5) 1f else .85f),c.copy(alpha=.62f)),start,end),
                        Offset(x+w*(if(j==0) -.28f else .03f),start),Size(w*.25f,end-start),CornerRadius(3.dp.toPx()))
                }
                paint.color=(if(i==5) ink else muted).toArgb()
                paint.isFakeBoldText=i==5
                drawContext.canvas.nativeCanvas.drawText(labels[i],x,h+21.dp.toPx(),paint)
            }
        }
        HorizontalDivider(color=border)
        Row(verticalAlignment=Alignment.CenterVertically) {
            Label(s.t("noi")+" (NOI)",12,muted,true,Modifier.weight(1f))
            Label((if(diff<0) "↘ " else "↗ ")+delta+" "+s.t("vs")+" "+labels[4],12,if(diff<0) red else bright,true)
        }
    }
}
@Composable fun Dashboard(s:Store) {
    val b=s.book
    Graph(s)
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
        Label(s.t("roll"),21,ink,true,Modifier.weight(1f,fill=false))
        Spacer(Modifier.width(9.dp))
        Pill(b.units.size.toString(),muted)
        Spacer(Modifier.weight(.15f))
        Label("＋  "+s.t("payment"),14,forest,true,Modifier.clip(RoundedCornerShape(24.dp)).background(mint)
            .clickable { s.page=if(s.current==null) "add" else "payment" }.padding(horizontal=14.dp,vertical=10.dp))
    }
    Column {
        Row(Modifier.padding(bottom=8.dp)) {
            Label((s.t("property")+" / "+s.t("unit")).uppercase(),10,muted,true,Modifier.weight(1f))
            Label(s.t("status").uppercase(),10,muted,true,Modifier.width(76.dp),align=TextAlign.Center)
            Label(s.t("balance").uppercase(),10,muted,true,Modifier.width(88.dp),align=TextAlign.End)
        }
        b.units.forEach { item ->
            HorizontalDivider(color=border)
            val end=shift(s.month,months=1)
            val r=item.through(end)
            val status=r.status(minOf(today,shift(end,-1)))
            Row(Modifier.fillMaxWidth().clickable {s.selected=r.id;s.page="ledger"}.padding(vertical=11.dp),verticalAlignment=Alignment.CenterVertically) {
                Icon(if(r.unit.startsWith("#")) Icons.Outlined.Apartment else Icons.Outlined.House,null,
                    Modifier.size(39.dp).background(raised,RoundedCornerShape(10.dp)).padding(5.dp),tint=muted)
                Column(Modifier.weight(1f).padding(start=8.dp)) {
                    Label(r.property,15,ink,true)
                    Label(r.unit+" · "+r.tenant,12,muted)
                }
                Box(Modifier.width(76.dp),contentAlignment=Alignment.Center) { Pill(s.t(status),tone(status)) }
                Column(Modifier.width(88.dp),horizontalAlignment=Alignment.End) {
                    val amount=b.money(abs(r.balance))
                    Label(amount,if(amount.length>9) 11 else 15,if(status=="overdue") red else ink,true)
                    Label(s.t(if(r.balance<0) "credit" else if(r.balance==0L) "settled" else "due"),12,if(r.balance<0) tone(status) else muted)
                }
            }
        }
    }
    if(b.units.isEmpty()) Action(s.t("add"),true) {s.page="add"}
    if(b.units.any {it.demo}) Action(s.t("clear")) { s.attempt { s.write(b.clearDemo()) } }
    Label(s.t("pitch"),12,muted,lines=8)
}
