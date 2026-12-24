package com.lauraco.shiftstub

import java.time.*
import java.time.format.DateTimeFormatter
import java.util.Locale

val fields=listOf("job","date","start","end","rate","pause","tips")
val aliases=listOf(listOf("job","job name","client","project"),listOf("date","work date","start date"),
    listOf("start","time in","clock in","start time","in"),listOf("end","time out","clock out","end time","out"),
    listOf("rate","hourly rate","wage"),listOf("break","break minutes","pause","break (min)"),listOf("tips","tip"))
fun number(v:Double)="%.2f".format(Locale.US,v)
fun clock(m:Int)="%02d:%02d".format(Locale.US,m/60,m%60)
fun parseTime(raw:String):Int {
    val text=raw.trim().uppercase(Locale.US)
    val parts=text.removeSuffix("AM").removeSuffix("PM").trim().split(":")
    val h=parts.first().toInt()
    val m=parts[1].toInt()
    val meridian=text.endsWith("AM") || text.endsWith("PM")
    require(m in 0..59 && (if(meridian) h in 1..12 else h in 0..23))
    return (if(meridian) h%12+(if(text.endsWith("PM")) 12 else 0) else h)*60+m
}
fun csvRow(values:List<String>)=values.joinToString(",") { "\""+it.replace("\"","\"\"")+"\"" }+"\r\n"
fun Ledger.csv():String=buildString {
    append(csvRow(listOf("Job","Date","Start","End","Rate","Break minutes","Tips","Regular","OT","Night Diff",
        "Weekend Premium","Hours","Gross","Withheld","Net","Currency","End Date","Planned","Start UTC","End UTC")))
    fun amounts(p:Pay)=listOf(p.tips,p.regular,p.overtime,p.night,p.weekend,p.hours,p.gross,p.gross-p.net,p.net).map(::number)+currency
    val rows=entries(true)
    for(j in jobs) {
        val group=rows.filter { it.job.id==j.id }
        for(e in group) {
            val s=e.shift
            val a=s.start.local(zone)
            val b=s.end.local(zone)
            append(csvRow(listOf(j.name,a.toLocalDate().toString(),clock(a.minuteOfDay()),clock(b.minuteOfDay()),
                number(j.rate),s.pause.toString())+amounts(e.pay)+listOf(b.toLocalDate().toString(),s.planned.toString(),s.start.toString(),s.end.toString())))
        }
        if(group.isEmpty()) append(csvRow(listOf(j.name,"","","",number(j.rate),"")+amounts(Pay())+List(4){""}))
    }
    append(csvRow(listOf("TOTAL","","","","","")+amounts(rows.total())+List(4){""}))
}
fun parseCSV(text:String):List<List<String>> {
    val result=mutableListOf<List<String>>()
    val row=mutableListOf<String>()
    val field=StringBuilder()
    val src=text.removePrefix("\uFEFF").replace("\r\n","\n").replace('\r','\n')+"\n"
    val delimiter=if(src.substringBefore('\n').count { it==';' }>src.substringBefore('\n').count { it==',' }) ';' else ','
    var quoted=false
    var i=0
    while(i<src.length) {
        val c=src[i++]
        when {
            c=='"' && quoted && src.getOrNull(i)=='"'->{field.append('"');i++}
            c=='"' -> quoted=!quoted
            !quoted && (c==delimiter || c=='\n')->{
                row.add(field.toString())
                field.clear()
                if(c=='\n') {
                    if(row.any { it.isNotBlank() }) result.add(row.toList())
                    row.clear()
                }
            }
            else->field.append(c)
        }
    }
    require(!quoted && result.size>1)
    return result
}
class Importer(text:String) {
    val rows=parseCSV(text)
    val headers=rows.first()
    val suggested=aliases.map { names->headers.indexOfFirst { it.trim().lowercase() in names } }
    fun merge(book:Ledger,map:List<Int>,dayFirst:Boolean=false):Ledger {
        require(map.take(4).all { it>=0 } && map.take(4).distinct().size==4)
        val jobs=book.jobs.toMutableList()
        val shifts=book.shifts.toMutableList()
        for(row in rows.drop(1)) {
            fun cell(i:Int)=row.getOrNull(map[i])?.trim().orEmpty()
            fun extra(key:String)=row.getOrNull(headers.indexOf(key)).orEmpty()
            fun amount(i:Int,default:Double)=if(cell(i).isEmpty()) default else cell(i).replace(',','.').toDouble()
            val name=cell(0)
            if(name=="TOTAL" && cell(1).isEmpty()) continue
            require(name.isNotBlank())
            val j=jobs.find { it.name==name } ?: Job(name=name,rate=amount(4,0.0),pause=0).also { jobs.add(it) }
            if(cell(1).isEmpty() && cell(2).isEmpty() && cell(3).isEmpty()) continue
            val str=cell(1).replace('.','/').replace('-','/').split('/').map { it.toInt() }
            val day=when {
                str[0]>999->LocalDate.of(str[0],str[1],str[2])
                dayFirst->LocalDate.of(str[2],str[1],str[0])
                else->LocalDate.of(str[2],str[0],str[1])
            }
            val a=parseTime(cell(2))
            val b=parseTime(cell(3))
            val start=extra("Start UTC").toLongOrNull() ?: day.at(a,book.zone)
            val end=extra("End UTC").toLongOrNull() ?: day.plusDays(if(b<=a) 1L else 0L).at(b,book.zone)
            val pause=if(cell(5).contains(':')) parseTime(cell(5)) else amount(5,j.pause.toDouble()).toInt()
            if(shifts.none { it.job==j.id && it.start==start && it.end==end })
                shifts.add(Shift(j.id,start,end,pause,amount(6,0.0),extra("Planned")=="true"))
        }
        return book.copy(jobs=jobs,shifts=shifts).also { it.validate() }
    }
}
