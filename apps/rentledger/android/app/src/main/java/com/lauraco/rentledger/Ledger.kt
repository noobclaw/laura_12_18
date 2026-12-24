package com.lauraco.rentledger

import kotlinx.serialization.*
import kotlinx.serialization.json.Json
import java.security.MessageDigest
import java.time.LocalDate
import java.util.Base64
import java.util.Locale
import kotlin.math.abs

val categories = listOf("advertising","insurance","interest","repairs","supplies","taxes","utilities","management","other","hoa")
val kinds = listOf("rent","water","late","opening")
val methods = listOf("Zelle","bank","check","cash")
val cycles = listOf("weekly","fortnightly","monthly")
val currencies = listOf("USD","AUD","GBP","CAD","EUR")
val formats = listOf("MM/DD/YYYY","DD/MM/YYYY","YYYY-MM-DD")
val codec = Json { encodeDefaults = true }
fun uid() = java.util.UUID.randomUUID().toString()
val today get() = LocalDate.now().toString()
fun first(date:String) = date.take(7)+"-01"
fun shift(date:String, days:Int=0, months:Int=0) =
    LocalDate.parse(date).plusMonths(months.toLong()).plusDays(days.toLong()).toString()
fun nextRent(date:String,cycle:String,index:Int=1) =
    if(cycle=="monthly") shift(date,months=index) else shift(date,index * if(cycle=="weekly") 7 else 14)
fun cents(raw:String):Long? {
    val v = raw.trim().replace(',','.')
    if(!Regex("-?[0-9]{1,10}(\\.[0-9]{1,2})?").matches(v)) return null
    return v.toBigDecimal().movePointRight(2).longValueExact()
}
fun decimal(n:Long) = "%.2f".format(Locale.US,n/100.0)
fun split(n:Long,percent:Int) = n/100*percent + (n%100*percent + if(n<0) -50 else 50)/100

@Serializable data class Charge(val date:String,val kind:String,val amountCents:Long,val id:String=uid())
@Serializable data class PaymentAllocation(val chargeId:String,val amountCents:Long)
@Serializable data class Payment(val date:String,val method:String,val amountCents:Long,
    val allocations:List<PaymentAllocation> = emptyList(),val id:String=uid()) {
    val credit get() = amountCents - allocations.sumOf { it.amountCents }
}
@Serializable data class Rental(
    val property:String,val unit:String,val tenant:String,val id:String=uid(),
    val rent:Long=0,val owner:Int=100,val cycle:String="monthly",val start:String=today,
    val lease:String="",val safety:String="",val charges:List<Charge> = emptyList(),
    val payments:List<Payment> = emptyList(),val demo:Boolean=false
) {
    val title get() = "$property · $unit"
    fun remaining(c:Charge) = c.amountCents - payments.sumOf { p ->
        p.allocations.filter { it.chargeId==c.id }.sumOf { it.amountCents }
    }
    val credit get() = payments.sumOf { it.credit }
    val balance get() = charges.sumOf { it.amountCents } - payments.sumOf { it.amountCents }
    fun status(day:String):String {
        if(balance<0) return "prepaid"
        if(balance==0L) return "paid"
        val pending=charges.filter { remaining(it)>0 }
        if(pending.any { remaining(it)<it.amountCents }) return "partial"
        return if(pending.any { it.date<day }) "overdue" else "due"
    }
    fun through(end:String):Rental {
        val lines=charges.filter { it.date<end }
        val ids=lines.map { it.id }.toSet()
        return copy(charges=lines,payments=payments.filter { it.date<end }.map { p ->
            p.copy(allocations=p.allocations.filter { it.chargeId in ids })
        })
    }
    fun charge(c:Charge):Rental {
        var due=c.amountCents
        return copy(charges=charges+c,payments=payments.map { p ->
            val paid=minOf(due,p.credit)
            due-=paid
            if(paid==0L) p else p.copy(allocations=p.allocations+PaymentAllocation(c.id,paid))
        })
    }
    fun pay(amount:Long,date:String,method:String,priority:String=""):Rental {
        var left=amount
        val allocations=charges.sortedWith(compareBy<Charge> { it.id!=priority }.thenBy { it.date }).mapNotNull {
            val paid=minOf(remaining(it),left)
            left-=paid
            if(paid>0) PaymentAllocation(it.id,paid) else null
        }
        return copy(payments=payments+Payment(date,method,amount,allocations))
    }
    val next:String get() {
        val posted=charges.filter { it.kind=="rent" }.map { it.date }.toSet()
        var i=0
        while(nextRent(start,cycle,i) in posted) i++
        return nextRent(start,cycle,i)
    }
    fun postRent() = if(rent>0) charge(Charge(next,"rent",rent)) else this
}
@Serializable data class Expense(val unitId:String,val date:String,val category:String,val amountCents:Long,
    val deductible:Boolean=true,val recurring:Boolean=false,val series:String="",val note:String="",
    val receipt:String="",val id:String=uid())
