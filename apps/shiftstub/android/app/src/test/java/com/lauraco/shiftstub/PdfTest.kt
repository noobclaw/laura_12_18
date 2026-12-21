package com.lauraco.shiftstub

import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

// TC-SS-03 exercises the production Android renderer without a device.
@RunWith(RobolectricTestRunner::class)
@Config(sdk=[34],manifest=Config.NONE)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PdfTest {
    @Test fun paginatedPdfBytes() {
        val jobs=List(40) { Job(name="Site "+it) }
        val b=Ledger(jobs,jobs.map { Shift(it.id,1700000000,1700003600) })
        val bytes=Display(b,"en") { it }.pdf(b.entries(),"2026")
        assertTrue(bytes.size>1000)
        val pdf=String(bytes,Charsets.ISO_8859_1)
        assertTrue(pdf.startsWith("%PDF-"))
        assertEquals(3,Regex("""/Type\s*/Page\b""").findAll(pdf).count())
    }
}
