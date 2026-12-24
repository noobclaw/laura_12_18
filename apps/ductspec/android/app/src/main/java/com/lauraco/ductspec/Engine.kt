package com.lauraco.ductspec


import kotlin.math.*

val fluids = listOf("R-454B","R-32","R-410A","R-22","R-134a","R-404A","R-407C")
data class Saturation(val bubble:Double, val dew:Double) {
    val glide get() = dew - bubble
}

class PT(csv:String) {
    private val rows = csv.lineSequence().drop(1).filter { it.isNotBlank() }
        .map { it.split(',') }.groupBy({ it.first() }, { it.drop(1).map(String::toDouble) })

    private fun interpolate(fluid:String, x:Double, input:Int, output:Int):Double? {
        val table = rows[fluid] ?: return null
        if (table.size < 2 || x !in table.first()[input]..table.last()[input]) return null
        var low = 0
        var high = table.lastIndex
        while (high-low > 1) {
            val mid = (low+high)/2
            if (table[mid][input] < x) low = mid else high = mid
        }
        val a = table[low]
        val b = table[high]
        return a[output] + (b[output]-a[output]) * (x-a[input]) / (b[input]-a[input])
    }
    private fun correction(ft:Double) = 14.695949 * (1 - (1 - 6.87535e-6 * ft).pow(5.25588))
    fun pressure(fluid:String, f:Double, dew:Boolean, ft:Double=0.0) =
        interpolate(fluid,f,0,if(dew) 2 else 1)?.plus(correction(ft))
    fun at(fluid:String, psi:Double, ft:Double=0.0):Saturation? {
        val p = psi - correction(ft)
        return Saturation(interpolate(fluid,p,1,0) ?: return null, interpolate(fluid,p,2,0) ?: return null)
    }
}

data class Charge(val sh:Double, val sc:Double, val shTarget:Double, val scTarget:Double, val fixed:Boolean) {
    val deviation get() = if(fixed) shTarget - sh else sc - scTarget
    val zone get() = if(abs(deviation)<=3) "optimal" else if(deviation<0) "under" else "over"
    companion object {
        fun solve(pt:PT,fluid:String,v:Map<String,Double>,fixed:Boolean,ft:Double):Charge? {
            fun n(key:String) = v[key] ?: Double.NaN
            val low = pt.at(fluid,n("pressure"),ft) ?: return null
            val high = pt.at(fluid,n("liquidp"),ft) ?: return null
            if(n("liquidp") <= n("pressure")) return null
            val target = if(fixed) (3*n("wet") - 80 - n("outdoor"))/2 else n("sht")
            val sh = n("suction") - low.dew
            val sc = high.bubble - n("liquid")
            if(!sh.isFinite() || !sc.isFinite() || target !in 0.0..80.0 || n("sct") !in 0.0..80.0) return null
            return Charge(sh,sc,target,n("sct"),fixed)
        }
    }
}

data class Air(val delta:Double,val expected:Double,val measured:Double) {
    val passes get() = delta in 16.0..22.0 && abs(measured/expected - 1) <= 0.100001
    companion object {
        fun solve(v:Map<String,Double>):Air? {
            val delta = (v["returnair"] ?: return null) - (v["supply"] ?: return null)
            val expected = (v["tons"] ?: return null) * 400
            val measured = v["flow"] ?: return null
            if(!delta.isFinite() || !(expected>0 && measured>0)) return null
            return Air(delta,expected,measured)
        }
    }
}

data class Duct(val diameter:Double,val width:Double,val height:Double,val friction:Double,
                val speed:Double,val vp:Double,val noisy:Boolean) {
    companion object {
        fun equivalent(a:Double,b:Double) = 1.30 * (a*b).pow(0.625)/(a+b).pow(0.25)
        // Standard air at 70°F. Darcy loss in inches water per 100 ft.
        fun loss(cfm:Double,inches:Double,flex:Boolean):Double {
            val d = inches/12
            val fpm = 4*cfm/(PI*d*d)
            val re = fpm/60*d/0.000162
            val raw = 0.11 * ((if(flex) 0.01 else 0.0005)/d + 68/re).pow(0.25)
            val factor = if(re<2300) 64/re else if(raw>=0.018) raw else 0.85*raw+0.0028
            return factor * 100/d * (fpm/4005).pow(2)
        }
        fun solve(v:Map<String,Double>,mode:String,flex:Boolean,branch:Boolean):Duct? {
            fun n(key:String) = v[key] ?: Double.NaN
            val flow = n("flow")
            val rate = n("friction")
            val ratio = n("ratio")
            if(flow !in 1.0..1_000_000.0) return null
            val d:Double
            val w:Double
            val h:Double
            if(mode=="rect") {
                w = n("width")
                h = n("height")
                if(w !in 0.5..600.0 || h !in 0.5..600.0) return null
                d = equivalent(w,h)
            } else {
                if(ratio !in 1.0..20.0) return null
                if(mode=="round") {
                    d = n("diameter")
                    if(d !in 0.5..600.0) return null
                } else {
                    var lo = 0.5
                    var hi = 600.0
                    if(rate !in loss(flow,hi,flex)..loss(flow,lo,flex)) return null
                    repeat(56) {
                        val mid = (lo+hi)/2
                        if(loss(flow,mid,flex)>rate) lo = mid else hi = mid
                    }
                    d = (lo+hi)/2
                }
                h = d/equivalent(ratio,1.0)
                w = h*ratio
            }
            val speed = 144*flow/(if(mode=="rect") w*h else PI*d*d/4)
            return Duct(d,w,h,loss(flow,d,flex),speed,(speed/4005).pow(2),speed > (if(branch) 600 else 900))
        }
    }
}
