package com.lauraco.vaulthome

import com.google.zxing.qrcode.decoder.Decoder
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.*
import org.junit.Test

class VaultTest {
    @Test fun TC_VH_01_freeGate() {
        val h=Home.demo().copy(items=List(30) { Item("bin1","Tool $it") })
        assertEquals(h,h.permitted(0,false))
        assertTrue(h.items.all { it.photo.isEmpty() })
        val full=h.copy(items=h.items+Item("bin1","Tool 31"))
        assertThrows(Limit::class.java) { full.permitted(30,false) }
        assertEquals(full,full.permitted(30,true))
        assertEquals(full,full.permitted(31,false))
        assertEquals(full,Backup.restore(Backup.export(full)))
    }
    @Test fun TC_VH_02_receiptOCRParser() {
        val r=ReceiptOCRParser.parse(ReceiptOCRParser.sample)
        assertEquals("Northstar Camera",r.merchant)
        assertEquals(124995L,parsePrice(r.amount))
        assertEquals("2026-03-17",r.date)
        assertEquals("XQ-3481-BC",r.serial)
        val b=ReceiptOCRParser.parse("Receipt\nStore: Oak Tools\n04/23/2025\nTotal: €89,50\nSerial Number: DR-008")
        assertEquals("Oak Tools",b.merchant)
        assertEquals(8950L,parsePrice(b.amount))
        assertEquals("04/23/2025",b.date)
        assertEquals("DR-008",b.serial)
        assertEquals("",ReceiptOCRParser.parse("Subtotal 55.28").amount)
    }
    @Test fun TC_VH_03_moveCurrencyAndQR() {
        val h=Home.demo()
        assertEquals(624000L,h.total)
        assertEquals(399000L,h.subtotal("room1"))
        assertEquals(225000L,h.subtotal("room2"))
        val other=h.move("bin1","room2")
        assertEquals(h.items,other.items)
        assertEquals(0L,other.subtotal("room1"))
        assertEquals(624000L,other.subtotal("room2"))
        assertTrue(h.copy(currency="EUR").money(h.total).contains("€"))
        assertNotEquals(h.money(h.total),h.copy(currency="JPY").money(h.total))
        for(code in listOf(h.boxes[0].code,Bin("room1","Custom").code,"a".repeat(78))) {
            assertEquals(code,Decoder().decode(QR.matrix(code)).text)
        }
        val keep=other.copy(items=h.items+Item("bin1","Personal")).clearDemo()
        assertEquals(1,keep.checked().items.size)
    }
    @Test fun TC_VH_04_backup() {
        val shared=PortableZIP.restore(File("../../portable.vhbackup").readBytes())
        assertEquals(86420L,shared.total)
        assertEquals("CAD",shared.currency)
        assertEquals("備品",shared.items.single().notes)
        val h=Home.demo { "SGVsbG8=" }
        val bytes=Backup.export(h)
        assertEquals(h,PortableZIP.restore(bytes))
        assertEquals(h,PortableZIP.restore(PortableZIP.export(h)))
        val tampered=bytes.decodeToString().replace("Garage","Office").toByteArray()
        assertThrows(IllegalArgumentException::class.java) { Backup.restore(tampered) }
    }
    @Test fun TC_VH_05_sortly() {
        val csv=CSV("Name,Folder/Room,Box/Bin,Qty,Price/Value,Serial,Warranty,Notes\r\n\"Drill, XL\",Garage,Tools,2,\"1,000.25\",DE-45,2029,\"One \"\"kit\"\"\r\nblue\"")
        assertEquals((0..7).toList(),csv.mapping.take(8))
        val home=csv.applying(Home(),"R","B")
        assertEquals(200050L,home.total)
        assertEquals(home.total,home.subtotal(home.rooms.first().id))
        assertEquals("One \"kit\"\r\nblue",home.items.first().notes)
        val back=CSV(CSV.export(home).decodeToString()).applying(Home(),"R","B")
        assertEquals(home.total,back.total)
        assertEquals("DE-45",back.items.first().serial)
        assertThrows(IllegalArgumentException::class.java) { CSV("Name\n\"unfinished") }
    }
    @Test fun tenLocalesAndNoPriceLiterals() {
        val src=File("src/main")
        val rx=Regex("""[$€£¥]\s*\d+(?:[.,]\d{1,2})?""")
        val locales=listOf("","-b+zh+Hant","-b+zh+Hans","-ja","-ko","-de","-fr","-es","-pt-rBR","-it")
        val sets=locales.map { suffix ->
            val file=File(src,"res/values$suffix/strings.xml")
            assertFalse(rx.containsMatchIn(file.readText()))
            val nodes=DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).getElementsByTagName("string")
            (0 until nodes.length).map {
                val node=nodes.item(it)
                assertTrue(node.textContent.isNotBlank())
                node.attributes.getNamedItem("name").nodeValue
            }.toSet()
        }
        assertEquals(10,sets.size)
        assertEquals(1,sets.distinct().size)
        assertEquals(words.keys,sets.first())
        val kotlin=File(src,"java/com/lauraco/vaulthome")
        assertTrue(File(kotlin,"Editor.kt").readText().contains(".formattedPrice"))
        kotlin.listFiles()!!.filter { it.extension=="kt" }.forEach {
            assertFalse(it.name,rx.containsMatchIn(it.readText()))
        }
    }
}
