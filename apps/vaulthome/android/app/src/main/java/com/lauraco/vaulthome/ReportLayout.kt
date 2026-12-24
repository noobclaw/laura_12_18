package com.lauraco.vaulthome

import java.text.DateFormat
import java.util.Date

/** Coordinates are PDF points measured from the top left of a Letter page. */
internal class ReportPage(val number:Int) {
    companion object {
        const val WIDTH = 612
        const val HEIGHT = 792
    }
    class Line(val text:String, val x:Int, val y:Int, val width:Int, val size:Int, val bold:Boolean)
    class Label(val x:Int, val y:Int, val matrix:Array<BooleanArray>) {
        val qrLeft = x+53
        val qrTop = y+4
        val qrSize = 164
    }
    val lines = mutableListOf<Line>()
    val labels = mutableListOf<Label>()

    fun line(text:String,x:Int,y:Int,width:Int,size:Int=12,bold:Boolean=false) {
        lines.add(Line(text,x,y,width,size,bold))
    }
}

/** Emit one complete page at a time, keeping Android graphics out of pagination. */
internal fun layoutReport(home:Home, labels:Boolean, t:(String)->String, emit:(ReportPage)->Unit) {
    val footer = home.currency+"    ·    "+DateFormat.getDateInstance().format(Date())
    var number = 0
    fun page(title:String, draw:ReportPage.()->Unit) {
        val page = ReportPage(++number)
        page.line("VaultHome   /   "+t(title),32,30,510,20,true)
        page.line(number.toString(),550,32,45)
        page.line(footer,32,752,540,10)
        page.draw()
        emit(page)
    }

    if(labels) {
        require(home.boxes.isNotEmpty())
        for(sheet in home.boxes.asSequence().chunked(6)) {
            page("labels") {
                sheet.forEachIndexed { i,box ->
                    val x=32+i%2*276
                    val y=76+i/2*220
                    this.labels.add(ReportPage.Label(x,y,QR.matrix(box.code)))
                    line(box.name,x+14,y+166,242,15,true)
                    line(home.rooms.first { it.id==box.room }.name,x+14,y+188,242)
                }
            }
        }
        return
    }

    val rooms = home.rooms.iterator()
    fun ReportPage.roomRows(top:Int) {
        for(y in top..704 step 30) {
            if(!rooms.hasNext()) break
            val room = rooms.next()
            line(room.name,32,y,344,15,true)
            line(home.money(home.subtotal(room.id)),390,y,194,15,true)
        }
    }
    page("binder") {
        line(t("replacement"),32,90,540,16)
        line(home.money(home.total),32,119,540,32,true)
        line(home.items.size.toString()+" "+t("items"),32,176,540)
        roomRows(224)
    }
    while(rooms.hasNext()) page("rooms") { roomRows(84) }

    val rows = home.boxes.asSequence().flatMap { box ->
        val room = home.rooms.first { it.id==box.room }
        val location = room.name+"  /  "+box.name
        home.items.asSequence().filter { it.box==box.id }.map { it to location }
    }.iterator()
    do {
        page("items") {
            line(t("name"),32,74,156,10,true)
            line(t("serial"),192,74,118,10,true)
            line(t("purchase"),314,74,94,10,true)
            line(t("replacement"),414,74,174,10,true)
            for(y in 102..700 step 38) {
                if(!rows.hasNext()) break
                val (item,location) = rows.next()
                line(item.name+" ×"+item.qty,32,y,156,11,true)
                line(item.serial,192,y,118,10)
                line(item.purchase,314,y,94,10)
                line(home.money(item.value),414,y,174,11,true)
                line(location,32,y+16,540,10)
            }
        }
    } while(rows.hasNext())
}
