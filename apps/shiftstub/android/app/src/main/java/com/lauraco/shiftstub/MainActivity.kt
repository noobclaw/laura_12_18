package com.lauraco.shiftstub

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import kotlinx.coroutines.delay
import java.time.LocalDate

class MainActivity:ComponentActivity() {
    private lateinit var store:Store
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        store=Store(this)
        setContent {
            MaterialTheme(colorScheme=lightColorScheme(primary=blue,background=paper,surface=Color.White)) {
                Console(store)
            }
        }
    }
    override fun onResume() { super.onResume(); store.connect() }
    override fun onDestroy() { store.close(); super.onDestroy() }
}
val blue=Color(0xFF1D4ED8)
val ink=Color(0xFF0F172A)
val muted=Color(0xFF566780)
val paper=Color(0xFFF6F8FC)
val rule=Color(0xFFDCE3EF)
val pale=Color(0xFFEBF1FF)
val orange=Color(0xFFEA580C)
val teal=Color(0xFF089BB3)
val green=Color(0xFF059669)
val face=FontFamily(Font(R.font.inter500,FontWeight.Medium),Font(R.font.inter700,FontWeight.Bold))
@Composable fun Txt(v:String,size:Int=15,c:Color=ink,bold:Boolean=false,m:Modifier=Modifier,center:Boolean=false) {
    Text(v,m,color=c,fontSize=size.sp,fontFamily=face,fontWeight=if(bold) FontWeight.Bold else FontWeight.Medium,
        lineHeight=(size+4).sp,textAlign=if(center) TextAlign.Center else TextAlign.Start)
}
fun Modifier.panel()=fillMaxWidth().shadow(2.dp,RoundedCornerShape(16.dp),ambientColor=rule,spotColor=rule)
    .background(Color.White).border(1.dp,rule,RoundedCornerShape(16.dp))
