package com.lauraco.vaulthome

data class Receipt(val merchant:String,val amount:String,val date:String,val serial:String)
object ReceiptOCRParser {
    const val sample = """
Northstar Camera
2026-03-17
S/N: XQ-3481-BC
Subtotal 1150.00
Grand Total USD 1,249.95
"""
    fun parse(text:String):Receipt {
        fun capture(pattern:String) = Regex(pattern).find(text)?.groupValues?.get(1)?.trim().orEmpty()
        return Receipt(
            capture("""(?im)^\s*(?:merchant|store|vendor)\s*[:#-]\s*([^\r\n]+)""").ifEmpty { text.lineSequence().map { it.trim() }.firstOrNull { it.isNotEmpty() }.orEmpty() },
            capture("""(?im)^\s*(?:grand\s+total|total(?:\s+due)?|amount\s*(?:paid|due)?|balance\s+due)\b[^\d\r\n]*([0-9]+(?:,[0-9]{3})*(?:[.,][0-9]{1,2})?)"""),
            capture("""(?i)\b([0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}|[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4})\b"""),
            capture("""(?i)\b(?:serial(?:[ \t]*(?:number|no\.?))?|s/?n)\b[ \t.:#-]*([A-Z0-9][A-Z0-9_./-]{2,})""")
        )
    }
}

class CSV(text:String) {
    companion object {
        val fields = listOf("name","room","box","qty","price","serial","warranty","notes","purchase","merchant")
        val aliases = listOf("name|item|item name|product|title","room|folder|folder/room|room/folder|folder name|location","box|bin|box/bin|bin/box|container","qty|quantity|count","price|value|price/value|replacement value|unit price|cost","serial|serial number|serial #|s/n","warranty|warranty date|warranty expiry","notes|note|description","purchase|purchase date|purchased","merchant|store")
        fun export(home:Home) = buildString {
            append("\uFEFFName,Room,Box,Qty,Price,Serial,Warranty,Notes,Purchase Date,Merchant")
            for(item in home.items) {
                val box = home.boxes.first { it.id==item.box }
                val room = home.rooms.first { it.id==box.room }
                append("\r\n")
                append(listOf(item.name,room.name,box.name,item.qty.toString(),item.price,item.serial,
                    item.warranty,item.notes,item.purchase,item.merchant).joinToString(",") {
                    "\"" + it.replace("\"","\"\"") + "\""
                })
            }
        }.toByteArray()
    }
    val headers:List<String>
    val rows:List<List<String>>
    val mapping:List<Int>
    init {
        val records=mutableListOf<List<String>>()
        val row=mutableListOf<String>()
        val field=StringBuilder()
        var quoted=false
        var closed=false
        fun endField() {
            row.add(field.toString())
            field.clear()
            closed=false
        }
        fun finish() {
            endField()
            if(row.any { it.isNotEmpty() }) records.add(row.toList())
            row.clear()
        }
        for(c in text.removePrefix("\uFEFF")) {
            when {
                quoted -> if(c=='"') { quoted=false; closed=true } else field.append(c)
                c=='"' -> {
                    require(closed || field.isEmpty())
                    if(closed) field.append(c)
                    quoted=true
                    closed=false
                }
                c==',' -> endField()
                c=='\r' || c=='\n' -> finish()
                else -> { require(!closed); field.append(c) }
            }
        }
        require(!quoted)
        finish()
        require(records.size>1)
        headers=records.first()
        rows=records.drop(1)
        mapping=aliases.map { a -> headers.indexOfFirst { it.trim().lowercase() in a.split('|') } }
    }
    fun applying(home:Home,fallbackRoom:String,fallbackBox:String,map:List<Int> = mapping):Home {
        val rooms=home.rooms.toMutableList()
        val boxes=home.boxes.toMutableList()
        val items=home.items.toMutableList()
        rows.forEach { row ->
            fun get(i:Int,fallback:String="") = row.getOrNull(map[i])?.trim().orEmpty().ifEmpty { fallback }
            val rn=get(1,fallbackRoom)
            val bn=get(2,fallbackBox)
            val room=rooms.find { it.name==rn } ?: Room(rn).also { rooms.add(it) }
            val bin=boxes.find { it.room==room.id && it.name==bn } ?: Bin(room.id,bn).also { boxes.add(it) }
            items.add(Item(box=bin.id,name=get(0),cents=parsePrice(get(4)),qty=get(3,"1").toInt(),
                serial=get(5),purchase=get(8),warranty=get(6),notes=get(7),merchant=get(9)))
        }
        return home.copy(rooms=rooms,boxes=boxes,items=items).checked()
    }
}
