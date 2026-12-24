package com.lauraco.voicepure

import kotlin.math.*

data class Mix(val strength: Double, val natural: Double, val wind: Double, val presence: Double, val hum: Int = 60)
val presets = listOf(Mix(65.0,80.0,80.0,3.0), Mix(82.0,68.0,130.0,2.4),
    Mix(70.0,60.0,65.0,2.0), Mix(55.0,75.0,95.0,4.0))

private class Biquad(rate: Int, hz: Double, q: Double, kind: String, db: Double = 0.0) {
    private val b: DoubleArray
    private var z1 = 0.0
    private var z2 = 0.0
    init {
        val w = 2*PI*hz/rate
        val c = cos(w)
        val a = sin(w)/(2*q)
        val g = 10.0.pow(db/40)
        b = when(kind) {
            "peak" -> doubleArrayOf(1+a*g,-2*c,1-a*g,1+a/g,-2*c,1-a/g)
            "notch" -> doubleArrayOf(1.0,-2*c,1.0,1+a,-2*c,1-a)
            else -> doubleArrayOf((1+c)/2,-1-c,(1+c)/2,1+a,-2*c,1-a)
        }
        for(i in b.indices) if(i!=3) b[i] /= b[3]
    }
    fun step(x: Double): Double {
        val y = x*b[0]+z1
        z1 = x*b[1]-y*b[4]+z2
        z2 = x*b[2]-y*b[5]
        return y
    }
}

// One instance per stream. Three hops of lookahead, flushed with zero padding.
class Engine(rate: Int, mix: Mix) {
    companion object { const val HOP = 256 }
    private val n = HOP*4
    private val hp = Biquad(rate,mix.wind,sqrt(0.5),"high")
    private val notch = Biquad(rate,mix.hum.toDouble(),7.0,"notch")
    private val eq = Biquad(rate,min(3200.0,rate*0.4),0.9,"peak",mix.presence)
    private val dry = mix.natural/100
    private val amount = mix.strength/100
    private val window = DoubleArray(n) { 0.5-0.5*cos(2*PI*it/n) }
    private val history = DoubleArray(n)
    private val sum = DoubleArray(n)
    private val re = DoubleArray(n)
    private val im = DoubleArray(n)
    private val power = DoubleArray(n/2+1)
    private val floor = DoubleArray(power.size)
    private val gain = DoubleArray(power.size)
    private val cosine = DoubleArray(n/2) { cos(2*PI*it/n) }
    private val sine = DoubleArray(n/2) { sin(2*PI*it/n) }
    private var frame = 0

    private fun fft(inverse: Boolean) {
        var j = 0
        for(i in 1 until n) {
            var bit = n/2
            while(j and bit != 0) { j = j xor bit; bit = bit shr 1 }
            j = j xor bit
            if(i<j) {
                val x = re[i]; re[i]=re[j]; re[j]=x
                val y = im[i]; im[i]=im[j]; im[j]=y
            }
        }
        var width = 2
        while(width<=n) {
            val half = width/2
            for(base in 0 until n step width) for(k in 0 until half) {
                val a = base+k
                val b = a+half
                val p = k*n/width
                val c = cosine[p]
                val s = if(inverse) sine[p] else -sine[p]
                val x = re[b]*c-im[b]*s
                val y = re[b]*s+im[b]*c
                re[b]=re[a]-x; im[b]=im[a]-y
                re[a]+=x; im[a]+=y
            }
            width *= 2
        }
    }

    fun process(input: DoubleArray, output: DoubleArray): Boolean {
        history.copyInto(history,0,HOP)
        for(i in input.indices) history[n-HOP+i] = notch.step(hp.step(input[i]))
        for(i in re.indices) { re[i]=history[i]*window[i]; im[i]=0.0 }
        fft(false)
        for(k in power.indices) power[k]=re[k]*re[k]+im[k]*im[k]
        for(k in power.indices) {
            // Paired minima reject narrow voiced peaks. Smooth the local noise PSD over time.
            var estimate = 0.0
            for(d in 2..9) estimate += min(power[abs(k-d)],power[n/2-abs(n/2-k-d)])
            estimate *= 0.25
            floor[k] = if(frame<5) estimate else 0.92*floor[k]+0.08*estimate
            val target = max(0.045,1-amount*3.8*floor[k]/(power[k]+1e-12))
            gain[k] = if(frame<4) target else gain[k]*0.42+target*0.58
            re[k]*=gain[k]; im[k]*=gain[k]
            if(k>0 && k<n/2) { re[n-k]=re[k]; im[n-k]= -im[k] }
        }
        fft(true)
        // Four overlapping squared Hann windows sum to 1.5 everywhere.
        for(i in sum.indices) sum[i]+=re[i]*window[i]/(n*1.5)
        val ready = frame++ >= 3
        if(ready) for(i in output.indices) {
            val x = eq.step(sum[i]*(1-dry)+history[i]*dry)
            output[i] = if(abs(x)<=0.86) x else sign(x)*(0.86+0.14*tanh((abs(x)-0.86)/0.14))
        }
        sum.copyInto(sum,0,HOP)
        sum.fill(0.0,n-HOP)
        return ready
    }
}

class Demo(private val kind: Int) {
    private var seed = 43L
    private var low = 0.0
    private var phase = 0.0
    private fun random(): Double {
        seed = seed*16807%2147483647
        return seed/1073741823.5-1
    }
    fun sample(i: Int): Double {
        val t = i/44100.0
        val w = 2*PI*t
        phase += 2*PI*(148+24*sin(0.6*w)+10*sin(2.1*w))/44100
        val env = max(0.0,sin(1.73*w+0.9*sin(0.8*w)))*min(1.0,t*3)
        var voice = 0.0
        for(h in 1..18) {
            val f = (h-4-1.7*sin(w*0.7))/1.6
            val g = (h-11-2*cos(0.4*w))/2.1
            voice += sin(h*phase)*(0.12/h+0.072*exp(-f*f)+0.035*exp(-g*g))
        }
        low = 0.987*low+0.013*random()
        val noise = when(kind) {
            0 -> low*(1.5+sin(w*0.38))+0.045*random()
            1 -> 0.18*sin(60*w)+0.052*sin(120*w)+0.033*random()
            else -> low*1.3+0.085*random()+0.045*sin(214*w+8*sin(4*w))*sin(3*w)
        }
        return (voice*env+noise)*min(1.0,(12-t)*20)
    }
}
