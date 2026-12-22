package com.lauraco.carbinder

import java.util.Locale

object Pages {
    fun layout(v:Vehicle,t:(String)->String):List<List<String>> {
        val d=distances[v.d]
        val c=currencies[v.c]
        val summary=mutableListOf(t("binder"),v.name,t("v"+v.kind)+"   VIN "+v.vin,
            v.meter.reading()+" "+d,t("total")+"   "+v.total.fmt(2)+" "+c,
            t("cost")+" / "+d+"   "+v.per.fmt(3)+" "+c,"",t("health"))
        v.rules.forEach {
            summary+=listOf(t("s"+it.kind),t("st"+it.state(v.meter)),it.due.reading()+" "+d,it.date).joinToString("   |   ")
        }
        val list=v.entries.sortedBy { it.date }
        val ledger=mutableListOf(t("ledger"))
        val index=mutableListOf(t("index_receipts"))
        for(a in list) {
            val amount=if(a.fuel>0) "   "+a.fuel.fmt(2)+" "+volumes[v.u] else ""
            val number=if(a.photo.isEmpty()) "" else "#"+index.size
            ledger+=a.date+"    "+a.title+"    "+a.shop+"    "+number
            ledger+="    "+a.meter.reading()+" "+d+amount+"    "+a.cost.fmt(2)+" "+c
            if(number.isNotEmpty()) index+=number+"    "+a.date+"    "+a.shop+"    "+a.title
        }
        fun split(rows:List<String>)=rows.flatMap { row ->
            if(row.isEmpty()) listOf("") else row.replace('\n',' ').chunked(45)
        }.chunked(27)
        return split(summary)+split(ledger+""+index)
    }

    // Portable ASCII proof for JVM rendering tests. Device rendering uses native Unicode fonts.
    fun bytes(pages:List<List<String>>):ByteArray {
        val objects=mutableListOf("<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Count "+pages.size+" /Kids ["+pages.indices.joinToString(" ") { "${4+it*2} 0 R" }+"] >>",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
        pages.forEachIndexed { i,rows ->
            val stream=buildString {
                append("BT /F1 11 Tf 40 760 Td 24 TL\n")
                rows.forEach { row ->
                    val clean=row.map { if(it.code in 32..126) it else '?' }.joinToString("")
                        .replace("\\","\\\\").replace("(","\\(").replace(")","\\)")
                    append("($clean) Tj T*\n")
                }
                append("ET\n")
            }
            objects+="<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents "+(5+i*2)+" 0 R >>"
            objects+="<< /Length "+stream.length+" >>\nstream\n"+stream+"endstream"
        }
        val out=StringBuilder("%PDF-1.4\n")
        val offsets=objects.mapIndexed { i,obj ->
            val offset=out.length
            out.append(i+1).append(" 0 obj\n$obj\nendobj\n")
            offset
        }
        val start=out.length
        out.append("xref\n0 ").append(objects.size+1).append("\n0000000000 65535 f \n")
        offsets.forEach { out.append(String.format(Locale.ROOT,"%010d 00000 n \n",it)) }
        out.append("trailer\n<< /Root 1 0 R /Size ").append(objects.size+1).append(" >>\nstartxref\n$start\n%%EOF\n")
        return out.toString().toByteArray()
    }
}
