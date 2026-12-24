package com.lauraco.rentledger

// Test-only PDF 1.4 canvas for the English fixtures. Courier advances 0.6 em.
internal fun jvmPdf(rows:List<List<String>>):ByteArray {
    val streams=mutableListOf<StringBuilder>()
    fun text(value:String,x:Float,y:Float,size:Int) {
        val literal=value.replace("→","->").replace('−','-')
            .replace("\\","\\\\").replace("(","\\(").replace(")","\\)")
        streams.last().append("BT /F1 $size Tf $x ${612-y} Td ($literal) Tj ET\n")
    }
    layoutPdf(rows,
        fit={ _,_,width -> (width/(11*0.6f)).toInt() },
        startPage={ _,title ->
            streams.add(StringBuilder())
            text(title,32f,41f,17)
        },
        drawText={ value,x,y -> text(value,x,y,11) },
        drawRule={ y -> streams.last().append("32 ${612-y} m 760 ${612-y} l S\n") }
    )

    // Single-byte encoding keeps stream lengths and cross-reference offsets in bytes.
    val pdf=StringBuilder("%PDF-1.4\n%âãÏÓ\n")
    val offsets=mutableListOf<Int>()
    fun obj(body:String) {
        offsets.add(pdf.length)
        pdf.append("${offsets.size} 0 obj\n$body\nendobj\n")
    }
    val kids=streams.indices.joinToString(" ") { "${4+2*it} 0 R" }
    obj("<< /Type /Catalog /Pages 2 0 R >>")
    obj("<< /Type /Pages /Count ${streams.size} /Kids [$kids] /MediaBox [0 0 792 612] "+
        "/Resources << /Font << /F1 3 0 R >> >> >>")
    obj("<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>")
    streams.forEachIndexed { i,stream ->
        obj("<< /Type /Page /Parent 2 0 R /Contents ${5+2*i} 0 R >>")
        obj("<< /Length ${stream.length} >>\nstream\n$stream\nendstream")
    }
    val xref=pdf.length
    val size=offsets.size+1
    pdf.append("xref\n0 $size\n0000000000 65535 f \n")
    for(offset in offsets) pdf.append(offset.toString().padStart(10,'0')).append(" 00000 n \n")
    pdf.append("trailer\n<< /Size $size /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n")
    return pdf.toString().toByteArray(Charsets.ISO_8859_1)
}
