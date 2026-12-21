package com.lauraco.rentledger

import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[34],manifest=Config.NONE)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PdfTest {
    @Test fun TC_RL_05_taxAndTenantPDFs() {
        val b=Book.sample("2026-12-20")
        val annual=b.annual("2026",{it},true)
        val statement=b.statement(b.units.first(),{it})
        for(rows in listOf(annual,statement)) {
            val bytes=pdf(rows)
            assertTrue(bytes.size>500)
            assertEquals("%PDF",bytes.take(4).toByteArray().decodeToString())
        }
    }
}
