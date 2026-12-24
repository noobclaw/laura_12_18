package com.lauraco.rigvolt

import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.junit.Assert.*
import org.junit.Test

class WiringPdfTest {
    // Exercise PdfDocument JNI on Android, including the final partial page.
    @Test fun writesReadableMultipagePdf() {
        val cache=InstrumentationRegistry.getInstrumentation().targetContext.cacheDir
        val file=File.createTempFile("wiring", ".pdf", cache)
        try {
            file.outputStream().use { wiringPDF(List(97) { "Run ${it+1}" },12.0,it) }
            assertTrue(file.length()>0)
            PdfRenderer(ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY)).use {
                assertEquals(4,it.pageCount)
            }
        } finally { file.delete() }
    }
}
