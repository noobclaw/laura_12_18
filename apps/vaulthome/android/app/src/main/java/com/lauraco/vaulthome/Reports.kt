package com.lauraco.vaulthome

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.text.TextPaint
import android.text.TextUtils
import java.io.ByteArrayOutputStream
import java.text.DateFormat
import java.util.Date

object Reports {
    fun qr(code:String):Bitmap {
        val matrix=QR.matrix(code)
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
            var page:PdfDocument.Page?=null
            var number=0
            lateinit var c:Canvas
            fun finish() {
                page?.let { doc.finishPage(it) }
                page=null
            }
            fun start(title:String) {
                finish()
                number++
                val next=doc.startPage(PdfDocument.PageInfo.Builder(612,792,number).create())
                page=next
                c=next.canvas
                c.line("VaultHome   /   "+title,32,30,510,20,true)
                c.line(number.toString(),550,32,45)
                c.line(home.currency+"    ·    "+DateFormat.getDateInstance().format(Date()),32,752,540,10)
            }
            try {
                if(labels) {
                    require(home.boxes.isNotEmpty())
                    val edge=Paint().apply { color=Color.LTGRAY; style=Paint.Style.STROKE }
                    home.boxes.forEachIndexed { i,b ->
                        if(i%6==0) start(t("labels"))
                        val x=32+i%2*276
                        val y=76+(i%6)/2*220
                        c.drawRect(Rect(x,y,x+270,y+214),edge)
                        c.drawBitmap(qr(b.code),null,Rect(x+53,y+4,x+217,y+168),Paint().apply { isFilterBitmap=false })
                        c.line(b.name,x+14,y+166,242,15,true)
                        c.line(home.rooms.first { it.id==b.room }.name,x+14,y+188,242)
                    }
                } else {
                    start(t("binder"))
                    c.line(t("replacement"),32,90,540,16)
                    c.line(home.money(home.total),32,119,540,32,true)
                    c.line(home.items.size.toString()+" "+t("items"),32,176,540)
                    var y=224
                    for(room in home.rooms) {
                        if(y>704) { start(t("rooms")); y=84 }
                        c.line(room.name,32,y,344,15,true)
                        c.line(home.money(home.subtotal(room.id)),390,y,194,15,true)
                        y+=30
                    }
                    fun table() {
                        start(t("items"))
                        c.line(t("name"),32,74,156,10,true)
                        c.line(t("serial"),192,74,118,10,true)
                        c.line(t("purchase"),314,74,94,10,true)
                        c.line(t("replacement"),414,74,174,10,true)
                        y=102
                    }
                    table()
                    for(box in home.boxes) {
                        val room=home.rooms.first { it.id==box.room }
                        for(item in home.items.filter { it.box==box.id }) {
                            if(y>700) table()
                            c.line(item.name+" ×"+item.qty,32,y,156,11,true)
                            c.line(item.serial,192,y,118,10)
                            c.line(item.purchase,314,y,94,10)
                            c.line(home.money(item.value),414,y,174,11,true)
                            c.line(room.name+"  /  "+box.name,32,y+16,540,10)
                            y+=38
                        }
                    }
                }
            } finally { finish() }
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
