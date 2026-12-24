package com.lauraco.ductspec

import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File

@RunWith(AndroidJUnit4::class)
class PdfTest {
    @Test fun paginatedPdf() {
        val dir = InstrumentationRegistry.getInstrumentation().targetContext.cacheDir
        val file=File.createTempFile("ductspec",".pdf",dir)
        try {
            file.outputStream().use { writePdf(List(60) { "DuctSpec SH 12.0 °F" },it) }
            assertTrue(file.readBytes().take(5).toByteArray().decodeToString()=="%PDF-")
            PdfRenderer(ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY)).use {
                assertEquals(3,it.pageCount)
            }
        } finally { file.delete() }
    }
}
