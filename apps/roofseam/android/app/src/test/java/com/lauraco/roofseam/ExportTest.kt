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
        val bytes=document(q,true) { it }
        assertTrue(bytes.size>1000)
        val next=Job(metal=false,revisions=listOf(q)).quote()
        assertTrue(document(next,false,q) { it }.size>bytes.size)
        assertEquals("%PDF-",bytes.copyOfRange(0,5).decodeToString())
        assertTrue(bytes.takeLast(50).toByteArray().decodeToString().contains("%%EOF"))
    }
}
