package com.lauraco.vaulthome

import java.io.ByteArrayOutputStream

/** Test renderer for the Latin-1 fixtures. Android handles font shaping and fitting on device. */
internal object JvmReportPdf {
    private fun content(page:ReportPage) = buildString {
        for(label in page.labels) {
            // Match the Android bitmap's four-module quiet zone on each side.
            val scale = label.qrSize/(QR.size+8)
            val left = label.qrLeft+4*scale
            val top = ReportPage.HEIGHT-label.qrTop-4*scale
            label.matrix.forEachIndexed { y,row ->
                row.forEachIndexed { x,on ->
                    if(on) appendLine("${left+x*scale} ${top-(y+1)*scale} $scale $scale re f")
                }
            }
        }
        for(line in page.lines) {
            val text = line.text.replace("\\","\\\\").replace("(","\\(").replace(")","\\)")
                .replace('\n',' ').replace('\r',' ')
            val baseline = ReportPage.HEIGHT-line.y-line.size
            appendLine("BT /F1 ${line.size} Tf ${line.x} $baseline Td ($text) Tj ET")
        }
    }

    fun render(pages:List<ReportPage>):ByteArray {
        val out = ByteArrayOutputStream()
        val offsets = mutableListOf<Int>()
        fun write(s:String) = out.write(s.toByteArray(Charsets.ISO_8859_1))
        fun obj(body:String) {
            offsets.add(out.size())
            write("${offsets.size} 0 obj\n$body\nendobj\n")
        }

        write("%PDF-1.4\n")
        obj("<< /Type /Catalog /Pages 2 0 R >>")
        // After catalog, page tree and font, each page has one page object and one stream.
        val kids = pages.indices.joinToString(" ") { "${4+2*it} 0 R" }
        obj("<< /Type /Pages /Count ${pages.size} /Kids [$kids] " +
            "/MediaBox [0 0 ${ReportPage.WIDTH} ${ReportPage.HEIGHT}] /Resources << /Font << /F1 3 0 R >> >> >>")
        obj("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>")
        for(page in pages) {
            val stream = content(page)
            val length = stream.toByteArray(Charsets.ISO_8859_1).size
            obj("<< /Type /Page /Parent 2 0 R /Contents ${offsets.size+2} 0 R >>")
            obj("<< /Length $length >>\nstream\n$stream\nendstream")
        }
        val xref = out.size()
        val size = offsets.size+1
        write("xref\n0 $size\n0000000000 65535 f \n")
        for(offset in offsets) write("${offset.toString().padStart(10,'0')} 00000 n \n")
        write("trailer\n<< /Size $size /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n")
        return out.toByteArray()
    }
}
