package com.lauraco.vaulthome

import com.google.zxing.qrcode.decoder.Decoder
import org.junit.Assert.*
import org.junit.Test

class ReportTest {
    private fun pages(home:Home, labels:Boolean) = buildList<ReportPage> {
        layoutReport(home,labels,{ it }) { add(it) }
    }

    private fun checkPdf(pages:List<ReportPage>, expected:Int):String {
        assertEquals((1..expected).toList(),pages.map { it.number })
        val bytes = JvmReportPdf.render(pages)
        assertTrue(bytes.size>100)
        val pdf = bytes.toString(Charsets.ISO_8859_1)
        assertTrue(pdf.startsWith("%PDF-1.4\n"))
        assertTrue(pdf.endsWith("%%EOF\n"))
        assertTrue(pdf.contains("/Type /Pages /Count $expected "))
        assertEquals(expected,Regex("(?m)^<< /Type /Page ").findAll(pdf).count())
        val xref = pdf.substringAfterLast("startxref\n").substringBefore('\n').toInt()
        assertTrue(pdf.startsWith("xref\n",xref))
        return pdf
    }

    @Test fun TC_VH_05_claimPdfBytesAndTotals() {
        val home=CSV("Name,Room,Bin,Value,Serial\n"+(1..41).joinToString("\n") { "Saw,Garage,Tools,21.75,ABC-$it" })
            .applying(Home(),"R","B")
        assertEquals(89175L,home.total)
        assertEquals(89175L,home.subtotal(home.rooms.single().id))

        val binder = pages(home,labels=false)
        val pdf = checkPdf(binder,4)
        val serials = binder.drop(1).map { page ->
            page.lines.map { it.text }.filter { it.startsWith("ABC-") }
        }
        assertEquals(listOf(16,16,9),serials.map { it.size })
        assertEquals((1..41).map { "ABC-$it" },serials.flatten())
        val amount = home.money(89175L)
        assertEquals(2,pdf.lines().count { it.contains("($amount) Tj") })

        val labels = pages(home,labels=true)
        assertTrue(checkPdf(labels,1).contains("(Tools) Tj"))
        val matrix = labels.single().labels.single().matrix
        assertEquals(home.boxes.single().code,Decoder().decode(matrix).text)
    }

    @Test fun binderShowsEachRoomSubtotal() {
        val home = Home.demo()
        val summary = pages(home,labels=false).first()
        fun subtotal(room:String):String {
            val y = summary.lines.single { it.text==room }.y
            return summary.lines.single { it.y==y && it.text!=room }.text
        }
        assertEquals(home.money(399000L),subtotal("Living Room"))
        assertEquals(home.money(225000L),subtotal("Garage"))
    }
}
