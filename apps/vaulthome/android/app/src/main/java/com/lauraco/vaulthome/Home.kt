package com.lauraco.vaulthome

import java.security.MessageDigest
import java.text.NumberFormat
import java.util.*
import kotlinx.serialization.*
import kotlinx.serialization.json.Json

val currencies = listOf("USD","EUR","GBP","CAD","AUD","JPY","CNY")
class Limit : Exception()
fun newId() = UUID.randomUUID().toString()

@Serializable data class Room(val name:String, val id:String=newId())
@Serializable data class Bin(val room:String, val name:String, val id:String=newId()) {
    val code get() = "VaultHome:" + id
}
@Serializable data class Item(
    val box:String, val name:String, val id:String=newId(),
    val cents:Long=0, val qty:Int=1, val serial:String="", val purchase:String="",
    val warranty:String="", val notes:String="", val photo:String="", val merchant:String=""
) {
    val value get() = cents * qty
    val price get() = cents.toBigDecimal().movePointLeft(2).stripTrailingZeros().toPlainString()
    fun matches(q:String) = listOf(name,serial,purchase,warranty,notes,merchant).any { it.contains(q,true) }
}

fun parsePrice(input:String):Long {
    if(input.isBlank()) return 0
    var s = input.trim().replace(Regex("""^(?:[A-Za-z]{3}|[$€£¥])\s*"""),"")
    if(s.matches(Regex("""[0-9]+,[0-9]{1,2}"""))) s=s.replace(',','.')
    require(s.matches(Regex("""[0-9]+(?:,[0-9]{3})*(?:\.[0-9]{1,2})?""")))
    return s.replace(",","").toBigDecimal().movePointRight(2).longValueExact().also { require(it <= 999999999900L) }
}

@Serializable data class Home(
    val rooms:List<Room> = emptyList(), val boxes:List<Bin> = emptyList(),
    val items:List<Item> = emptyList(), val currency:String="USD"
) {
    companion object {
        fun demo(photo:(String)->String = {""}) = Home(
            listOf(Room("Living Room","room1"),Room("Garage","room2")),
            listOf(Bin("room1","Electronics Bin #1","bin1"),Bin("room2","Power Tools Tote","bin2")),
            listOf(
                Item(id="demo-0", box="bin1", name="Sony α7 IV", cents=250000, serial="ILCE7M4-836201", purchase="2025-03-15", warranty="2027-03-15", notes="Mirrorless camera", photo=photo("camera")),
                Item(id="demo-1", box="bin1", name="AirPods Max", cents=54000, serial="H0YQ82KWP3", purchase="2025-09-07", warranty="2026-09-07", notes="Headphones", photo=photo("headset")),
                Item(id="demo-2", box="bin1", name="MacBook Air 13″", cents=95000, serial="C02X8MKQ7J", purchase="2025-12-10", warranty="2028-12-10", notes="Laptop", photo=photo("laptop")),
                Item(id="demo-3", box="bin2", name="DeWalt DWS780", cents=65000, serial="DW780-98752", purchase="2024-06-21", warranty="2027-06-21", notes="12″ sliding miter saw", photo=""),
                Item(id="demo-4", box="bin2", name="Milwaukee M18 Fuel", cents=90000, serial="M18-655447", purchase="2025-01-04", warranty="2030-01-04", notes="Hammer drill and impact kit", photo=""),
                Item(id="demo-5", box="bin2", name="Makita XGT", cents=70000, serial="GT001-48211", purchase="2026-02-18", warranty="2029-02-18", notes="Cordless circular saw kit", photo="")
            )
        )
    }
    fun clearDemo():Home {
        val keep = items.filterNot { it.id.startsWith("demo-") }
        val bins = boxes.filter { b -> b.id !in setOf("bin1","bin2") || keep.any { it.box==b.id } }
        return copy(items=keep,boxes=bins,rooms=rooms.filter { r ->
            r.id !in setOf("room1","room2") || bins.any { it.room==r.id }
        })
    }
    val total get() = items.sumOf { it.value }
    fun subtotal(room:String):Long {
        val ids = boxes.filter { it.room==room }.map { it.id }.toSet()
        return items.filter { it.box in ids }.sumOf { it.value }
    }
    fun money(amount:Long):String = NumberFormat.getCurrencyInstance(Locale.US).apply {
        currency = Currency.getInstance(this@Home.currency)
        minimumFractionDigits = if(amount % 100L==0L) 0 else 2
        maximumFractionDigits = 2
    }.format(amount.toBigDecimal().movePointLeft(2))

    // Items inherit their location from one immutable bin record.
    fun move(box:String,room:String):Home {
        require(rooms.any { it.id==room })
        return copy(boxes=boxes.map { if(it.id==box) it.copy(room=room) else it })
    }
    fun checked():Home {
        val r = rooms.map { it.id }.toSet()
        val b = boxes.map { it.id }.toSet()
        require(currency in currencies && r.size==rooms.size && b.size==boxes.size)
        require(items.map { it.id }.toSet().size==items.size)
        require(rooms.all { it.name.isNotEmpty() && it.id.isNotEmpty() })
        require(boxes.all { it.room in r && it.name.isNotEmpty() && it.id.toByteArray().size in 1..64 })
        var sum = 0L
        items.forEach {
            require(it.box in b && it.name.isNotEmpty() && it.id.isNotEmpty())
            require(it.qty in 1..999999 && it.cents in 0..999999999900L)
            if(it.photo.isNotEmpty()) Base64.getDecoder().decode(it.photo)
            sum = Math.addExact(sum,it.value)
        }
        return this
    }
    fun permitted(from:Int,pro:Boolean):Home {
        if(!pro && items.size>maxOf(30,from)) throw Limit()
        return checked()
    }
}

@Serializable data class BackupManifest(val version:Int,val sha256:String)
@Serializable data class Backup(val manifest:BackupManifest,val inventory:String) {
    companion object {
        val json = Json { encodeDefaults=true }
        private fun digest(text:String) = MessageDigest.getInstance("SHA-256")
            .digest(text.toByteArray()).joinToString("") { "%02x".format(Locale.US,it) }
        fun export(home:Home):ByteArray {
            val payload = json.encodeToString(home.checked())
            return json.encodeToString(Backup(BackupManifest(1,digest(payload)),payload)).toByteArray()
        }
        fun restore(bytes:ByteArray):Home {
            val archive = json.decodeFromString<Backup>(bytes.decodeToString(throwOnInvalidSequence=true))
            require(archive.manifest.version==1 && archive.manifest.sha256==digest(archive.inventory))
            return json.decodeFromString<Home>(archive.inventory).checked()
        }
    }
}
