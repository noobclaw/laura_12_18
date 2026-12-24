package com.lauraco.vaulthome

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.text.TextPaint
import android.text.TextUtils
import java.io.ByteArrayOutputStream

object Reports {
    fun qr(code:String):Bitmap = qr(QR.matrix(code))
    private fun qr(matrix:Array<BooleanArray>):Bitmap {
        val n=(QR.size+8)*10
        val bitmap=Bitmap.createBitmap(n,n,Bitmap.Config.ARGB_8888)
        val c=Canvas(bitmap)
        c.drawColor(Color.WHITE)
        val ink=Paint()
        matrix.forEachIndexed { y,row -> row.forEachIndexed { x,on ->
            if(on) c.drawRect(40f+x*10,40f+y*10,50f+x*10,50f+y*10,ink)
        } }
        return bitmap
    }
    private fun Canvas.line(text:String,x:Int,y:Int,width:Int,size:Int=12,bold:Boolean=false) {
        val paint=TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize=size.toFloat()
            isFakeBoldText=bold
            color=Color.rgb(35,31,27)
        }
        val fitted=TextUtils.ellipsize(text.replace('\n',' '),paint,width.toFloat(),TextUtils.TruncateAt.END)
        drawText(fitted.toString(),x.toFloat(),(y+size).toFloat(),paint)
    }
    fun pdf(home:Home,labels:Boolean,t:(String)->String):ByteArray {
        val doc=PdfDocument()
        try {
            val edge=Paint().apply { color=Color.LTGRAY; style=Paint.Style.STROKE }
            val ink=Paint().apply { isFilterBitmap=false }
            layoutReport(home,labels,t) { layout ->
                val info=PdfDocument.PageInfo.Builder(ReportPage.WIDTH,ReportPage.HEIGHT,layout.number).create()
                val page=doc.startPage(info)
                try {
                    val canvas=page.canvas
                    for(label in layout.labels) {
                        val x=label.x
                        val y=label.y
                        canvas.drawRect(Rect(x,y,x+270,y+214),edge)
                        val bounds=Rect(label.qrLeft,label.qrTop,label.qrLeft+label.qrSize,label.qrTop+label.qrSize)
                        canvas.drawBitmap(qr(label.matrix),null,bounds,ink)
                    }
                    for(line in layout.lines) {
                        canvas.line(line.text,line.x,line.y,line.width,line.size,line.bold)
                    }
                } finally { doc.finishPage(page) }
            }
            return ByteArrayOutputStream().also { doc.writeTo(it) }.toByteArray()
        } finally { doc.close() }
    }
    fun card(context:Context,home:Home,hidden:Boolean,t:(String)->String):Bitmap {
        val image=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
        with(Canvas(image)) {
            drawColor(Color.rgb(250,247,242))
            line("VaultHome",74,76,940,78,true)
            drawBitmap(BitmapFactory.decodeResource(context.resources,R.drawable.crest),null,Rect(260,210,820,562),null)
            line(t(if(hidden) "inventory" else "replacement"),74,610,940,42)
            line(if(hidden) home.items.size.toString()+" "+t("items") else home.money(home.total),74,685,940,76,true)
            drawRect(74f,828f,1006f,836f,Paint().apply { color=Color.rgb(184,125,43) })
            line(home.rooms.size.toString()+" "+t("rooms")+"   ·   "+home.boxes.size+" "+t("bins"),74,882,940,42)
            home.rooms.take(4).forEachIndexed { i,r ->
                line(r.name,74,990+i*68,530,38,true)
                if(!hidden) line(home.money(home.subtotal(r.id)),620,990+i*68,410,36)
            }
        }
        return image
    }
}
