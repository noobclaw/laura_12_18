package com.lauraco.roofseam

import android.content.Intent
import android.graphics.*
import android.graphics.pdf.PdfDocument
import androidx.compose.ui.graphics.toArgb
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID

internal data class QuoteLine(val label:String,val quantity:String,val price:String?)
internal data class QuotePage(val heading:String,val lines:List<QuoteLine>,val totalLabel:String,val total:String)

private fun quotePage(q:Revision,metric:Boolean,t:(String)->String,full:Boolean,prior:Revision?):QuotePage {
    val heading=if(prior!=null) "Rev ${prior.number} -> Rev ${q.number}" else if(full) "Rev ${q.number}" else t("total")
    val keys=if(prior!=null) (listOf("area","panels","bundles")+catalog).filter {
        kotlin.math.abs(q.delta(prior,it))>1e-8 || q.cents(it)!=prior.cents(it)
    } else if(full) q.keys else q.keys.take(6)
    val lines=keys.map { k ->
        val value=if(prior!=null) q.delta(prior,k) else q.quantities.getValue(k)
        val price=if(full && k in catalog) usd(q.cents(k)-(prior?.cents(k) ?: 0L)) else null
        QuoteLine(t(k),quantity(k,value,metric),price)
    }
    return QuotePage(heading,lines,t(if(prior==null) "total" else "diff")+" · USD",
        usd(q.total-(prior?.total ?: 0L)))
}

internal fun quotePages(q:Revision,metric:Boolean,prior:Revision?=null,t:(String)->String) = buildList {
    add(quotePage(q,metric,t,true,null))
    if(prior!=null) add(quotePage(q,metric,t,true,prior))
}

fun render(q:Revision,metric:Boolean,t:(String)->String,full:Boolean,prior:Revision?=null):Bitmap =
    renderPage(q,t,full,quotePage(q,metric,t,full,prior))

private fun renderPage(q:Revision,t:(String)->String,full:Boolean,page:QuotePage):Bitmap {
    val bitmap=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
    val canvas=Canvas(bitmap)
    val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface=Typeface.DEFAULT_BOLD }
    val red=oxide.toArgb()
    val blue=steel.toArgb()
    val dark=ink.toArgb()
    fun rect(x:Int,y:Int,w:Int,h:Int,c:Int) {
        paint.color=c
        canvas.drawRect(x.toFloat(),y.toFloat(),(x+w).toFloat(),(y+h).toFloat(),paint)
    }
    fun label(text:String,x:Int,y:Int,size:Int,c:Int,width:Int) {
        paint.textSize=size.toFloat()
        paint.color=c
        val ratio=minOf(1f,width/paint.measureText(text).coerceAtLeast(1f))
        canvas.save()
        canvas.translate(x.toFloat(),y.toFloat()+size)
        canvas.scale(ratio,ratio)
        canvas.drawText(text,0f,0f,paint)
        canvas.restore()
    }
    canvas.drawColor(cream.toArgb())
    rect(0,0,1080,16,red)
    paint.color=red
    canvas.drawPath(Path().apply {
        moveTo(55f,136f); lineTo(120f,60f); lineTo(185f,136f); close()
    },paint)
    for(i in -2..2) rect(119+18*i,65+21*kotlin.math.abs(i),3,70-21*kotlin.math.abs(i),0xffffab77.toInt())
    label("RoofSeam",205,65,55,dark,500)
    label(page.heading,695,75,30,red,359)
    label(q.name,66,182,46,dark,951)
    label(t(if(q.metal) "metal" else "shingles")+"   ·   "+t("waste")+" "+num(q.waste)+"%",66,260,33,blue,960)
    rect(46,344,988,756,Color.WHITE)
    val step=if(full) minOf(40,720/page.lines.size.coerceAtLeast(1)) else 116
    val font=if(full) 25 else 38
    page.lines.forEachIndexed { i,line ->
        val y=364+i*step
        rect(72,y+step-5,936,1,rule.toArgb())
        label(line.label,78,y,font,dark,if(full) 436 else 530)
        label(line.quantity,if(full) 523 else 618,y,font,blue,if(full) 251 else 390)
        line.price?.let { label(it,781,y,font,dark,232) }
    }
    label(page.totalLabel,66,1140,36,dark,450)
    label(page.total,535,1128,54,moss.toArgb(),510)
    label(t("check"),66,1260,25,blue,960)
    return bitmap
}

fun document(q:Revision,metric:Boolean,prior:Revision?=null,t:(String)->String):ByteArray {
    val pages=quotePages(q,metric,prior,t)
    val doc=PdfDocument()
    try {
        pages.forEachIndexed { index,content ->
            val image=renderPage(q,t,true,content)
            val page=doc.startPage(PdfDocument.PageInfo.Builder(540,675,index+1).create())
            try {
                page.canvas.drawBitmap(image,null,Rect(0,0,540,675),null)
            } finally { doc.finishPage(page) }
        }
        return ByteArrayOutputStream().use { out -> doc.writeTo(out); out.toByteArray() }
    } finally { doc.close() }
}

private fun Store.sendFile(name:String,mime:String,make:()->ByteArray) {
    runCatching {
        val dir=File(host.cacheDir,"sheets/"+UUID.randomUUID()).apply { mkdirs() }
        val file=File(dir,name).apply { writeBytes(make()) }
        val uri=FileProvider.getUriForFile(host,host.packageName+".sheets",file)
        val send=Intent(Intent.ACTION_SEND).apply {
            type=mime
            putExtra(Intent.EXTRA_STREAM,uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        host.startActivity(Intent.createChooser(send,name))
    }.onFailure { notifyUser("fileerror") }
}
fun Store.shareCard() = sendFile("RoofSeam.png","image/png") {
    ByteArrayOutputStream().use {
        check(render(job.quote(),metric,::t,false).compress(Bitmap.CompressFormat.PNG,100,it))
        it.toByteArray()
    }
}
fun Store.sharePdf(q:Revision) {
    if(pro && q in job.revisions) sendFile("RoofSeam-Rev${q.number}.pdf","application/pdf") {
        document(q,metric,job.revisions.getOrNull(q.number-2),::t)
    }
}
fun Store.shareCuts() = sendFile("RoofSeam.csv","text/csv") {
    val f=if(metric) 25.4 else 1.0
    buildString {
        appendLine("Panel,Width,Left,Right,Blank,Unit,Gauge")
        for(c in job.plane.cuts) {
            val lengths=listOf(c.right-c.left,c.start,c.end,c.length).joinToString(",") { num(it*f,6) }
            appendLine("${c.number},$lengths,"+(if(metric) "mm" else "in")+","+t(job.plane.gauge))
        }
    }.encodeToByteArray()
}
