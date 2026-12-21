package com.lauraco.shiftstub

import android.content.Intent
import android.graphics.*
import android.graphics.pdf.PdfDocument
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.text.NumberFormat
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Currency
import java.util.Locale

class Display(val book:Ledger,val lang:String,val t:(String)->String) {
    val locale=Locale.forLanguageTag(if(lang=="en") "en-US" else lang)
    private val money=NumberFormat.getCurrencyInstance(locale).apply {
        currency=Currency.getInstance(book.currency)
        maximumFractionDigits=if(book.currency=="JPY") 0 else 2
        minimumFractionDigits=maximumFractionDigits
    }
    fun cash(n:Double,short:Boolean=false):String {
        money.minimumFractionDigits=if(short && n%1==0.0) 0 else money.maximumFractionDigits
        return money.format(n)
    }
    fun date(d:LocalDate,pattern:String="EEE, MMM d")=d.format(DateTimeFormatter.ofPattern(pattern,locale))
    fun range(p:Period):String {
        val last=p.until.minusDays(1)
        return date(p.from,if(p.from.year==last.year) "MMM d" else "MMM d, yyyy")+" – "+
            date(last,if(p.from.month==last.month) "d, yyyy" else "MMM d, yyyy")
    }
    fun duration(h:Double,compact:Boolean=false):String {
        val min=Math.round(h*60)
        return when {
            compact && min<60 && min>0->min.toString()+t("mins")
            compact && min%60==0L->(min/60).toString()+t("hrs")
            else->(min/60).toString()+t("hrs")+" "+(min%60).toString().padStart(2,'0')+t("mins")
        }
    }
}
private const val blueInk=0xFF1D4ED8.toInt()
private const val darkInk=0xFF0F172A.toInt()
private const val whiteInk=0xFFFFFFFF.toInt()
private fun Canvas.label(value:String,x:Int,y:Int,width:Int,size:Int,color:Int=darkInk,bold:Boolean=false) {
    val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize=size.toFloat()
        this.color=color
        isFakeBoldText=bold
        val w=measureText(value)
        if(w>width) textSize*=width/w
    }
    drawText(value,x.toFloat(),y.toFloat(),paint)
}
internal data class PdfLabel(val value:String,val x:Int,val y:Int,val width:Int,val size:Int,val color:Int,val bold:Boolean)
internal class PdfPage(val number:Int) {
    companion object {
        const val WIDTH=612
        const val HEIGHT=792
        const val SUMMARY_TOP=652
    }
    val labels=mutableListOf<PdfLabel>()
    fun label(value:String,x:Int,y:Int,width:Int,size:Int,color:Int=darkInk,bold:Boolean=false) {
        labels.add(PdfLabel(value,x,y,width,size,color,bold))
    }
}

// Lay out one page at a time, independently of the Android graphics backend.
internal fun Display.pdfLayout(rows:List<Entry>,title:String):Sequence<PdfPage> {
    val pages=rows.chunked(18).ifEmpty { listOf(emptyList()) }
    val p=rows.total()
    return pages.asSequence().mapIndexed { index,items->
        PdfPage(index+1).apply {
            label("ShiftStub",80,48,150,22,blueInk,true)
            label(t("pdf"),240,48,300,17,darkInk,true)
            label("${index+1}/${pages.size}",545,48,50,12)
            label(title+"  ·  "+book.currency,32,88,540,14)
            val keys=listOf("job","date","start","pause","hours","gross","net")
            val xs=listOf(32,148,226,320,376,431,511,585)
            fun line(values:List<String>,y:Int,color:Int) {
                values.forEachIndexed { i,v->label(v,xs[i],y,xs[i+1]-xs[i]-4,11,color) }
            }
            line(keys.map(t),115,blueInk)
            items.forEachIndexed { i,e->
                val a=e.shift.start.local(book.zone)
                val b=e.shift.end.local(book.zone)
                val y=139+i*28
                line(listOf(e.job.name,a.toLocalDate().toString(),clock(a.minuteOfDay())+"–"+clock(b.minuteOfDay())+
                    (if(a.toLocalDate()!=b.toLocalDate()) t("nextday") else ""),e.shift.pause.toString(),
                    number(e.pay.hours),number(e.pay.gross),number(e.pay.net)),y,darkInk)
                label(listOf("regular","ot","night","weekend","tips").zip(listOf(e.pay.regular,e.pay.overtime,e.pay.night,e.pay.weekend,e.pay.tips))
                    .joinToString("    ") { t(it.first)+" "+number(it.second) },32,y+11,550,9,0xFF444444.toInt())
            }
            label(listOf("regular","ot","night","weekend").zip(listOf(p.regular,p.overtime,p.night,p.weekend))
                .joinToString("     "){t(it.first)+" "+duration(it.second,true)},38,679,532,12,whiteInk)
            label(t("tips")+" "+cash(p.tips)+"     "+t("withheld")+" "+cash(p.gross-p.net),38,708,532,13,whiteInk)
            label(t("hours")+" "+number(p.hours)+"     "+t("gross")+" "+cash(p.gross)+"     "+t("net")+" "+cash(p.net),38,744,532,17,whiteInk,true)
        }
    }
}

