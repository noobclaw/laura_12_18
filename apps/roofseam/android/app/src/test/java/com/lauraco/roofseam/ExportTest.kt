package com.lauraco.roofseam

import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[34])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ExportTest {
    @Test fun cardAndFlattenedQuote() {
        val q=Job().quote()
        val card=render(q,false,{ it },false)
        assertEquals(1080,card.width)
        assertEquals(1350,card.height)

        // Exercise the pages consumed by PdfDocument without invoking its native JNI on the JVM.
        val first=quotePages(q,true) { it }.single()
        assertEquals("Rev 1",first.heading)
        assertEquals(q.keys,first.lines.map { it.label })
        assertTrue(first.lines.contains(QuoteLine("steel24","19.4 m","\$286.35")))
        assertEquals(usd(q.total),first.total)

        val next=Job(metal=false,revisions=listOf(q)).quote()
        val pages=quotePages(next,false,q) { it }
        assertEquals(2,pages.size)
        val (quote,diff)=pages
        assertEquals("Rev 2",quote.heading)
        assertTrue(quote.lines.contains(QuoteLine("shingles","1 sq","\$120.00")))
        assertEquals("Rev 1 -> Rev 2",diff.heading)
        assertEquals("diff · USD",diff.totalLabel)
        assertEquals(usd(next.total-q.total),diff.total)
        assertTrue(diff.lines.contains(QuoteLine("steel24","-63.63 ft","\$-286.35")))
        assertTrue(diff.lines.contains(QuoteLine("shingles","1 sq","\$120.00")))
        assertFalse(diff.lines.any { it.label=="area" })
    }
}
