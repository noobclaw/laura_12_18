package com.lauraco.vaulthome

import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.File
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[34], manifest=Config.NONE)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ReportTest {
    @Test fun TC_VH_05_claimPdfBytesAndTotals() {
        val home=CSV("Name,Room,Bin,Value,Serial\n"+(1..41).joinToString("\n") { "Saw,Garage,Tools,21.75,ABC-$it" })
            .applying(Home(),"R","B")
        assertEquals(89175L,home.total)
        assertEquals(home.total,home.subtotal(home.rooms.first().id))
        for(labels in listOf(false,true)) {
            val bytes=Reports.pdf(home,labels) { it }
            assertTrue(bytes.size>100)
            assertEquals("%PDF",bytes.copyOfRange(0,4).decodeToString())
            val file=File.createTempFile("vault",".pdf")
            try {
                file.writeBytes(bytes)
                val fd=ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY)
                val renderer=PdfRenderer(fd)
                try { assertEquals(if(labels) 1 else 4,renderer.pageCount) }
                finally { renderer.close() }
            } finally { file.delete() }
        }
    }
}
