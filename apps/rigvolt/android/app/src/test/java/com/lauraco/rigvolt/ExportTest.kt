package com.lauraco.rigvolt

import android.app.Activity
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
    private fun withStore(test: (Store) -> Unit) {
        val activity=Robolectric.buildActivity(Activity::class.java).setup()
        val s=Store(activity.get())
        try { test(s) } finally { s.close(); activity.pause().stop().destroy() }
    }

    @Test fun paginatedReport() = withStore { s ->
        val lines=s.report(Rig(schedule=List(50){Run()}))
        assertTrue(lines.size>96)
        assertTrue(lines.any { it.endsWith("× 50") })
        val pages=reportPages(lines)
        assertTrue(pages.size>1)
        assertEquals((lines.size+31)/32,pages.size)
        assertTrue(pages.all { it.size in 1..32 })
        assertEquals(lines,pages.flatten())
    }

    @Test fun specCardDimensions() = withStore { s ->
        val image=specCard(s)
        try {
            assertEquals(1080,image.width)
            assertEquals(1350,image.height)
        } finally { image.recycle() }
    }
}
