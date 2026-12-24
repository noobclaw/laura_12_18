package com.lauraco.shiftstub

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import javax.xml.parsers.DocumentBuilderFactory

class EngineTest {
    private val la=ZoneId.of("America/Los_Angeles")
    private val sunday=LocalDate.of(2026,12,20)
    private val sample=Ledger.sample(sunday,la)

    // TC-SS-01
    @Test fun freeBoundaryAndHistory() {
        assertTrue(sample.copy(jobs=sample.jobs.take(1)).canAdd(false))
        assertFalse(sample.canAdd(false))
        assertTrue(sample.canAdd(true))
        val many=sample.copy(jobs=sample.jobs+Job(name="Third"))
        val punched=many.punchIn(many.jobs.last().id,1700000000)
        assertEquals(6,punched.punchOut(1700003600).entries().size)
        assertEquals(40.0,sample.entries().total().hours,0.0)
        assertEquals(1128.0,sample.entries().total().gross,0.01)
        assertEquals(924.96,sample.entries().total().net,0.01)
        assertTrue(sample.clearDemo().jobs.isEmpty())
    }
    // TC-SS-02
    @Test fun suspendedTimerAndIntegrity() {
        val b=sample.punchIn(sample.jobs.first().id,1700000000)
        val restored=Ledger.restore(b.backup())
        assertEquals(b,restored)
        assertEquals(510L,restored.elapsed(1700030600)/60)
        assertEquals(0L,restored.elapsed(1699999999))
        assertEquals(1700000000L,restored.punchOut(1700030600).shifts.last().start)
        val corrupt=b.backup().decodeToString().replace("\"sha256\":\"","\"sha256\":\"f")
        assertThrows(IllegalArgumentException::class.java) { Ledger.restore(corrupt.encodeToByteArray()) }
    }
    // TC-SS-03
    @Test fun allJobsRFC4180() {
        val list=List(8) { Job(name="Store, \"#$it\"",rate=20.0) }
        val b=Ledger(list,list.map { Shift(it.id,1700000000,1700003600,tips=2.0) })
        val csv=b.csv()
        val data=parseCSV(csv)
        assertEquals(10,data.size)
        assertEquals(list.last().name,data[8][0])
        assertEquals("8.00",data.last()[7])
        assertEquals("16.00",data.last()[6])
        assertEquals("176.00",data.last()[12])
        assertEquals("144.32",data.last()[14])
        assertTrue(data.all { it.size==20 })
        val imp=Importer(csv)
        assertEquals(8,imp.merge(Ledger(),imp.suggested).jobs.size)
    }
    // TC-SS-04
    @Test fun overnightFlatRateWeekendAndPeriods() {
        val friday=sunday.minusDays(2)
        val j=Job(name="Night",threshold=7.0,flat=40.0,night=2.5,weekend=4.0)
        val x=Shift(j.id,friday.at(1140,la),friday.plusDays(1).at(210,la),j.pause,10.0)
        val b=Ledger(listOf(j),listOf(x),la.id,6)
        val e=b.entries().single()
        assertEquals(Pay(7.0,1.0,5.0,3.5,10.0,244.5,200.49),e.pay)
        assertTrue(e.blocks.any { it.start==friday.plusDays(1).at(0,la) })
        assertEquals(Period(friday.minusDays(6),friday.plusDays(1)),b.period(friday))
        assertEquals(friday.withDayOfMonth(16),b.copy(cycle=2).period(friday).from)
        assertEquals(LocalDate.of(2027,1,1),b.copy(cycle=3).period(friday).until)
        val bi=b.copy(cycle=1).period(friday)
        assertEquals(bi.from.plusDays(14),bi.until)
        val dst=LocalDate.of(2026,3,7)
        val spring=x.copy(start=dst.at(1020,la),end=dst.plusDays(1).at(360,la),pause=0)
        assertEquals(12.0,b.copy(shifts=listOf(spring)).entries().single().pay.hours,0.0)
        val fall=LocalDate.of(2026,10,31)
        val repeated=x.copy(start=fall.at(1020,la),end=fall.plusDays(1).at(360,la),pause=0)
        val pay=b.copy(shifts=listOf(repeated)).entries().single().pay
        assertEquals(14.0,pay.hours,0.0)
        assertEquals(9.0,pay.night,0.0)
        val normal=x.copy(start=friday.at(1020,la),end=friday.plusDays(1).at(360,la),pause=0)
        assertEquals(13.0,b.copy(shifts=listOf(normal)).entries().single().pay.hours,0.0)
        val day=x.copy(start=friday.at(540,la),end=friday.at(660,la),pause=0,id=uid())
        assertEquals(3.0,b.copy(shifts=listOf(x,day)).entries().total().overtime,0.0)
    }
    // TC-SS-05
    @Test fun forecastAndMapping() {
        val imp=Importer("Project,Work date,In,Out,Break,Tip,Rate\r\nA,2026-12-18,19:00,03:30,30,5,24")
        val b=Ledger(zoneName=la.id).let { imp.merge(it,imp.suggested) }
        val x=b.shifts.single()
        val duplicate=b.duplicate(x).copy(planned=true)
        assertEquals(x.start+86400,duplicate.start)
        assertEquals(30,duplicate.pause)
        val next=b.copy(shifts=b.shifts+duplicate)
        assertEquals(197.0,next.entries().total().gross,0.0)
        assertEquals(394.0,next.entries(true).total().gross,0.0)
        assertEquals(1,imp.merge(b,imp.suggested).shifts.size)
    }
    @Test fun tenLocalesAndLivePrice() {
        val res=File("src/main/res")
        val dirs=res.listFiles()!!.filter { it.name.startsWith("values") }
        assertEquals(10,dirs.size)
        val doc=DocumentBuilderFactory.newInstance().newDocumentBuilder()
        val price=Regex("""[$€£¥]\s*\d|\d+[.,]\d{2}\s*(USD|EUR|GBP)""")
        dirs.forEach { dir->
            val xml=File(dir,"strings.xml")
            val nodes=doc.parse(xml).getElementsByTagName("string")
            val keys=(0 until nodes.length).map {
                val node=nodes.item(it)
                assertTrue(node.textContent.isNotBlank())
                node.attributes.getNamedItem("name").nodeValue
            }
            assertEquals(words.keys,keys.toSet())
            assertFalse(price.containsMatchIn(xml.readText()))
        }
        val sheet=File("src/main/java/com/lauraco/shiftstub/Sheets.kt").readText()
        assertTrue(sheet.contains("formattedPrice"))
        assertFalse(price.containsMatchIn(sheet))
    }
}