@Composable fun Action(title:String,m:Modifier=Modifier,primary:Boolean=true,onClick:()->Unit) {
    val shape=RoundedCornerShape(15.dp)
    Box(m.heightIn(min=51.dp).clip(shape).background(if(primary) blue else pale)
        .border(1.dp,if(primary) blue else Color(0xFFCDDBFF),shape).clickable(onClick=onClick)
        .padding(horizontal=6.dp,vertical=10.dp),contentAlignment=Alignment.Center) {
        Txt(title,16,if(primary) Color.White else blue,true,center=true)
    }
}
class ConsoleState(val s:Store) {
    var tab by mutableIntStateOf(0)
    var focus by mutableStateOf(s.book.today)
    var forecast by mutableStateOf(false)
    var editJob by mutableStateOf(Job())
    var editShift by mutableStateOf<Shift?>(null)
    var imported by mutableStateOf<Importer?>(null)
    var restore by mutableStateOf<Ledger?>(null)
    var hide by mutableStateOf(true)
    fun open(k:String) { s.modal=k }
    fun gate(k:String)=open(if(s.pro) k else "pro")
    fun job(j:Job=Job()) {
        editJob=j
        if(s.book.jobs.none { it.id==j.id } && !s.book.canAdd(s.pro)) open("pro") else open("job")
    }
    fun shift(x:Shift?=null) {
        editShift=x
        if(s.book.jobs.isEmpty()) job() else open("shift")
    }
    fun save(next:Ledger,day:LocalDate?=null,planned:Boolean=false) {
        if(s.save(next)) {
            if(day!=null) { focus=day;forecast=planned;tab=0 }
            open("")
        }
    }
    fun out()=save(s.book.punchOut(),s.book.punchStartEpochSeconds.local(s.book.zone).toLocalDate())
}
@Composable fun Console(s:Store) {
    val ui=remember { ConsoleState(s) }
    val b=s.book
    val d=remember(b,s.lang) { Display(b,s.lang,s::t) }
    val p=b.period(ui.focus)
    val active=b.punchJob.isNotEmpty()
    var tick by remember(b.punchStartEpochSeconds) { mutableLongStateOf(now()) }
    LaunchedEffect(active) { while(active) { tick=maxOf(tick,now());delay(1000) } }
    val all=remember(b,ui.forecast) { b.entries(ui.forecast) }
    val rows=remember(all,p) { all.filter { it.shift.start.local(b.zone).toLocalDate() in p }.asReversed() }
    val live=remember(b,tick/60) {
        if(active) b.copy(shifts=b.shifts+b.live(tick)).entries().find { it.shift.id=="active" } else null
    }
    val feature=live ?: (if(rows.firstOrNull()?.shift?.demo==true) rows.firstOrNull {
        it.shift.start.local(b.zone).toLocalDate()!=it.shift.end.local(b.zone).toLocalDate() } else null) ?: rows.firstOrNull()
    val scroll=rememberScrollState()
    LaunchedEffect(ui.tab,p) { scroll.scrollTo(0) }
    Column(Modifier.fillMaxSize().background(paper).systemBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(start=17.dp,end=9.dp,top=6.dp,bottom=6.dp),verticalAlignment=Alignment.CenterVertically) {
            Txt("ShiftStub",29,bold=true,m=Modifier.weight(1f))
            IconButton({ui.open("share")},Modifier.size(40.dp)) { Icon(Icons.Outlined.IosShare,s.t("share"),tint=ink) }
            IconButton({ui.open("settings")},Modifier.size(40.dp)) { Icon(Icons.Outlined.Settings,s.t("settings"),tint=ink) }
            IconButton({ui.open("pro")},Modifier.size(40.dp)) {
                Canvas(Modifier.size(23.dp)) {
                    val w=size.width/10
                    val path=Path().apply {
                        moveTo(w,2*w);lineTo(3.3f*w,4*w);lineTo(5*w,w);lineTo(6.7f*w,4*w)
                        lineTo(9*w,2*w);lineTo(8*w,7*w);lineTo(2*w,7*w);close()
                    }
                    drawPath(path,blue,style=androidx.compose.ui.graphics.drawscope.Stroke(1.7.dp.toPx()))
                    drawLine(blue,Offset(2*w,9*w),Offset(8*w,9*w),1.6.dp.toPx())
                }
            }
        }
        Row(Modifier.padding(horizontal=17.dp).background(Color(0xFFE5EAF3),RoundedCornerShape(11.dp)).padding(3.dp)) {
            listOf("shifts","paycheck","jobs").forEachIndexed { i,k->
                val chosen=i==ui.tab
                Box(Modifier.weight(1f).then(if(chosen) Modifier.shadow(2.dp,RoundedCornerShape(9.dp))
                    .background(Color.White) else Modifier).clickable { ui.tab=i }.padding(vertical=7.dp),
                    contentAlignment=Alignment.Center) { Txt(s.t(k),14,if(chosen) blue else muted,chosen,center=true) }
            }
        }
        Column(Modifier.weight(1f).verticalScroll(scroll).padding(17.dp),verticalArrangement=Arrangement.spacedBy(15.dp)) {
            if(ui.tab!=2) Ticket(d,p,rows.total(),ui)
            when(ui.tab) {
                0->{
                    if(feature!=null) Feature(d,feature) { if(live!=null) ui.out() else ui.shift(feature.shift) }
                    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
                        Txt(s.t("recent"),19,bold=true,m=Modifier.weight(1f))
                        if(rows.isNotEmpty()) TextButton({
                            val x=b.duplicate(rows.first().shift)
                            ui.save(b.copy(shifts=b.shifts+x),x.start.local(b.zone).toLocalDate(),x.planned)
                        },contentPadding=PaddingValues(0.dp)) {
                            Icon(Icons.Outlined.ContentCopy,null,Modifier.size(16.dp))
                            Txt(" "+s.t("duplicate"),13,blue)
                        }
                    }
                    val recent=rows.filterNot { it.shift.id==feature?.shift?.id }
                    if(recent.isNotEmpty()) Column(Modifier.panel()) {
                        recent.forEachIndexed { i,e->
                            if(i>0) HorizontalDivider(Modifier.padding(start=68.dp),color=rule)
                            Recent(d,e) { ui.shift(e.shift) }
                        }
                    }
                    if(rows.isEmpty()) Txt(s.t("empty"),15,muted)
                    Forecast(ui,d,all)
                }
                1->{
                    val v=rows.total()
                    Column(Modifier.panel().padding(16.dp),verticalArrangement=Arrangement.spacedBy(13.dp)) {
                        listOf("regular","ot","night","weekend","tips","withheld","net").zip(listOf(
                            d.duration(v.regular),d.duration(v.overtime),d.duration(v.night),d.duration(v.weekend),
                            d.cash(v.tips),d.cash(v.gross-v.net),d.cash(v.net))).forEach { (k,x)->
                            Row { Txt(s.t(k),m=Modifier.weight(1f));Txt(x,15,if(k=="net") green else ink,true) }
                        }
                    }
                    Forecast(ui,d,all)
                    Action(s.t("taxes"),Modifier.fillMaxWidth(),false) { ui.gate("taxes") }
                    Action(s.t("share"),Modifier.fillMaxWidth()) { ui.open("share") }
                }
                else->{
                    b.jobs.forEach { j->
                        Column(Modifier.panel().clickable { ui.job(j) }.padding(17.dp)) {
                            Txt(j.name,18,bold=true)
                            Txt(d.cash(j.rate)+" / "+s.t("hrs")+"   ·   "+s.t("pause")+" "+j.pause,14,muted)
                            if(j.night>0) Txt(s.t("night")+" +"+d.cash(j.night)+"   "+clock(j.nightFrom)+"–"+clock(j.nightTo),14,teal)
                        }
                    }
                    Action("+ "+s.t("job"),Modifier.fillMaxWidth()) { ui.job() }
                    Action(s.t("importcsv"),Modifier.fillMaxWidth(),false) { ui.gate("share") }
                }
            }
            if(b.shifts.any { it.demo }) TextButton({s.save(b.clearDemo())}) { Txt(s.t("clear"),14,blue) }
        }
        HorizontalDivider(color=rule)
        Row(Modifier.fillMaxWidth().background(Color.White).padding(16.dp,12.dp),horizontalArrangement=Arrangement.spacedBy(9.dp)) {
            val sec=b.elapsed(tick)
            val time="%02d:%02d:%02d".format(sec/3600,sec/60%60,sec%60)
            Action(if(active) s.t("punchout")+"\n"+time else "◷  "+s.t("punchin"),Modifier.weight(0.86f)) {
                if(active) ui.out() else if(b.jobs.isEmpty()) ui.job() else ui.open("punchin")
            }
            Action("＋ "+s.t("overnight"),Modifier.weight(1.16f),false) { ui.shift() }
        }
    }
    Sheets(ui,d,rows,p)
}
@Composable fun Forecast(ui:ConsoleState,d:Display,all:List<Entry>) {
    val b=d.book
    Column(Modifier.panel().padding(horizontal=14.dp,vertical=8.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Txt(d.t("forecast"),m=Modifier.weight(1f))
            Switch(ui.forecast,{ ui.forecast=it })
        }
        if(ui.forecast) {
            val window=Period(b.today,b.today.plusWeeks(4))
            val f=all.filter { it.shift.start.local(b.zone).toLocalDate() in window }.total()
            Txt(d.t("fourweeks")+" · "+d.cash(f.gross)+" / "+d.cash(f.net),14,green,true)
        }
    }
}
@Composable fun Ticket(d:Display,p:Period,v:Pay,ui:ConsoleState) {
    val paleText=Color(0xFFD8E6FF)
    Column(Modifier.fillMaxWidth().background(blue,RoundedCornerShape(17.dp))) {
        Row(Modifier.fillMaxWidth().height(49.dp),verticalAlignment=Alignment.CenterVertically) {
            IconButton({ui.focus=p.from.minusDays(1)}) { Icon(Icons.Outlined.ChevronLeft,null,tint=Color.White) }
            Row(Modifier.weight(1f).clickable {ui.focus=d.book.today},horizontalArrangement=Arrangement.Center,verticalAlignment=Alignment.CenterVertically) {
                Icon(Icons.Outlined.CalendarToday,null,Modifier.size(16.dp),tint=Color.White)
                Txt("  "+d.range(p),15,Color.White,true,center=true)
            }
            IconButton({ui.focus=p.until}) { Icon(Icons.Outlined.ChevronRight,null,tint=Color.White) }
        }
        Canvas(Modifier.fillMaxWidth().height(1.dp)) {
            drawLine(paleText.copy(alpha=.7f),Offset.Zero,Offset(size.width,0f),1.dp.toPx(),
                pathEffect=PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(),3.dp.toPx())))
            drawCircle(paper,6.dp.toPx(),Offset.Zero)
            drawCircle(paper,6.dp.toPx(),Offset(size.width,0f))
        }
        Row(Modifier.padding(15.dp,16.dp),verticalAlignment=Alignment.CenterVertically) {
            val vals=listOf("%.1f".format(d.locale,v.hours),d.cash(v.gross,true),d.cash(v.net))
            listOf("hours","gross","net").forEachIndexed { i,k->
                if(i!=0) VerticalDivider(Modifier.height(48.dp).padding(horizontal=10.dp),color=Color.White.copy(alpha=.35f))
                Column(Modifier.weight(if(i==0) .78f else 1.14f)) {
                    Txt(d.t(k).uppercase(d.locale),10,paleText,true)
                    Spacer(Modifier.height(6.dp))
                    Txt(vals[i],when { vals[i].length>10->13; vals[i].length>7->18;vals[i].length>6->21;else->24 },Color.White,true)
                }
            }
        }
    }
}
