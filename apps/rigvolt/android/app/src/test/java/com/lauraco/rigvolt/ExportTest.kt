package com.lauraco.rigvolt

import android.app.Activity
import java.io.ByteArrayOutputStream
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[34])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ExportTest {
    @Test fun paginatedReportAndCard() {
        val activity=Robolectric.buildActivity(Activity::class.java).setup()
        val s=Store(activity.get())
        try {
            val r=Rig(schedule=List(50){Run()})
            val lines=s.report(r)
            assertTrue(lines.size>96)
            assertTrue(lines.any { it.contains("× 50") })
            val out=ByteArrayOutputStream()
            wiringPDF(lines,r.voltage,out)
            val data=out.toByteArray()
            assertEquals("%PDF-",data.decodeToString(0,5))
            assertTrue(data.decodeToString().contains("%%EOF"))
            val image=specCard(s)
            assertEquals(1080,image.width)
            assertEquals(1350,image.height)
        } finally { s.close(); activity.pause().stop().destroy() }
    }
}
