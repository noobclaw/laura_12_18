package com.lauraco.rentledger

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

class LedgerTest {
    private val sample=Book.sample("2026-12-20")
    private val source=File("src/main/java/com/lauraco/rentledger")
    @Test fun TC_RL_01_freeGateAndCSV() {
        assertTrue(Book().canAdd(2,false))
        assertFalse(sample.canAdd(1,false))
        assertTrue(sample.canAdd(100,true))
        assertTrue(sample.csv().contains("allocation"))
        assertTrue(sample.csv().contains("expense"))
        assertTrue(sample.csv().contains("250.00"))
    }
    @Test fun TC_RL_02_allocationsAndRecurring() {
        assertEquals(listOf(-25000L,8500L),sample.units.map {it.balance})
        assertEquals(listOf("prepaid","partial"),sample.units.map {it.status("2026-12-20")})
        assertEquals(324000L,sample.totals("2026-12").flow)
        assertEquals(468000L,sample.totals("2026-12").noi)
        assertEquals(434000L,sample.totals("2026-11").noi)
        val c=Charge("2026-12-01","rent",200)
        val d=Charge("2026-12-05","water",125)
        var r=Rental("A","1","B").charge(c)
        assertEquals("overdue",r.status("2026-12-02"))
        r=r.charge(d).pay(40,d.date,"cash",d.id)
        assertEquals(200L,r.remaining(c))
        assertEquals(85L,r.remaining(d))
        r=r.pay(335,d.date,"bank")
        assertEquals(50L,r.credit)
        r=r.charge(Charge("2027-01-01","rent",50))
        assertEquals(0L,r.credit)
        assertEquals(0L,r.balance)
        assertEquals(50L,r.through("2027-01-01").credit)
        assertEquals("2024-03-05",nextRent("2024-02-20","fortnightly"))
        assertEquals("2024-02-29",nextRent("2024-01-31","monthly"))
        assertEquals(61L,split(101,60))
        assertEquals(-51L,split(-101,50))
        assertEquals(32,sample.post("2027-01-01").post("2027-01-01").expenses.size)
        assertTrue(sample.annual("2026",{it},true).contains(listOf("Maple Duplex","total","60%","40%")))
    }
    @Test fun TC_RL_03_offline() {
        val manifest=File("src/main/AndroidManifest.xml").readText()
        assertTrue(manifest.contains("com.android.vending.BILLING"))
        assertFalse(manifest.contains("INTERNET") || manifest.contains("ACCESS_NETWORK_STATE") || manifest.contains("USE_BIOMETRIC"))
        assertTrue(File("src/main/res/values/strings.xml").readText().contains("100% Offline"))
        assertTrue(source.resolve("MainActivity.kt").readText().contains("t(\"offline\")"))
        assertTrue(File("src/permissions.xml").readText().contains("tools:node=\"remove\""))
    }
    @Test fun TC_RL_04_restoreAndOpening() {
        val shared=Book.restore(File("../../example.rlbackup").readBytes())
        assertEquals(8500L,shared.units.single().balance)
        assertEquals("AUD",shared.currency)
        val bytes=sample.backup()
        assertEquals(sample,Book.restore(bytes))
        val bad=bytes.decodeToString().replace("\"sha256\":\"","\"sha256\":\"0").encodeToByteArray()
        assertThrows(IllegalArgumentException::class.java) {Book.restore(bad)}
        val csv="Property Name,Unit Number,Tenant Name,Opening Balance,As Of,Monthly Rent\r\n\"Maple, West\",A,Riley,85.00,2026-10-02,2100\r\nOak,B,Sam,-250,2026-11-01,1000"
        val rows=LegacyCSV.read(csv,Book())
        assertEquals("Maple, West",rows[0].property)
        assertEquals("2026-10-02",rows[0].charges.first().date)
        assertEquals(8500L,rows[0].balance)
        assertEquals(25000L,rows[1].credit)
        assertEquals(0L,Book(units=rows).totals("2026").income)
        val mapped=LegacyCSV.read("Flat,Building,Debt,Day\n12,Pine,85,1/2/2026",Book(),listOf(1,0,-1,2,3,-1))
        assertEquals("2026-01-02",mapped.first().charges.first().date)
        assertThrows(IllegalArgumentException::class.java) { LegacyCSV.read("property,unit,balance\nA,B,20",Book()) }
    }
    @Test fun TC_RL_05_formatsAndOCR() {
        val b=sample.copy(format="DD/MM/YYYY",currency="GBP")
        assertEquals("20/12/2026",b.date("2026-12-20"))
        assertEquals("£2,345.67",b.money(234567))
        assertEquals(123450L,ExpenseReceiptParser.parse("Tax 9.50\nTOTAL $1,234.50"))
        assertEquals(3215L,ExpenseReceiptParser.parse("Gesamt 32,15"))
        assertNull(ExpenseReceiptParser.parse("Subtotal 12.50"))
    }
    @Test fun localeParityAndNoPrice() {
        val files=File("src/main/res").walkTopDown().filter { it.name=="strings.xml" }.toList()
        assertEquals(10,files.size)
        val price=Regex("""[$€£¥]\s*\d+[.,]\d{2}""")
        val sets=files.map { f ->
            val nodes=DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(f).getElementsByTagName("string")
            assertTrue(nodes.length>=100)
            (0 until nodes.length).map {
                val node=nodes.item(it)
                assertFalse(node.textContent.isBlank() || price.containsMatchIn(node.textContent))
                node.attributes.getNamedItem("name").nodeValue
            }.toSet()
        }
        assertEquals(1,sets.distinct().size)
        val code=source.resolve("Pages.kt").readText()
        assertTrue(code.contains("formattedPrice"))
        assertFalse(price.containsMatchIn(code))
    }
}
