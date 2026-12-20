package com.lauraco.roofseam

import kotlinx.serialization.Serializable
import kotlin.math.*

val kinds = listOf("gable","hip","valley","shed","dormer")
val widths = listOf(12,16,18,20,24)
val spacings = listOf(12,18,24)
val gauges = listOf("steel24","steel26","aluminum")
val trims = listOf("ridge","drip","rake","flashing","closure")
val linear = gauges + trims + "starter"
val bySquare = listOf("shingles","labor","tear")
val catalog = gauges + listOf("shingles","underlay","shield","starter") + trims +
    listOf("clips","screws","nails","labor","tear")
val defaultPrices = catalog.zip(listOf(
    4.5,3.75,5.5,120.0,85.0,95.0,1.2,3.0,1.5,2.5,4.0,2.0,0.45,0.08,0.02,150.0,35.0)).toMap()

class Pitch(input:Double) {
    val rise = if(input.isFinite()) input.coerceIn(1.0,24.0) else 6.0
    val ratio = rise/12
    val angle = atan(ratio)*180/PI
    val slope = sqrt(1+ratio*ratio)
    val hip = sqrt(2+ratio*ratio)
    val hipAngle = atan(ratio/sqrt(2.0))*180/PI
    companion object {
        fun sensor(z:Double) = Pitch(tan(acos(min(1.0,abs(z))))*12).rise
    }
}
data class Cut(val number:Int,val left:Double,val right:Double,val start:Double,
               val end:Double,val length:Double,val tapered:Boolean)

@Serializable
data class Plane(
    val kind:String = "hip",
    val building:Int = 1,
    val rise:Double = 6.0,
    val width:Double = 192.0,
    val run:Double = 80 / Pitch(6.0).slope,
    val coverage:Int = 16,
    val spacing:Int = 18,
    val gauge:String = "steel24",
    val hem:Boolean = true,
    val inset:Double? = null
) {
    val pitch get() = Pitch(rise)
    val height get() = run*pitch.slope
    val span get() = if(kind=="valley") width/2 else min(if(inset==0.0) run else (inset ?: height),width/2)
    val count get() = ceil(width/coverage-1e-10).toInt()
    val shaped get() = kind == "hip" || kind == "valley"
    val valid get() = kind in kinds && rise in 1.0..24.0 && width in 1.0..6000.0 &&
        run in 0.1..6000.0 && coverage in widths && spacing in spacings && gauge in gauges && building>0 && (inset ?: 0.0) in 0.0..6000.0

    // Developed inches. The valley is the complementary pair of triangular wings.
    fun profile(x:Double):Double {
        val fraction = (min(x,width-x)/span).coerceIn(0.0,1.0)
        return when(kind) {
            "hip" -> height*fraction
            "valley" -> height*(1-fraction)
            else -> height
        }
    }
    fun boundary(n:Int) = (width/2+(n-count/2.0)*coverage).coerceIn(0.0,width)
    fun cut(i:Int):Cut {
        val a = boundary(i)
        val b = boundary(i+1)
        val l = profile(a)
        val r = profile(b)
        val middle = profile((width/2).coerceIn(a,b))
        val high = maxOf(l,r,middle)
        return Cut(i+1,a,b,l,r,high+(if(hem) 2 else 0),high-minOf(l,r,middle)>1e-8)
    }
    val cuts get() = List(count,::cut)
    val coil get() = cuts.sumOf { it.length }/12
    val clips get() = (1 until count).sumOf { n ->
        val length = profile(boundary(n))
        if(length>1e-8) ceil(length/spacing-1e-10).toInt()+1 else 0
    }
    val area get() = when(kind) {
        "hip" -> width-span
        "valley" -> span
        else -> width
    }*height/144
    val trim:Map<String,Double> get() {
        val diagonal = 2*hypot(span,height)
        val cap = when(kind) {
            "hip" -> width-2*span+diagonal
            "valley","shed" -> 0.0
            else -> width
        }
        return mapOf("ridge" to cap/12,"drip" to (if(kind=="valley") 2*span else width)/12,
            "rake" to (if(kind=="hip") 0.0 else 2*height)/12,
            "flashing" to (if(kind=="valley") diagonal else 0.0)/12,"closure" to cap/12)
    }
}

@Serializable
data class Revision(val number:Int,val name:String,val metal:Boolean,val waste:Double,
                    val quantities:Map<String,Double>,val rates:Map<String,Double>) {
    val keys get() = (listOf("area","panels","bundles")+catalog).filter { (quantities[it] ?: 0.0)>0 }
    val squares get() = (quantities["area"] ?: 0.0)/100
    fun cents(key:String) = ((quantities[key] ?: 0.0)*(rates[key] ?: 0.0)*100).roundToLong()
    val total get() = catalog.sumOf { cents(it) }
    fun delta(old:Revision,key:String) = (quantities[key] ?: 0.0)-(old.quantities[key] ?: 0.0)
}

@Serializable
data class Job(
    val name:String = "RoofSeam 01",
    val planes:List<Plane> = listOf(Plane()),
    val selected:Int = 0,
    val metal:Boolean = true,
    val customWaste:Double? = null,
    val rates:Map<String,Double> = defaultPrices,
    val revisions:List<Revision> = emptyList()
) {
    val plane get() = planes[selected]
    val waste get() = customWaste ?: if(planes.any { it.shaped }) 15.0 else 10.0
    fun validated():Job {
        require(selected in planes.indices && planes.all { it.valid } && waste in 0.0..100.0 &&
            catalog.all { (rates[it] ?: -1.0) in 0.0..100000.0 })
        return this
    }
    fun replace(p:Plane) = copy(planes=planes.toMutableList().apply { set(selected,p) })
    fun quote():Revision {
        val q = mutableMapOf<String,Double>()
        fun add(k:String,v:Double) { q[k]=(q[k] ?: 0.0)+v }
        val factor = 1+waste/100
        val area = planes.sumOf { it.area }
        val sq = area*factor/100
        q["area"] = area
        q["labor"] = area/100
        q["tear"] = area/100
        q["underlay"] = ceil(sq/10-1e-10)
        q["shield"] = ceil(sq/2-1e-10)
        for(p in planes) {
            for((key,value) in p.trim) if(metal || key!="closure") add(key,value*factor)
            if(metal) {
                add("panels",p.count.toDouble())
                add(p.gauge,p.coil*factor)
                add("clips",p.clips.toDouble())
                add("screws",2.0*p.clips)
            }
        }
        if(!metal) {
            val bundles = ceil(sq*3-1e-10)
            q["bundles"] = bundles
            q["shingles"] = bundles/3
            q["starter"] = q.getValue("drip")+q.getValue("rake")
            q["nails"] = ceil(sq*320-1e-10)
        }
        return Revision(revisions.size+1,name,metal,waste,q,rates)
    }
}
