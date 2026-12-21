package com.lauraco.shiftstub

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.util.Locale

// TC-SS-03 uses the device renderer's layout with a JVM-only PDF backend.
class PdfTest {
    private fun layout(count:Int):List<PdfPage> {
        val jobs=List(count) { Job(name="Site "+it) }
        val book=Ledger(jobs,jobs.map { Shift(it.id,1700000000,1700003600) },"UTC")
        return Display(book,"en") { it }.pdfLayout(book.entries(),"2026").toList()
    }

    // Test-only PDF 1.4 writer for the English fixture. Offsets and lengths are byte counts.
    private fun encode(pages:List<PdfPage>):ByteArray {
        val bytes=ByteArrayOutputStream()
        val offsets=mutableListOf<Int>()
        fun write(text:String) = bytes.write(text.toByteArray(Charsets.US_ASCII))
        fun beginObject() {
            offsets.add(bytes.size())
            write("${offsets.size} 0 obj\n")
        }

        write("%PDF-1.4\n")
        beginObject()
        write("<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")
        beginObject()
        val kids=pages.indices.joinToString(" ") { "${4+2*it} 0 R" }
        write("<< /Type /Pages /Count ${pages.size} /Kids [$kids] >>\nendobj\n")
        beginObject()
        write("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\nendobj\n")
        for(page in pages) {
            beginObject()
            write("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${PdfPage.WIDTH} ${PdfPage.HEIGHT}]\n")
            write("/Resources << /Font << /F1 3 0 R >> >> /Contents ${offsets.size+1} 0 R >>\nendobj\n")
            val content=buildString {
                for(label in page.labels) {
                    val text=label.value.replace("\\","\\\\").replace("(","\\(").replace(")","\\)")
                    append("BT /F1 ${label.size} Tf ${label.x} ${PdfPage.HEIGHT-label.y} Td ($text) Tj ET\n")
                }
            }.toByteArray(charset("windows-1252"))
            beginObject()
            write("<< /Length ${content.size} >>\nstream\n")
            bytes.write(content)
            write("\nendstream\nendobj\n")
        }
        val xref=bytes.size()
        write("xref\n0 ${offsets.size+1}\n0000000000 65535 f \n")
        offsets.forEach { write("%010d 00000 n \n".format(Locale.ROOT,it)) }
        write("trailer\n<< /Size ${offsets.size+1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n")
        return bytes.toByteArray()
    }

    @Test fun emptyAndFullPageBoundaries() {
        assertEquals(1,layout(0).size)
        assertEquals(1,layout(18).size)
        assertEquals(2,layout(19).size)
        assertEquals(2,layout(36).size)
    }

    @Test fun paginatedPdfBytes() {
        val pages=layout(40)
        val expected=(0 until 40).map { "Site $it" }.chunked(18)
        assertEquals(3,pages.size)
        pages.forEachIndexed { i,page->
            val jobs=page.labels.filter { it.value.startsWith("Site ") }
            assertEquals(expected[i],jobs.map { it.value })
            assertEquals(jobs.indices.map { 139+it*28 },jobs.map { it.y })
            assertTrue(jobs.last().y+11<PdfPage.SUMMARY_TOP)
            assertTrue(page.labels.any { it.value=="${i+1}/3" })
            assertTrue(page.labels.any { it.value.startsWith("hours 40.00 ") })
        }

        val bytes=encode(pages)
        assertTrue(bytes.size>1000)
        val pdf=String(bytes,Charsets.ISO_8859_1)
        assertTrue(pdf.startsWith("%PDF-1.4"))
        assertEquals(3,Regex("""/Type\s*/Page\b""").findAll(pdf).count())
        assertEquals(expected.flatten(),Regex("""Site \d+""").findAll(pdf).map { it.value }.toList())
        val xref=pdf.substringAfterLast("startxref\n").substringBefore('\n').toInt()
        assertTrue(pdf.startsWith("xref\n",xref))
        val entries=pdf.substring(xref).substringBefore("trailer").lines().drop(3).filter { it.isNotBlank() }
        assertEquals(3+2*pages.size,entries.size)
        entries.forEachIndexed { i,entry->
            assertTrue(pdf.startsWith("${i+1} 0 obj\n",entry.take(10).toInt()))
        }
    }
}
