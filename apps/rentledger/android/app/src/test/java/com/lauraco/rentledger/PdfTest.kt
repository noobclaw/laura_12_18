package com.lauraco.rentledger

import org.junit.Assert.*
import org.junit.Test

class PdfTest {
    @Test fun TC_RL_05_taxAndTenantPDFs() {
        val b=Book.sample("2026-12-20")
        val annual=b.annual("2026",{it},true)
        val statement=b.statement(b.units.first(),{it})
        for((rows,pages,marker) in listOf(Triple(annual,3,"Oak Condo"),Triple(statement,1,"balance"))) {
            val bytes=jvmPdf(rows)
            assertTrue(bytes.size>500)
            val pdf=bytes.toString(Charsets.ISO_8859_1)
            assertTrue(pdf.startsWith("%PDF-1.4\n"))
            assertTrue(pdf.endsWith("%%EOF\n"))
            assertEquals(pages,Regex("/Type /Page ").findAll(pdf).count())
            assertTrue(pdf.contains("/Count $pages "))
            for(i in 1..pages) {
                assertTrue(pdf.contains("RentLedger   /   ${rows.first().first()}     ·     $i"))
            }
            assertTrue(pdf.contains("(Maple Duplex"))
            assertTrue(pdf.contains("($marker) Tj"))
            val xref=pdf.substringAfterLast("startxref\n").substringBefore('\n').toInt()
            assertTrue(pdf.startsWith("xref\n",xref))
            val entries=pdf.substring(xref).substringBefore("trailer").trimEnd().lines().drop(3)
            assertEquals(3+pages*2,entries.size)
            entries.forEachIndexed { i,entry ->
                assertTrue(pdf.startsWith("${i+1} 0 obj\n",entry.take(10).toInt()))
            }
        }
    }

    @Test fun wrappedRowContinuesOnNextPage() {
        // 24 single-line rows fit. The last row's continuation starts page two.
        val rows=List(23) { listOf("row $it") }+listOf(listOf("x".repeat(53)+"tail\nend","once"))
        val pdf=jvmPdf(rows).toString(Charsets.ISO_8859_1)
        val pages=pdf.split("endstream")
        assertEquals(2,pages.size-1)
        assertTrue(pages[0].contains("(once) Tj"))
        assertFalse(pages[1].contains("(once) Tj"))
        assertTrue(pages[1].contains("(tail) Tj"))
        assertTrue(pages[1].contains("(end) Tj"))
    }
}