fun Display.pdf(rows:List<Entry>,title:String,logo:Bitmap?=null):ByteArray {
    val doc=PdfDocument()
    try {
        pdfLayout(rows,title).forEach { layout->
            val page=doc.startPage(PdfDocument.PageInfo.Builder(PdfPage.WIDTH,PdfPage.HEIGHT,layout.number).create())
            try {
                with(page.canvas) {
                    drawColor(Color.WHITE)
                    if(logo!=null) drawBitmap(logo,null,Rect(30,24,72,66),null)
                    drawRect(24f,PdfPage.SUMMARY_TOP.toFloat(),588f,766f,Paint().apply { color=blueInk })
                    layout.labels.forEach { l->label(l.value,l.x,l.y,l.width,l.size,l.color,l.bold) }
                }
            } finally { doc.finishPage(page) }
        }
        return ByteArrayOutputStream().also { doc.writeTo(it) }.toByteArray()
    } finally { doc.close() }
}
fun Display.card(p:Pay,title:String,hide:Boolean,logo:Bitmap):ByteArray {
    val image=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
    with(Canvas(image)) {
        drawColor(0xFFF6F8FC.toInt())
        drawBitmap(logo,null,Rect(72,90,208,226),null)
        label("ShiftStub",240,187,720,85,darkInk,true)
        drawRoundRect(64f,318f,1016f,1230f,48f,48f,Paint().apply { color=blueInk })
        label(title,128,450,822,58,Color.WHITE,true)
        for(i in 0..30) drawCircle(90f+i*30,530f,5f,Paint().apply { color=Color.WHITE })
        val keys=if(hide) listOf("hours","regular","ot") else listOf("hours","gross","net")
        val vals=if(hide) listOf(duration(p.hours),duration(p.regular),duration(p.overtime))
            else listOf(duration(p.hours),cash(p.gross),cash(p.net))
        keys.forEachIndexed { i,k->
            label(t(k),126,633+i*200,826,40,Color.WHITE)
            label(vals[i],126,737+i*200,826,90,Color.WHITE,true)
        }
    }
    return ByteArrayOutputStream().also { image.compress(Bitmap.CompressFormat.PNG,100,it) }.toByteArray()
}
fun Store.share(bytes:ByteArray,ext:String,mime:String) {
    val dir=File(host.cacheDir,"sheets").apply { mkdirs() }
    val staleBefore=System.currentTimeMillis()-86_400_000L
    dir.listFiles()?.filter { it.name.startsWith("ShiftStub-") && it.lastModified()<staleBefore }?.forEach { it.delete() }
    val file=File(dir,"ShiftStub-"+uid()+"."+ext)
    file.writeBytes(bytes)
    val uri=FileProvider.getUriForFile(host,host.packageName+".sheets",file)
    val intent=Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM,uri)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    host.startActivity(Intent.createChooser(intent,t("share")))
}
