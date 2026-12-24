package com.lauraco.rentledger

import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import java.io.ByteArrayOutputStream

object ExpenseReceiptParser {
    val pattern=Regex("""(?i)(?<![a-z])(?:grand\s*total|amount\s*due|total|合計|總計|总计|합계|gesamt|totale|importe|valor)\s*[:：]?\s*[A-Z$€£¥ ]*([0-9][0-9.,]*[.,][0-9]{2})""")
    fun parse(text:String):Long? = pattern.findAll(text).lastOrNull()?.groupValues?.get(1)?.let {
        cents(it.replace(Regex("""[.,](?=\d{3}[.,])"""),""))
    }
}

object LegacyCSV {
    val aliases = listOf(listOf("property","propertyname","address","propertyaddress","building"),
        listOf("unit","unitname","unitnumber","apartment","rentalunit"),
        listOf("tenant","tenantname","lessee","renter"),
        listOf("openingbalance","balance","amountdue","balancedue","outstanding"),
        listOf("date","asof","balancedate","openingdate","openingbalancedate","startdate"),
        listOf("rent","monthlyrent","rentamount","rentalamount"))
    fun rows(raw:String):List<List<String>> {
        val text=raw.replace("\r\n","\n").replace('\r','\n')+"\n"
        val sep=if(';' in text.substringBefore('\n')) ';' else ','
        val result=mutableListOf<List<String>>()
        val row=mutableListOf<String>()
        val field=StringBuilder()
        var quoted=false
        var i=0
        while(i<text.length) {
            val ch=text[i++]
            if(ch=='"') {
                if(quoted && text.getOrNull(i)=='"') { field.append(ch); i++ }
                else quoted=!quoted
            } else if(!quoted && (ch==sep || ch=='\n')) {
                row.add(field.toString().trim())
                field.clear()
                if(ch=='\n') {
                    if(row.any { it.isNotEmpty() }) result.add(row.toList())
                    row.clear()
                }
            } else field.append(ch)
        }
        require(!quoted && result.size>1)
        return result
    }
    fun suggest(raw:List<String>):List<Int> {
        val header=raw.map { it.lowercase().filter(Char::isLetter) }
        return aliases.map { names -> header.indexOfFirst { it in names } }
    }
    fun read(raw:String,book:Book,mapping:List<Int>?=null):List<Rental> {
        val lines=rows(raw)
        val columns=mapping ?: suggest(lines.first())
        require(columns.size==6 && columns[0]>=0 && columns[1]>=0)
        val chosen=columns.filter { it>=0 }
        require(chosen.distinct().size==chosen.size)
        return lines.drop(1).map { row ->
            fun get(i:Int)=row.getOrNull(columns[i]).orEmpty()
            fun amount(i:Int):Long {
                if(get(i).isEmpty()) return 0
                val s=get(i).filter { it in "0123456789.,-" }
                return requireNotNull(cents(s.replace(Regex("""[.,](?=\d{3}($|[.,]))"""),"")))
            }
            val balance=amount(3)
            require(get(0).isNotEmpty() && get(1).isNotEmpty())
            val d=requireNotNull(book.readDate(if(get(4).isEmpty() && balance==0L) today else get(4)))
            val r=Rental(get(0),get(1),get(2),rent=amount(5),owner=book.units.find { it.property==get(0) }?.owner ?: 100,start=d)
            when {
                balance>0 -> r.charge(Charge(d,"opening",balance))
                balance<0 -> r.pay(-balance,d,"opening")
                else -> r
            }
        }
    }
}
fun csvText(rows:List<List<String>>) = rows.joinToString("\r\n") { row ->
    row.joinToString(",") { cell ->
        val prefix=if((cell.firstOrNull() ?: ' ') in "=+-@\t\r" && cents(cell)==null) "'" else ""
        "\""+prefix+cell.replace("\"","\"\"")+"\""
    }
}
fun Book.csv() = csvText(buildList {
    add(listOf("property","unit","tenant","record","id","date","kind","amount","chargeId","currency","deductible","recurring","note","lease","safety","cycle","ownerPercent","series"))
    for(r in units) {
        val base=listOf(r.property,r.unit,r.tenant)
        add(base+listOf("unit",r.id,r.start,"rent",decimal(r.rent),"",currency,"","","",r.lease,r.safety,r.cycle,r.owner.toString()))
        for(c in r.charges) add(base+listOf("charge",c.id,c.date,c.kind,decimal(c.amountCents),"",currency))
        for(p in r.payments) {
            add(base+listOf("payment",p.id,p.date,p.method,decimal(p.amountCents),"",currency))
            for(x in p.allocations) add(base+listOf("allocation",p.id,p.date,p.method,decimal(x.amountCents),x.chargeId,currency))
            if(p.credit>0) add(base+listOf("credit",p.id,p.date,p.method,decimal(p.credit),"",currency))
        }
        for(e in expenses.filter { it.unitId==r.id }) add(base+listOf("expense",e.id,e.date,e.category,decimal(e.amountCents),"",currency,
            e.deductible.toString(),e.recurring.toString(),e.note,"","","","",e.series))
    }
})
fun Book.statement(r:Rental,t:(String)->String) = buildList<List<String>> {
    add(listOf(t("statement"),r.title,r.tenant))
    add(listOf(t("date"),t("charge"),t("amount"),t("due")))
    val labels=mutableMapOf<String,String>()
    r.charges.forEachIndexed { i,c ->
        val label="#"+(i+1)+" "+t(c.kind)
        labels[c.id]=label
        add(listOf(date(c.date),label,money(c.amountCents),money(r.remaining(c))))
    }
    add(listOf(t("date"),t("payment"),t("amount"),t("credit")))
    for(p in r.payments) {
        add(listOf(date(p.date),t(p.method),money(p.amountCents),money(p.credit)))
        for(x in p.allocations) add(listOf("→",labels.getValue(x.chargeId),money(x.amountCents)))
    }
    add(listOf(t("credit"),money(r.credit),t("balance"),money(r.balance)))
}
fun Book.annual(year:String,t:(String)->String,owners:Boolean) = buildList<List<String>> {
    add(listOf("IRS Schedule E",year,currency))
    for((property,group) in units.groupBy { it.property }.toSortedMap()) {
        val ids=group.map { it.id }.toSet()
        val share=group.first().owner
        val costs=expenses.filter { it.unitId in ids && it.date.startsWith(year) }
        val income=group.flatMap { it.payments }.filter { it.date.startsWith(year) && it.method!="opening" }.sumOf { it.amountCents }
        add(listOf(property,t("total"))+if(owners) listOf("$share%",(100-share).toString()+"%") else emptyList())
        fun line(key:String,value:Long) {
            val part=split(value,share)
            add(listOf(t(key),money(value))+if(owners) listOf(money(part),money(value-part)) else emptyList())
        }
        line("income",income)
        var net=income
        for(key in categories.dropLast(1)) {
            val value=costs.filter { it.deductible && (it.category==key || (key=="other" && it.category=="hoa")) }.sumOf { it.amountCents }
            line(key,value)
            net-=value
        }
        line("nonTax",costs.filterNot { it.deductible }.sumOf { it.amountCents })
        line("net",net)
        for(e in costs.sortedBy { it.date }) add(listOf(date(e.date),t(e.category),money(e.amountCents),
            if(e.deductible) e.note else t("nonTax")+" "+e.note))
    }
}
// Keep wrapping and pagination independent of the platform's font metrics and canvas.
internal fun layoutPdf(
    rows:List<List<String>>,
    fit:(String,Int,Float)->Int,
    startPage:(Int,String)->Unit,
    drawText:(String,Float,Float)->Unit,
    drawRule:(Float)->Unit
) {
    var count=0
    var y=612f
    for(row in rows) {
        val width=728f/row.size
        val lines=row.map { cell ->
            cell.split('\n').flatMap { part ->
                buildList {
                    var at=0
                    do {
                        val length=fit(part,at,width-10).coerceAtLeast(1)
                        val end=minOf(at+length,part.length)
                        add(part.substring(at,end))
                        at=end
                    } while(at<part.length)
                }
            }
        }
        repeat(lines.maxOf { it.size }) { i ->
            if(y>560) {
                count++
                startPage(count,"RentLedger   /   "+rows.first().first()+"     ·     "+count)
                y=74f
            }
            lines.forEachIndexed { j,col ->
                col.getOrNull(i)?.let { drawText(it,32+j*width,y) }
            }
            y+=16
        }
        y+=5
        drawRule(y-12)
    }
}

fun pdf(rows:List<List<String>>):ByteArray {
    val doc=PdfDocument()
    try {
        val ink=Paint(Paint.ANTI_ALIAS_FLAG).apply { color=0xff102f23.toInt(); textSize=11f }
        val heading=Paint(ink).apply { textSize=17f; isFakeBoldText=true }
        var page:PdfDocument.Page?=null
        try {
            layoutPdf(rows,
                fit={ text,at,width -> ink.breakText(text,at,text.length,true,width,null) },
                startPage={ number,title ->
                    page?.let(doc::finishPage)
                    page=null
                    page=doc.startPage(PdfDocument.PageInfo.Builder(792,612,number).create())
                    page!!.canvas.drawText(title,32f,41f,heading)
                },
                drawText={ text,x,y -> page!!.canvas.drawText(text,x,y,ink) },
                drawRule={ y ->
                    ink.alpha=40
                    page!!.canvas.drawLine(32f,y,760f,y,ink)
                    ink.alpha=255
                }
            )
        } finally { page?.let(doc::finishPage) }
        return ByteArrayOutputStream().also { doc.writeTo(it) }.toByteArray()
    } finally { doc.close() }
}
