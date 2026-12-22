package com.lauraco.carbinder

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfDocument
import java.io.ByteArrayOutputStream
import android.util.Base64

fun receiptImage(text:String):Pair<Bitmap,String> {
    val bmp=Bitmap.createBitmap(900,600,Bitmap.Config.ARGB_8888)
    val canvas=Canvas(bmp)
    canvas.drawColor(Color.WHITE)
    val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply { color=Color.BLACK; textSize=44f; typeface=Typeface.MONOSPACE }
    text.lines().forEachIndexed { i,line -> canvas.drawText(line,50f,90f+88*i,paint) }
    val buffer=ByteArrayOutputStream()
    bmp.compress(Bitmap.CompressFormat.JPEG,92,buffer)
    return bmp to Base64.encodeToString(buffer.toByteArray(),Base64.NO_WRAP)
}

fun demoWithReceipt():Vehicle {
    val v=demoCar()
    val a=v.entries.last()
    val text=a.shop+"\n"+a.date+"\nOdometer: "+a.meter.reading()+" mi\n"+a.fuel.fmt(2)+" L\nTotal: "+a.cost.fmt(2)
    return v.copy(entries=v.entries.dropLast(1)+a.copy(photo=receiptImage(text).second))
}

class Artwork(private val ctx:Context,private val t:Strings) {
    private val ink=Color.rgb(20,23,26)
    private val red=Color.rgb(217,50,38)
    private val steel=Color.rgb(93,101,112)
    private val logo=BitmapFactory.decodeResource(ctx.resources,R.drawable.ic_brand)
    private fun Canvas.line(text:String,x:Int,y:Int,size:Int,color:Int,width:Int,bold:Boolean=false) {
        val p=Paint(Paint.ANTI_ALIAS_FLAG)
        p.typeface=ctx.resources.getFont(if(bold) R.font.inter700 else R.font.inter500)
        p.color=color
        p.textSize=size.toFloat()
        val w=p.measureText(text)
        if(w>width) p.textSize*=width/w
        drawText(text,x.toFloat(),y.toFloat(),p)
    }
    private fun Canvas.header(w:Int,h:Int) {
        drawColor(Color.rgb(245,246,248))
        val paint=Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        paint.color=ink
        drawRect(0f,0f,w.toFloat(),h.toFloat(),paint)
        drawBitmap(logo,null,Rect(h/4,h/4,3*h/4,3*h/4),paint)
        line("CarBinder",h,h*5/8,h/3,Color.WHITE,w/2,true)
        paint.color=red
        drawRect(0f,h-6f,w.toFloat(),h.toFloat(),paint)
    }
    private fun drawPage(canvas:Canvas,rows:List<String>,n:Int,count:Int) = with(canvas) {
        header(612,80)
        line("$n / $count",512,49,16,Color.WHITE,80)
        rows.forEachIndexed { j,s ->
            val title=j==0 || s==t("index_receipts") || s==t("health")
            line(s,32,120+j*24,if(title) 17 else 12,if(title) red else ink,550,title)
        }
    }
    fun preview(rows:List<String>,n:Int,count:Int)=Bitmap.createBitmap(612,792,Bitmap.Config.ARGB_8888).also {
        drawPage(Canvas(it),rows,n,count)
    }
    fun pdf(pages:List<List<String>>):ByteArray {
        val doc=PdfDocument()
        try {
            pages.forEachIndexed { i,rows ->
                val page=doc.startPage(PdfDocument.PageInfo.Builder(612,792,i+1).create())
                try { drawPage(page.canvas,rows,i+1,pages.size) } finally { doc.finishPage(page) }
            }
            return ByteArrayOutputStream().use { doc.writeTo(it); it.toByteArray() }
        } finally { doc.close() }
    }
    fun card(v:Vehicle,hide:Boolean):Bitmap {
        val bmp=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
        with(Canvas(bmp)) {
            header(1080,184)
            line(v.name,62,304,72,ink,955,true)
            val d=distances[v.d]
            line(v.meter.reading()+" "+d+"    •    "+today(),62,382,43,steel,960)
            if(!hide) line("VIN "+v.vin+"   •   "+t("total")+" "+v.total.fmt(2)+" "+currencies[v.c],62,459,38,ink,955)
            line(t("health"),62,580,52,red,955,true)
            v.rules.forEachIndexed { i,r ->
                val state=r.state(v.meter)
                val y=675+i*108
                line(t("s"+r.kind),62,y,38,ink,460,true)
                line(t("st"+state),550,y,34,listOf(Color.rgb(14,138,120),Color.rgb(217,119,6),red)[state],190,true)
                line(r.date,768,y,34,steel,250)
                line((r.due-v.meter).reading()+" "+d+" "+t("left")+"    /    "+r.days()+" "+t("days"),62,y+42,29,steel,930)
            }
        }
        return bmp
    }
}
