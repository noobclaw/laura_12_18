package com.lauraco.carbinder

import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.security.MessageDigest
import java.util.UUID
import java.util.Locale
import kotlinx.serialization.*
import kotlinx.serialization.json.Json

val distances = listOf("mi","km","hr")
val volumes = listOf("US gal","UK imp gal","L")
val economies = listOf("US MPG","UK MPG","L/100km","km/L")
val currencies = listOf("USD","CAD","GBP","EUR","AUD","JPY")
val locales = listOf("en","zh-TW","zh-CN","ja","ko","de","fr","es","pt-BR","it")
val languages = listOf("English","繁體中文","简体中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano")
fun uid() = UUID.randomUUID().toString()
fun today() = LocalDate.now().toString()
fun validDate(s:String) = s.matches(Regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")) && s >= "1950-01-01" &&
    runCatching { LocalDate.parse(s).toString()==s }.getOrDefault(false)
fun Double.fmt(n:Int=1) = String.format(Locale.US,"%.$n"+"f",this)
fun Double.reading() = fmt(1).removeSuffix(".0")
fun economy(distance:Double, amount:Double, d:Int, u:Int, e:Int):Double {
    if(distance<=0 || amount<=0) return 0.0
    val liters = amount * listOf(3.785411784,4.54609,1.0)[u]
    if(d==2) return liters/distance
    val km = if(d==0) distance*1.609344 else distance
    return when(e) {
        0 -> km/1.609344/(liters/3.785411784)
        1 -> km/1.609344/(liters/4.54609)
        2 -> liters/km*100
        else -> km/liters
    }
}
@Serializable data class Entry(val date:String,val title:String,val shop:String,val meter:Double,
    val cost:Double,val fuel:Double,val photo:String="",val id:String=uid()) {
    fun valid() = validDate(date) && title.isNotBlank() && listOf(cost,meter,fuel).all { it.isFinite() && it>=0 }
}
@Serializable data class Rule(val kind:Int,val due:Double,val date:String,val span:Double,val months:Int) {
    fun days(now:String=today()) = ChronoUnit.DAYS.between(LocalDate.parse(now),LocalDate.parse(date)).toInt()
    fun state(meter:Double,now:String=today()):Int = when {
        due<=meter || days(now)<=0 -> 2
        due-meter<=span*0.1 || days(now)<=30 -> 1
        else -> 0
    }
    fun roll(entry:Entry) = copy(due=entry.meter+span,date=LocalDate.parse(entry.date).plusMonths(months.toLong()).toString())
}
fun defaultRules(m:Double,hours:Boolean=false) = listOf(5000,6000,30000,15000,12000,60000).mapIndexed { i,x ->
    val span = if(hours) x/100.0 else x.toDouble()
    val months = listOf(6,6,24,12,12,60)[i]
    Rule(i,m+span,LocalDate.now().plusMonths(months.toLong()).toString(),span,months)
}
@Serializable data class Vehicle(val name:String,val meter:Double,val kind:Int=0,val vin:String="",
    val d:Int=0,val u:Int=2,val e:Int=1,val c:Int=0,val start:Double=meter,
    val rules:List<Rule> = defaultRules(meter,d==2),val entries:List<Entry> = emptyList(),val demo:Boolean=false) {
    val total get() = entries.sumOf { it.cost }
    val per get() = if(meter>start) total/(meter-start) else 0.0
    val fills get() = entries.filter { it.fuel>0 }.sortedBy { it.meter }
    val trend get() = fills.zipWithNext { a,b -> economy(b.meter-a.meter,b.fuel,d,u,e) }
    val average get():Double {
        val f=fills
        return if(f.size<2) 0.0 else economy(f.last().meter-f.first().meter,f.drop(1).sumOf { it.fuel },d,u,e)
    }
    val unit get() = if(d==2) "L/hr" else economies[e]
    fun log(item:Entry,completion:Int?=null) = copy(meter=maxOf(meter,item.meter),
        start=minOf(start,item.meter), entries=entries+item,
        rules=rules.map { if(it.kind==completion) it.roll(item) else it })
    fun valid() = name.isNotBlank() && kind in 0..5 && d in 0..2 && u in 0..2 && e in 0..3 && c in 0..5 &&
        meter.isFinite() && start in 0.0..meter && entries.all { it.valid() && it.meter<=meter } &&
        entries.distinctBy { it.id }.size==entries.size && rules.map { it.kind }.sorted()==(0..5).toList() &&
        rules.all { validDate(it.date) && it.span>0 && it.due>=0 && it.months in 1..600 }
}
@Serializable data class Book(val cars:List<Vehicle>,val version:Int=1) {
    fun valid() = version==1 && cars.all { it.valid() } && cars.distinctBy { it.name }.size==cars.size
    fun put(v:Vehicle) = Book(if(cars.any { it.name==v.name }) cars.map { if(it.name==v.name) v else it } else cars+v)
}
fun allowed(pro:Boolean,vehicleCount:Int,rows:Int=0,importCount:Int=1) =
    pro || (vehicleCount<=1 && rows<=20 && importCount<=1)
fun demoCar():Vehicle {
    val now=LocalDate.now()
    fun ago(days:Int)=now.minusDays(days.toLong()).toString()
    val r=defaultRules(48250.0).map {
        when(it.kind) {
            0 -> it.copy(due=48700.0,date=now.plusDays(18).toString())
            1 -> it.copy(due=50350.0,date=now.plusDays(87).toString())
            else -> it
        }
    }
    val service=listOf(Entry(ago(360),"Inspection","Oak Street Auto",38200.0,62.0,0.0),
        Entry(ago(218),"Air filter","Union Garage",41900.0,48.75,0.0),
        Entry(ago(164),"Oil & filter","Valley Toyota",43700.0,89.95,0.0),
        Entry(ago(95),"Tire rotation","Westside Tires",44350.0,34.0,0.0))
    val fuel=listOf(36.5,37.6,35.8,38.2,35.9836).mapIndexed { i,x ->
        Entry(ago(49-i*12),"Fuel","Pacific Fuel",46906.0+336*i,x*1.08,x)
    }
    return Vehicle("2021 Toyota RAV4 Hybrid",48250.0,vin="DEMO-RAV4-2021",start=38200.0,rules=r,entries=service+fuel,demo=true)
}
object Archive {
    val json=Json { encodeDefaults=true }
    private fun hash(data:ByteArray)=MessageDigest.getInstance("SHA-256").digest(data).joinToString("") { "%02x".format(it) }
    fun encode(book:Book):ByteArray {
        require(book.valid())
        val body=json.encodeToString(book).toByteArray()
        return (hash(body)+"\n").toByteArray()+body
    }
    fun decode(data:ByteArray):Book {
        require(data.size>65 && data[64]==10.toByte())
        val body=data.copyOfRange(65,data.size)
        require(hash(body)==String(data,0,64,Charsets.US_ASCII))
        return json.decodeFromString<Book>(body.decodeToString()).also { require(it.valid()) }
    }
}
const val sample="Summit Auto\n2025-04-27\nOdometer: 47,182 mi\nSubtotal 80.00\nTotal: 86.50"
data class Receipt(val shop:String,val date:String,val cost:String,val meter:String)
fun parseReceipt(text:String):Receipt {
    fun field(re:String)=Regex(re,RegexOption.IGNORE_CASE).find(text)?.groupValues?.get(1)?.replace(",","") ?: ""
    return Receipt(text.trim().lineSequence().first().trim(),
        field("""\b(\d{4}-\d\d-\d\d)\b""").takeIf(::validDate).orEmpty(),
        field("""\b(?:grand\s+)?total[^\d\n]*([\d,]+(?:\.\d+)?)"""),
        field("""\b(?:odo(?:meter)?|mileage|hours)[^\d\n]*([\d,]+(?:\.\d+)?)"""))
}
