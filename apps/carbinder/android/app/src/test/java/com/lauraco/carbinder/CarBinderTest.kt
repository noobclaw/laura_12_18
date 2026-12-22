package com.lauraco.carbinder

import java.util.TimeZone
import org.junit.Assert.*
import org.junit.Test

class CarBinderTest {
    // TC-CB-01
    @Test fun immutableDatesAndPortableArchive() {
        val bytes=requireNotNull(javaClass.getResourceAsStream("/portable.cbbackup")).use { it.readBytes() }
        val original=TimeZone.getDefault()
        try {
            for(zone in listOf("Pacific/Kiritimati","Pacific/Honolulu","America/Los_Angeles")) {
                TimeZone.setDefault(TimeZone.getTimeZone(zone))
                val book=Archive.decode(bytes)
                assertEquals("2024-02-29",book.cars.single().entries.single().date)
                assertEquals(book,Archive.decode(Archive.encode(book)))
            }
        } finally { TimeZone.setDefault(original) }
        bytes[70]=(bytes[70].toInt() xor 1).toByte()
        assertThrows(IllegalArgumentException::class.java) { Archive.decode(bytes) }
        val vehicle=Vehicle("Café 🚗",10.0).log(Entry("2024-02-29","整備","A, B",20.0,6.75,0.0,"YWJj"))
        val withPhoto=Book(listOf(vehicle))
        assertEquals(withPhoto,Archive.decode(Archive.encode(withPhoto)))
        assertTrue(validDate("1950-01-01"))
        listOf("1949-12-31","2021-02-29","2024-04-31","2025-13-01","2024-2-01").forEach { assertFalse(validDate(it)) }
        val batch=CSV.read("Date,Cost\n1900-01-01,12\n0001-01-01,8",null)
        assertTrue(batch.rows.all { it.broken })
        assertTrue(batch.repair("2025-01-01").rows.all { it.item.valid() })
    }
    // TC-CB-02
    @Test fun independentUnits() {
        assertEquals(45.4609,economy(300.0,30.0,0,2,1),1e-8)
        assertEquals(30.0,economy(300.0,10.0,0,0,0),1e-8)
        assertEquals(7.5,economy(400.0,30.0,1,2,2),1e-8)
        assertEquals(10.0,economy(200.0,20.0,1,2,3),1e-8)
        assertEquals(2.5,economy(10.0,25.0,2,2,0),1e-8)
        assertEquals("41.4",demoCar().average.fmt())
        assertEquals(450.0,demoCar().rules[0].due-48250,0.0)
        assertEquals(18,demoCar().rules[0].days())
    }
    // TC-CB-03
    @Test fun dualTriggers() {
        val r=Rule(0,100.0,"2025-02-01",50.0,1)
        assertEquals(2,r.state(101.0,"2024-10-01"))
        assertEquals(2,r.state(9.0,"2025-02-02"))
        assertEquals(1,r.state(96.0,"2024-10-01"))
        val a=Entry("2025-01-31","Oil","Auto",102.0,60.0,0.0)
        val v=Vehicle("Boat",90.0,d=2,rules=listOf(r)).log(a,0)
        assertEquals(152.0,v.rules.first().due,0.0)
        assertEquals("2025-02-28",v.rules.first().date)
        assertEquals(60.0,v.total,0.0)
    }
    // TC-CB-04
    @Test fun receiptAndPdf() {
        assertEquals(Receipt("Summit Auto","2025-04-27","86.50","47182"),parseReceipt(sample))
        val a=Entry("2024-02-29","Oil","Summit",110.0,25.0,0.0,"YWJj")
        val v=Vehicle("Test",10.0).log(a)
        assertEquals(.25,v.per,1e-10)
        val pages=Pages.layout(v.copy(entries=List(70) { a.copy(id=uid()) })) { it }
        assertTrue(pages.size>3)
        assertTrue(pages.flatten().any { it.contains("#70") })
        val bytes=Pages.bytes(pages)
        assertTrue(bytes.isNotEmpty())
        assertTrue(String(bytes).startsWith("%PDF-1.4"))
        assertArrayEquals(bytes,Pages.bytes(pages))
        val offset=String(bytes).substringAfterLast("startxref\n").substringBefore("\n").toInt()
        assertTrue(String(bytes).substring(offset).startsWith("xref\n"))
    }
    // TC-CB-05
    @Test fun migrationAndQuota() {
        val f=CSV.read("Fuelup Date,Odometer,Gallons,Price per Gallon\n05/01/2024,900,10,3.5",null)
        assertEquals("Fuelly",f.source)
        assertEquals(35.0,f.rows.single().item.cost,0.0)
        val v=CSV.read("Vehicle,Service Date,Service Type,Shop,Cost\nA,1-1-1900,Oil,\"A, B\",55",null)
        assertEquals("Vehicle Maintenance Tracker",v.source)
        assertTrue(v.rows.single().broken)
        val book=v.repair("2024-01-01").merge(Book(emptyList()))
        assertEquals("A, B",CSV.read(CSV.export(book),null).rows.single().item.shop)
        assertTrue(allowed(false,1,20))
        assertFalse(allowed(false,2))
        assertFalse(allowed(false,1,21))
        assertFalse(allowed(false,1,2,2))
        assertTrue(allowed(true,5,200,4))
        val bulk=Book(listOf(demoCar(),demoCar().copy(name="B"),demoCar().copy(name="C")))
        assertEquals(27,CSV.read(CSV.export(bulk),null).rows.size)
    }
}
