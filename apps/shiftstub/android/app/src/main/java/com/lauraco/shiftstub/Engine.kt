package com.lauraco.shiftstub

import java.time.*
import java.time.temporal.ChronoUnit
import java.util.UUID
import java.util.Base64
import java.security.MessageDigest
import kotlinx.serialization.*
import kotlinx.serialization.json.Json
import kotlin.math.*

val currencies=listOf("USD","CAD","GBP","EUR","AUD","MXN","JPY")
val cycles=listOf("weekly","biweekly","semi","monthly")
fun uid()=UUID.randomUUID().toString()
fun now()=Instant.now().epochSecond
fun Long.local(zone:ZoneId)=Instant.ofEpochSecond(this).atZone(zone)
fun LocalDate.at(minute:Int,z:ZoneId)=atTime(minute/60,minute%60).atZone(z).toEpochSecond()
fun ZonedDateTime.minuteOfDay()=hour*60+minute
fun LocalDate.week(first:Int)=minusDays(Math.floorMod(dayOfWeek.value-first,7).toLong())
data class Period(val from:LocalDate,val until:LocalDate) {
    operator fun contains(day:LocalDate)=day>=from && day<until
}

@Serializable data class Job(
    val id:String=uid(), val name:String="", val rate:Double=24.0, val pause:Int=30,
    val weekly:Boolean=false,val threshold:Double=8.0,val multiplier:Double=1.5,
    val flat:Double=0.0,val night:Double=0.0,val nightFrom:Int=1320,val nightTo:Int=360,
    val weekend:Double=0.0,val demo:Boolean=false
)
@Serializable data class Shift(
    val job:String,val start:Long,val end:Long,val pause:Int=0,val tips:Double=0.0,
    val planned:Boolean=false,val demo:Boolean=false,val id:String=uid()
)
data class Block(val start:Long,val end:Long,val kind:Int,val night:Boolean)
data class Pay(val regular:Double=0.0,val overtime:Double=0.0,val night:Double=0.0,
               val weekend:Double=0.0,val tips:Double=0.0,val gross:Double=0.0,val net:Double=0.0) {
    val hours get()=regular+overtime
    operator fun plus(p:Pay)=Pay(regular+p.regular,overtime+p.overtime,night+p.night,
        weekend+p.weekend,tips+p.tips,gross+p.gross,net+p.net)
}
data class Entry(val shift:Shift,val job:Job,val pay:Pay,val blocks:List<Block>)
fun List<Entry>.total()=fold(Pay()){a,e->a+e.pay}
private val json=Json { encodeDefaults=true }
private fun digest(bytes:ByteArray)=MessageDigest.getInstance("SHA-256").digest(bytes).joinToString(""){"%02x".format(it)}
@Serializable private data class Archive(val version:Int,val payload:String,val sha256:String)