data class Totals(val income:Long,val spent:Long,val interest:Long) {
    val flow get() = income-spent
    val noi get() = flow+interest
}
@Serializable data class Book(val units:List<Rental> = emptyList(),val expenses:List<Expense> = emptyList(),
    val currency:String="USD",val format:String=formats[0]) {
    fun canAdd(count:Int,pro:Boolean) = pro || units.size+count<=2
    fun money(n:Long,compact:Boolean=false):String {
        val mark = when(currency) { "AUD"->"A$"; "CAD"->"C$"; "EUR"->"€"; "GBP"->"£"; else->"$" }
        return (if(n<0) "−" else "")+mark+"%,d".format(Locale.US,abs(n)/100)+
            if(compact && n%100==0L) "" else ".%02d".format(Locale.US,abs(n)%100)
    }
    fun date(d:String):String {
        if(d.isBlank()) return ""
        val (y,m,day)=d.split("-")
        return when(format) { formats[0]->"$m/$day/$y"; formats[1]->"$day/$m/$y"; else->d }
    }
    fun readDate(raw:String):String? = runCatching {
        val a=raw.split("/")
        val d=if(a.size!=3) raw else a[2]+"-"+a[if(format==formats[1]) 1 else 0].padStart(2,'0')+"-"+a[if(format==formats[1]) 0 else 1].padStart(2,'0')
        require(d.length==10)
        LocalDate.parse(d).toString()
    }.getOrNull()
    fun totals(prefix:String):Totals {
        val out=expenses.filter { it.date.startsWith(prefix) }
        return Totals(units.flatMap { it.payments }.filter { it.method!="opening" && it.date.startsWith(prefix) }.sumOf { it.amountCents },
            out.sumOf { it.amountCents },out.filter { it.category=="interest" }.sumOf { it.amountCents })
    }
    fun post(month:String):Book {
        val additions=expenses.filter { e ->
            e.recurring && first(e.date)<first(month) && expenses.none { it.series==e.id && first(it.date)==first(month) }
        }.map { it.copy(id=uid(),recurring=false,series=it.id,receipt="",
            date=minOf(first(month).take(8)+it.date.takeLast(2),shift(first(month),-1,1))) }
        return copy(expenses=expenses+additions)
    }
    fun clearDemo():Book {
        val ids=units.filter { it.demo }.map { it.id }.toSet()
        return copy(units=units.filterNot { it.demo },expenses=expenses.filterNot { it.unitId in ids })
    }
    fun validated():Book {
        require(currency in currencies && format in formats)
        val ids=mutableSetOf<String>()
        fun unique(key:String) = require(key.isNotBlank() && ids.add(key))
        fun amount(n:Long) = require(n in 1..999999999999L)
        for(r in units) {
            unique(r.id)
            require(r.property.isNotBlank() && r.unit.isNotBlank() && r.cycle in cycles &&
                r.owner in 0..100 && r.rent in 0..999999999999L)
            require(readDate(r.start)==r.start && listOf(r.lease,r.safety).all { it.isEmpty() || readDate(it)==it })
            require(units.all { it.property!=r.property || it.owner==r.owner })
            val remaining=mutableMapOf<String,Long>()
            for(c in r.charges) {
                unique(c.id)
                amount(c.amountCents)
                require(readDate(c.date)==c.date && c.kind in kinds)
                remaining[c.id]=c.amountCents
            }
            for(p in r.payments) {
                unique(p.id)
                amount(p.amountCents)
                require(readDate(p.date)==p.date && p.method in methods+"opening")
                var left=p.amountCents
                for(x in p.allocations) {
                    amount(x.amountCents)
                    require(x.amountCents<=left && remaining.getValue(x.chargeId)>=x.amountCents)
                    remaining[x.chargeId]=remaining.getValue(x.chargeId)-x.amountCents
                    left-=x.amountCents
                }
            }
            require(r.credit==0L || remaining.values.all { it==0L })
        }
        for(e in expenses) {
            unique(e.id)
            amount(e.amountCents)
            require(readDate(e.date)==e.date && e.category in categories && units.any { it.id==e.unitId })
        }
        return this
    }
    @Serializable data class Archive(val version:Int,val payload:String,val sha256:String)
    fun backup():ByteArray {
        val bytes=codec.encodeToString(this).encodeToByteArray()
        return codec.encodeToString(Archive(1,Base64.getEncoder().encodeToString(bytes),digest(bytes))).encodeToByteArray()
    }
    companion object {
        fun digest(bytes:ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
        fun restore(data:ByteArray):Book {
            val a=codec.decodeFromString<Archive>(data.decodeToString())
            val bytes=Base64.getDecoder().decode(a.payload)
            require(a.version==1 && digest(bytes)==a.sha256)
            return codec.decodeFromString<Book>(bytes.decodeToString()).validated()
        }
        fun sample(day:String=today):Book {
            val m=first(day)
            var a=Rental("Maple Duplex","Unit A","J. Rivera",rent=260000,owner=60,start=shift(m,months=-5),
                lease=shift(day,24),safety=shift(day,62),demo=true)
            var b=Rental("Oak Condo","#204","A. Chen",rent=240000,owner=50,start=a.start,
                lease=shift(day,180),safety=shift(day,-4),demo=true)
            val expenses=mutableListOf<Expense>()
            for(i in 0..5) {
                val d=shift(m,months=i-5)
                a=a.postRent().pay(if(i==5) 285000 else 260000,d,"Zelle")
                b=b.postRent().pay(240000,d,"bank")
                if(i==5) b=b.charge(Charge(d,"water",13500)).pay(5000,d,"check")
                val items=listOf("insurance" to 18000,"utilities" to 9000,"taxes" to 21000,
                    "repairs" to listOf(67000,8000,47000,2000,18000,14000)[i],
                    "interest" to listOf(140000,154000,143000,144000,145000,144000)[i])
                items.forEachIndexed { j,item ->
                    expenses+=Expense(if(j%2==0) a.id else b.id,d,item.first,item.second.toLong(),recurring=i==5 && (j==0 || j==4))
                }
            }
            return Book(listOf(a,b),expenses)
        }
    }
}
