package com.lauraco.carbinder

import java.time.LocalDate

data class Row(val name:String,val raw:String,val item:Entry,val d:Int,val u:Int,val c:Int) {
    val broken get() = !validDate(item.date)
}
data class Import(val source:String,val rows:List<Row>) {
    fun repair(date:String) = Import(source,rows.map { if(it.broken) it.copy(item=it.item.copy(date=date)) else it })
    fun merge(book:Book):Book = rows.fold(book) { acc,row ->
        val v=acc.cars.find { it.name==row.name } ?: Vehicle(row.name,row.item.meter,d=row.d,u=row.u,c=row.c)
        require(row.item.valid() && v.d==row.d && v.c==row.c)
        val factor=listOf(3.785411784,4.54609,1.0)
        acc.put(v.log(row.item.copy(fuel=row.item.fuel*factor[row.u]/factor[v.u])))
    }
    fun permitted(book:Book,pro:Boolean):Boolean {
        val names=rows.map { it.name }.distinct()
        return allowed(pro,(names+book.cars.map { it.name }).distinct().size,rows.size,names.size)
    }
}
object CSV {
    fun date(raw:String):String {
        val p=raw.substringBefore(" ").substringBefore("T").split('-','/','.')
        if(p.size!=3) return raw
        val n=p.map { it.toIntOrNull() ?: return raw }
        val (y,m,d)=when {
            p[0].length==4 -> Triple(n[0],n[1],n[2])
            n[0]>12 || raw.contains('.') -> Triple(n[2],n[1],n[0])
            else -> Triple(n[2],n[0],n[1])
        }
        return "%04d-%02d-%02d".format(java.util.Locale.US,y,m,d)
    }
    private fun table(text:String):List<List<String>> {
        val delim=if(';' in text.substringBefore('\n') && ',' !in text.substringBefore('\n')) ';' else ','
        val grid=mutableListOf<List<String>>()
        val line=mutableListOf<String>()
        val word=StringBuilder()
        val s=text.removePrefix("\uFEFF").replace("\r\n","\n").replace('\r','\n')+"\n"
        var quoted=false
        var i=0
        while(i<s.length) {
            val ch=s[i++]
            if(ch=='"') {
                if(quoted && s.getOrNull(i)=='"') { word.append('"'); i++ } else quoted=!quoted
            } else if(!quoted && (ch==delim || ch=='\n')) {
                line+=word.toString().trim()
                word.clear()
                if(ch=='\n') { if(line.any { it.isNotEmpty() }) grid.add(line.toList()); line.clear() }
            } else word.append(ch)
        }
        require(!quoted && grid.size>1)
        return grid
    }
    fun read(text:String,current:Vehicle?):Import {
        val grid=table(text)
        val h=grid.first().map { it.lowercase().replace(Regex("[^a-z0-9]"),"") }
        val fuelly=h.any { it in listOf("gallons","fuelupdate","pricepergallon","fuelup","litres","liters","fuelamount") }
        val src=if(fuelly) "Fuelly" else if(h.any { it in listOf("servicedate","maintenance","servicetype","servicename","maintenancedate") }) "Vehicle Maintenance Tracker" else "Excel CSV"
        val rows=grid.drop(1).map { r ->
            fun get(vararg options:String)=options.firstNotNullOfOrNull { k -> r.getOrNull(h.indexOf(k))?.takeIf { it.isNotBlank() } }.orEmpty()
            fun number(value:String)=if(value.isBlank()) 0.0 else value.replace(",","").toDouble()
            val raw=get("date","servicedate","maintenancedate","fuelupdate","fuelup","datetime","dateperformed")
            val iso=date(raw)
            require(validDate(iso) || iso=="1900-01-01" || iso=="0001-01-01")
            val name=get("vehicle","vehiclename","car","carname").ifEmpty { current?.name ?: src }
            val fuel=number(get("fuel","gallons","liters","litres","volume","fuelamount","quantity"))
            val price=get("cost","total","totalcost","amountpaid","price","amount","totalprice")
            val cost=if(price.isBlank()) fuel*number(get("pricepergallon","priceperliter","priceperlitre","priceperunit")) else number(price)
            val title=get("title","service","servicename","maintenance","servicetype","description","type","notes").ifEmpty { if(fuel>0) "Fuel" else src }
            val item=Entry(iso,title,get("shop","vendor","station","location","provider","garage","servicedby"),
                number(get("meter","odometer","mileage","odometerreading","hours","kilometers","miles")),cost,fuel)
            fun unit(list:List<String>,value:String,fallback:Int)=if(value.isEmpty()) fallback else list.indexOf(value).also { require(it>=0) }
            Row(name,raw,item,unit(distances,get("distanceunit"),current?.d ?: 0),
                unit(volumes,get("volumeunit"),when { "gallons" in h -> 0; "litres" in h || "liters" in h -> 2; else -> current?.u ?: 2 }),
                unit(currencies,get("currency"),current?.c ?: 0))
        }
        return Import(src,rows)
    }
    fun export(book:Book)=buildString {
        append("Vehicle,Date,Title,Shop,Meter,Cost,Fuel,DistanceUnit,VolumeUnit,Currency,VIN,Receipt\r\n")
        book.cars.forEach { v -> v.entries.forEach { a ->
            append(listOf(v.name,a.date,a.title,a.shop,a.meter.toString(),a.cost.toString(),a.fuel.toString(),
                distances[v.d],volumes[v.u],currencies[v.c],v.vin,if(a.photo.isEmpty()) "" else a.id).joinToString(",") {
                "\""+it.replace("\"","\"\"")+"\""
            }+"\r\n")
        } }
    }
}
