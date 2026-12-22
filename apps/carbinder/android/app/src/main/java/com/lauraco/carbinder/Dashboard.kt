package com.lauraco.carbinder

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import kotlin.math.*
import java.io.ByteArrayOutputStream

@Composable fun Panel(content:@Composable ColumnScope.()->Unit) {
    Surface(shape=RoundedCornerShape(20.dp),color=Color.White,border=BorderStroke(1.dp,edge)) {
        Column(Modifier.fillMaxWidth().padding(15.dp),verticalArrangement=Arrangement.spacedBy(9.dp),content=content)
    }
}
@Composable fun Heading(s:String) { Text(s,fontSize=19.sp,fontWeight=FontWeight.Bold) }
@Composable fun Action(s:String,go:()->Unit) {
    Button(go,Modifier.fillMaxWidth().heightIn(min=48.dp),shape=RoundedCornerShape(14.dp)) { Text(s,fontWeight=FontWeight.Bold) }
}
@Composable fun Tag(s:String,color:Color=teal) {
    Text(s,Modifier.background(color.copy(alpha=.10f),RoundedCornerShape(25.dp)).padding(horizontal=9.dp,vertical=5.dp),
        color=color,fontSize=12.sp,fontWeight=FontWeight.Bold)
}
@Composable fun Choice(label:String,items:List<String>,index:Int,change:(Int)->Unit) {
    var show by remember { mutableStateOf(false) }
    Box {
        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(Color.White).clickable { show=true }.padding(13.dp),
            verticalAlignment=Alignment.CenterVertically) {
            if(label.isNotEmpty()) Text(label,Modifier.weight(1f),color=steel)
            Text(items[index]+"  ▾",fontWeight=FontWeight.Bold)
        }
        DropdownMenu(show,{show=false}) {
            items.forEachIndexed { i,s -> DropdownMenuItem(text={Text(s)},onClick={show=false;change(i)}) }
        }
    }
}
@Composable fun MainActivity.Switcher(v:Vehicle?) {
    if(v!=null) {
        Choice("",book.cars.map { it.name },book.cars.indexOf(v)) { selected=book.cars[it].name }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(t("v"+v.kind)+"   •   "+v.meter.reading()+" "+distances[v.d],Modifier.weight(1f),color=steel)
            TextButton({page="vehicle"}) { Text(t("vehicle")+"  ✎") }
        }
    }
    if(tab==0 || v==null) Row(verticalAlignment=Alignment.CenterVertically) {
        TextButton({if(allowed(store.pro,book.cars.size+1)) page="add" else gate()}) { Text("+ "+t("add")) }
        Spacer(Modifier.weight(1f))
        var menu by remember { mutableStateOf(false) }
        Box {
            TextButton({menu=true}) { Text(t("demo")+" ▾",color=steel) }
            DropdownMenu(menu,{menu=false}) {
                val real=book.cars.filterNot { it.demo }
                if(real.size<book.cars.size) DropdownMenuItem(text={Text(t("clear"))},onClick={menu=false;commit(Book(real),true)})
                DropdownMenuItem(text={Text(t("reset"))},onClick={
                    menu=false
                    if(allowed(store.pro,real.size+1)) {
                        val demo=demoWithReceipt()
                        commit(Book(real+demo),true,demo.name)
                    } else gate()
                })
            }
        }
    }
}
@Composable private fun Trend(points:List<Double>) {
    Canvas(Modifier.fillMaxWidth().height(42.dp)) {
        if(points.size<2) return@Canvas
        val lo=points.min()
        val range=max(points.max()-lo,0.001)
        val path=Path()
        points.forEachIndexed { i,x ->
            val px=6+(size.width-12)*i/(points.size-1)
            val py=6+(size.height-12)*(1-(x-lo)/range).toFloat()
            if(i==0) path.moveTo(px,py) else path.lineTo(px,py)
            drawCircle(teal,5f,Offset(px,py))
        }
        drawPath(path,teal,style=Stroke(3.dp.toPx(),join=StrokeJoin.Round))
    }
}
@Composable private fun Dial(fraction:Double,number:String,label:String,modifier:Modifier) {
    Column(modifier,horizontalAlignment=Alignment.CenterHorizontally) {
        Canvas(Modifier.fillMaxWidth().height(79.dp)) {
            val r=min(size.width*.46f,size.height*.87f)
            val c=Offset(size.width/2,size.height-6)
            val top=c-Offset(r,r)
            val box=Size(2*r,2*r)
            val stroke=Stroke(6.dp.toPx(),cap=StrokeCap.Round)
            drawArc(edge,180f,180f,false,top,box,style=stroke)
            drawArc(red,180f,30f,false,top,box,style=stroke)
            fun at(f:Double,length:Float):Offset {
                val a=PI*(1+f)
                return c+Offset(cos(a).toFloat(),sin(a).toFloat())*(r*length)
            }
            for(i in 0..20) drawLine(steel,at(i/20.0,.9f),at(i/20.0,if(i%5==0) .72f else .82f),1.dp.toPx())
            drawLine(red,c,at(fraction.coerceIn(0.0,1.0),.72f),3.dp.toPx(),StrokeCap.Round)
            drawCircle(ink,5.dp.toPx(),c)
        }
        Heading(number)
        Text(label,color=steel,fontSize=12.sp)
    }
}
@Composable fun MainActivity.Garage(v:Vehicle) {
    val d=distances[v.d]
    Column(Modifier.fillMaxWidth().background(ink,RoundedCornerShape(22.dp)).padding(19.dp),
        verticalArrangement=Arrangement.spacedBy(6.dp)) {
        Row {
            Column(Modifier.weight(1f)) {
                Text(t("total"),color=Color.LightGray)
                Text(v.total.fmt(2)+" "+currencies[v.c],color=Color.White,fontWeight=FontWeight.Bold,fontSize=23.sp)
            }
            Column {
                Text(t("cost")+" / "+d,color=Color.LightGray)
                Text(v.per.fmt(3),color=Color.White,fontWeight=FontWeight.Bold,fontSize=23.sp)
            }
        }
        HorizontalDivider(color=steel)
        Text(t("economy"),color=Color.LightGray)
        Text(v.average.fmt()+" "+v.unit+" ("+volumes[v.u]+" + "+d+")",color=Color.White,fontWeight=FontWeight.Bold,fontSize=19.sp)
        Trend(v.trend.takeLast(12))
    }
    Action("+ "+t("log_entry")) { page="service" }
    Heading(t("health"))
    v.rules.forEach { r ->
        Panel {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Text(t("s"+r.kind),Modifier.weight(1f),fontWeight=FontWeight.Bold,fontSize=17.sp)
                val state=r.state(v.meter)
                Tag(t("st"+state),tones[state])
            }
            Row {
                Dial((r.due-v.meter)/r.span,(r.due-v.meter).reading(),d+" "+t("left"),Modifier.weight(1f))
                Dial(r.days()/(30.4375*r.months),r.days().toString(),t("days"),Modifier.weight(1f))
            }
            HorizontalDivider(color=edge)
            Row {
                TextButton({rule=r;page="interval"},Modifier.weight(1f)) { Text(r.date+"  ✎",color=steel) }
                TextButton({rule=r;page="complete"},Modifier.weight(1f)) { Text(t("complete")) }
            }
        }
    }
    Heading(t("recent"))
    v.entries.sortedByDescending { it.date }.take(3).forEach { Record(v,it) }
}
@Composable fun MainActivity.Record(v:Vehicle,a:Entry) {
    Panel {
        Row {
            Text(a.title,Modifier.weight(1f),fontWeight=FontWeight.Bold)
            Text(a.cost.fmt(2)+" "+currencies[v.c],fontWeight=FontWeight.Bold)
        }
        Text(a.date+"  •  "+a.shop,color=steel)
        Text(a.meter.reading()+" "+distances[v.d]+if(a.fuel>0) "   •   "+a.fuel.fmt(2)+" "+volumes[v.u] else "")
        Row(horizontalArrangement=Arrangement.spacedBy(6.dp)) {
            Tag(t("guard_iso")+" ✓")
            if(a.photo.isNotEmpty()) Box(Modifier.clickable { receipt=a.photo;page="receipt" }) { Tag(t("receipt")+" ✓") }
        }
    }
}
@Composable fun MainActivity.Ledger(v:Vehicle) {
    var search by remember { mutableStateOf("") }
    var filter by remember { mutableIntStateOf(0) }
    Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        Button({page="service"},Modifier.weight(1f)) { Text("+ "+t("service")) }
        Button({page="fill"},Modifier.weight(1f)) { Text("+ "+t("fill")) }
    }
    Field(t("search"),search) { search=it }
    Row(Modifier.horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
        listOf("all_entries","service","fuel","receipts").forEachIndexed { i,k ->
            FilterChip(selected=i==filter,onClick={filter=i},label={Text(t(k))})
        }
    }
    DataButtons()
    v.entries.sortedByDescending { it.date }.filter {
        (it.date+" "+it.shop+" "+it.title).contains(search,true) &&
            when(filter) { 1 -> it.fuel==0.0; 2 -> it.fuel>0; 3 -> it.photo.isNotEmpty(); else -> true }
    }.forEach { Record(v,it) }
}
@Composable fun MainActivity.Binder(v:Vehicle) {
    val art=remember { Artwork(this,t) }
    val pages=remember(v) { Pages.layout(v,t::invoke) }
    var i by remember { mutableIntStateOf(0) }
    Heading(t("binder"))
    val preview=remember(i,pages) { art.preview(pages[i],i+1,pages.size).asImageBitmap() }
    Image(preview,t("pdf"),Modifier.fillMaxWidth().aspectRatio(612f/792))
    Row(verticalAlignment=Alignment.CenterVertically) {
        TextButton({i--},enabled=i>0) { Text("◀") }
        Text("  "+(i+1)+" / "+pages.size,Modifier.weight(1f))
        TextButton({i++},enabled=i<pages.lastIndex) { Text("▶") }
    }
    Action(t("export_pdf")+"   ♛") { if(store.pro) share("pdf","application/pdf",art.pdf(pages),true) else gate() }
    Action(t("share")) { page="share" }
}
@Composable fun MainActivity.CardPage(v:Vehicle) {
    var hide by remember { mutableStateOf(true) }
    val bmp=remember(v,hide) { Artwork(this,t).card(v,hide) }
    Image(bmp.asImageBitmap(),t("share"),Modifier.fillMaxWidth().aspectRatio(.8f))
    Row(verticalAlignment=Alignment.CenterVertically) {
        Text(t("hide"),Modifier.weight(1f))
        Switch(hide,{hide=it})
    }
    Action(t("share")) {
        val data=ByteArrayOutputStream()
        bmp.compress(android.graphics.Bitmap.CompressFormat.PNG,100,data)
        share("png","image/png",data.toByteArray(),true)
    }
}