@Serializable data class Ledger(
    val jobs:List<Job> = emptyList(),val shifts:List<Shift> = emptyList(),
    val zoneName:String=ZoneId.systemDefault().id,val first:Int=1,val cycle:Int=0,
    val currency:String="USD",val tax:Double=18.0,val deduction:Double=0.0,
    val punchStartEpochSeconds:Long=0,val punchJob:String=""
) {
    val zone get()=ZoneId.of(zoneName)
    val today get()=LocalDate.now(zone)
    fun canAdd(pro:Boolean)=pro || jobs.size<2
    fun period(day:LocalDate):Period {
        val w=day.week(first)
        val month=day.withDayOfMonth(1)
        val next=month.plusMonths(1)
        return when(cycle) {
            3->Period(month,next)
            2->if(day.dayOfMonth<=15) Period(month,month.plusDays(15)) else Period(month.plusDays(15),next)
            1->{
                val anchor=LocalDate.of(1970,1,5).week(first)
                val begin=w.minusWeeks(Math.floorMod(ChronoUnit.WEEKS.between(anchor,w),2L))
                Period(begin,begin.plusWeeks(2))
            }
            else->Period(w,w.plusWeeks(1))
        }
    }
    fun elapsed(at:Long=now())=if(punchStartEpochSeconds==0L) 0L else max(0L,at-punchStartEpochSeconds)
    fun punchIn(id:String,at:Long=now()):Ledger {
        require(punchJob.isEmpty() && jobs.any { it.id==id })
        return copy(punchJob=id,punchStartEpochSeconds=at)
    }
    fun live(at:Long=now()):Shift {
        val pause=jobs.first { it.id==punchJob }.pause
        return Shift(punchJob,punchStartEpochSeconds,max(at,punchStartEpochSeconds+1),
            if(elapsed(at)>pause*60) pause else 0,id="active")
    }
    fun punchOut(at:Long=now())=copy(punchJob="",punchStartEpochSeconds=0,shifts=shifts+live(at).copy(id=uid()))
    fun duplicate(s:Shift):Shift {
        val start=s.start.local(zone).plusDays(1).toEpochSecond()
        val end=s.end.local(zone).plusDays(1).toEpochSecond()
        return s.copy(id=uid(),start=start,end=end,planned=start>now(),demo=false)
    }
    fun clearDemo():Ledger {
        val keep=shifts.filterNot { it.demo }
        return copy(shifts=keep,jobs=jobs.filter { j-> !j.demo || j.id==punchJob || keep.any { it.job==j.id } })
    }
    fun validate() {
        require(zone.id.isNotEmpty() && first in 1..7 && cycle in cycles.indices && currency in currencies)
        require(tax>=0 && deduction>=0 && tax+deduction<=100)
        val ids=jobs.map { it.id }.toSet()
        require(ids.size==jobs.size && shifts.distinctBy { it.id }.size==shifts.size)
        require((punchJob=="" && punchStartEpochSeconds==0L) ||
            (punchJob in ids && punchStartEpochSeconds in 1L..253402300799L))
        for(j in jobs) require(j.id.isNotBlank() && j.name.isNotBlank() && j.pause in 0..1439 &&
            j.nightFrom in 0..1439 && j.nightTo in 0..1439 && j.multiplier in listOf(1.5,2.0) &&
            listOf(j.rate,j.threshold,j.flat,j.night,j.weekend).all { it in 0.0..1e9 })
        for(s in shifts) require(s.id.isNotBlank() && s.job in ids && s.start in 1L..253402300799L &&
            s.end in (s.start+1)..253402300799L && s.pause in 0..1439 && s.pause*60<s.end-s.start && s.tips in 0.0..1e9)
    }
    fun backup():ByteArray {
        val bytes=json.encodeToString(this).encodeToByteArray()
        return json.encodeToString(Archive(1,Base64.getEncoder().encodeToString(bytes),digest(bytes))).encodeToByteArray()
    }
    companion object {
        fun restore(bytes:ByteArray):Ledger {
            val a=json.decodeFromString<Archive>(bytes.decodeToString())
            val raw=Base64.getDecoder().decode(a.payload)
            require(a.version==1 && a.sha256==digest(raw))
            return json.decodeFromString<Ledger>(raw.decodeToString()).also { it.validate() }
        }
        fun sample(day:LocalDate=LocalDate.now(),z:ZoneId=ZoneId.systemDefault()):Ledger {
            val a=Job(name="Night Warehouse",night=2.5,weekly=true,threshold=31.0,flat=30.0,demo=true)
            val b=Job(name="Weekend Freelance",rate=35.0,demo=true)
            val nights=listOf(5L,4L,3L,2L).map {
                val d=day.minusDays(it)
                Shift(a.id,d.at(1140,z),d.plusDays(1).at(210,z),30,tips=if(it==2L) 6.0 else 0.0,demo=true)
            }
            return Ledger(listOf(a,b),nights+Shift(b.id,day.at(540,z),day.at(1050,z),30,18.0,demo=true),
                z.id,day.plusDays(1).dayOfWeek.value)
        }
    }
    // A shift belongs to its start date. Split on local rate changes, clock
    // transitions and break/OT boundaries instead of visiting every minute.
    fun entries(forecast:Boolean=false):List<Entry> {
        val used=mutableMapOf<Pair<String,LocalDate>,Double>()
        val lookup=jobs.associateBy { it.id }
        val z=zone
        return shifts.filter { forecast || !it.planned }.sortedBy { it.start }.map { s->
            val j=lookup.getValue(s.job)
            val d=s.start.local(z).toLocalDate()
            val key=j.id to if(j.weekly) d.week(first) else d
            val prior=used[key] ?: 0.0
            val paid=s.end-s.start-s.pause*60
            val regular=min(paid.toDouble(),max(0.0,j.threshold*3600-prior)).roundToLong()
            used[key]=prior+paid
            val pauseAt=s.start+paid/2
            val resume=pauseAt+s.pause*60
            val blocks=mutableListOf<Block>()
            var cursor=s.start
            var work=0L
            var night=0L
            var weekend=0L
            var transition=z.rules.nextTransition(Instant.ofEpochSecond(cursor))?.instant?.epochSecond ?: Long.MAX_VALUE
            while(cursor<s.end) {
                if(cursor>=transition) {
                    transition=z.rules.nextTransition(Instant.ofEpochSecond(cursor))?.instant?.epochSecond ?: Long.MAX_VALUE
                }
                val local=cursor.local(z)
                val m=local.minuteOfDay()
                val resting=cursor in pauseAt until resume
                val kind=if(resting) 2 else if(work>=regular) 1 else 0
                val diff=!resting && j.night>0 && (if(j.nightFrom<=j.nightTo) m in j.nightFrom until j.nightTo
                    else m>=j.nightFrom || m<j.nightTo)
                var stop=1440
                if(j.night>0) {
                    if(j.nightFrom>m) stop=min(stop,j.nightFrom)
                    if(j.nightTo>m) stop=min(stop,j.nightTo)
                }
                var next=minOf(s.end,cursor+(stop-m)*60-local.second,transition)
                if(cursor<pauseAt) next=min(next,pauseAt)
                if(resting) next=min(next,resume)
                if(kind==0) next=min(next,cursor+regular-work)
                if(!resting) {
                    work+=next-cursor
                    if(diff) night+=next-cursor
                    if(local.dayOfWeek.value>=6) weekend+=next-cursor
                }
                val last=blocks.lastOrNull()
                if(last!=null && last.kind==kind && last.night==diff && !(m==0 && local.second==0))
                    blocks[blocks.lastIndex]=last.copy(end=next)
                else blocks.add(Block(cursor,next,kind,diff))
                cursor=next
            }
            val ot=paid-regular
            val otRate=if(j.flat>0) j.flat else j.rate*j.multiplier
            val factor=if(currency=="JPY") 1.0 else 100.0
            fun money(x:Double)=floor(x*factor+0.50000001)/factor
            val gross=money((regular*j.rate+ot*otRate+night*j.night+weekend*j.weekend)/3600+s.tips)
            Entry(s,j,Pay(regular/3600.0,ot/3600.0,night/3600.0,weekend/3600.0,s.tips,gross,
                money(gross*(100-tax-deduction)/100)),blocks)
        }
    }
}
