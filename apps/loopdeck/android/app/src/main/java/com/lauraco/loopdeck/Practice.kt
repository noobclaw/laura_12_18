package com.lauraco.loopdeck

import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.Json
import java.io.*
import kotlin.math.*

@Serializable data class Song(val id:String, val title:String, val demo:Boolean=false)
val demos = listOf("Midnight Riff","Pocket Groove","Melodic Etude").mapIndexed { i,title -> Song("demo$i.wav",title,true) }
val lengths = listOf(16,12,14)
fun allowed(count:Int, pro:Boolean) = pro || count < 3
fun ratio(st:Int,cents:Int) = 2.0.pow((st+cents/100.0)/12)
fun frame(seconds:Double,hz:Int) = (seconds*hz).roundToLong()
fun speed(percent:Int) = percent.coerceIn(25,200)
data class Stage(val zoom:Float=1f,val mirror:Boolean=false) {
    fun scaled(z:Float) = copy(zoom=z.coerceIn(1f,3f))
    val scaleX get() = if(mirror) -zoom else zoom
}
data class Region(val a:Double,val b:Double) {
    fun move(first:Boolean,time:Double,length:Double):Region {
        val gap=min(0.1,length)
        return if(first) copy(a=time.coerceIn(0.0,max(0.0,b-gap)))
            else copy(b=time.coerceIn(min(length,a+gap),length))
    }
}
data class Ramp(val start:Int=75,val target:Int=100,val step:Int=5,val every:Int=2) {
    fun rate(wraps:Int) = min(target,start+(wraps/every)*step)
}
@Serializable data class Section(val title:String,val startSec:Double,val endSec:Double,
    val tempoPct:Int,val pitchSemitones:Int,val eqPreset:String,val cents:Int=0) {
    fun gains() = eqPreset.split(",").map { it.toInt() }
    fun validate(duration:Double) {
        require(title.isNotBlank() && title.length<=160 && startSec>=0 && endSec<=duration+0.001 &&
            endSec-startSec>=min(0.09999,duration) && tempoPct in 25..200 &&
            pitchSemitones in -12..12 && cents in -50..50 && eqPreset.length<=16 &&
            gains().size==3 && gains().all { it in -12..12 })
    }
}
@Serializable data class Pack(val trackName:String,val sections:List<Section>) {
    fun bytes() = Json { encodeDefaults=true }.encodeToString(this).encodeToByteArray()
    companion object {
        fun merge(bytes:ByteArray,duration:Double,old:List<Section>):List<Section> {
            require(bytes.size<=4_194_304)
            val pack=Json.decodeFromString<Pack>(bytes.decodeToString())
            require(pack.trackName.isNotBlank() && pack.sections.isNotEmpty())
            pack.sections.forEach { it.validate(duration) }
            return (old+pack.sections).distinct()
        }
    }
}

// Two one-pole crossovers split PCM into complementary bass, vocal and
// treble components. Unity gains sum to the unmodified source sample.
class Focus(private val rate:Int) {
    private val bassCut=1-exp(-2*PI*250/rate)
    private val highCut=1-exp(-2*PI*3200/rate)
    private var bass=0.0
    private var lowMid=0.0
    private var settings=listOf(0,0,0)
    private var gain=DoubleArray(3){1.0}
    fun levels(db:List<Int>) {
        if(db==settings) return
        settings=db
        gain=DoubleArray(3){ 10.0.pow(db[it]/20.0) }
    }
    fun sample(x:Int):Int {
        bass+=bassCut*(x-bass)
        lowMid+=highCut*(x-lowMid)
        val y=bass*gain[0]+(lowMid-bass)*gain[1]+(x-lowMid)*gain[2]
        return y.roundToInt().coerceIn(-32768,32767)
    }
    fun process(buffer:ByteArray,size:Int) {
        for(i in 0 until size step 2) {
            val x=(buffer[i].toInt() and 255) or (buffer[i+1].toInt() shl 8)
            val y=sample(x)
            buffer[i]=y.toByte()
            buffer[i+1]=(y shr 8).toByte()
        }
    }
}

object Sound {
    const val hz=22050
    fun demo(index:Int,file:File) {
        val notes=when(index) {
            0 -> intArrayOf(45,52,57,60,64,60,57,52,41,48,53,57,60,57,53,48)
            1 -> intArrayOf(36)
            else -> intArrayOf(69,72,74,76,79,76,74,72,71,74,72,69,67,69)
        }
        var seed=19
        wav(file,hz,hz.toLong()*lengths[index]) { n ->
            val beat=(n*4/hz).toInt()
            val t=(n*4%hz)/(4.0*hz)
            val phase=2*PI*t*440*2.0.pow((notes[beat%notes.size]-69)/12.0)
            seed=1664525*seed+1013904223
            val noise=seed/2147483648.0
            val signal=when(index) {
                0 -> (sin(phase)+0.38*sin(2*phase)+0.22*sin(3*phase))*exp(-11*t)
                1 -> 0.4*noise*exp(-60*t)+when(beat%4) {
                    0 -> sin(2*PI*(52*t+2*(1-exp(-34*t))))*exp(-16*t)
                    2 -> (noise+0.4*sin(1140*t))*exp(-20*t)
                    else -> 0.0
                }
                else -> (sin(phase+0.11*sin(34*t))+0.22*sin(2*phase))*exp(-4*t)
            }
            (21000*signal*min(1.0,t*500)*min(1.0,(0.25-t)*80)).toInt()
        }
    }
    private fun wav(file:File,rate:Int,count:Long,sample:(Long)->Int) {
        require(count in 1..2147483600L)
        DataOutputStream(file.outputStream().buffered()).use { out ->
            fun word(v:Int) { out.write(v); out.write(v ushr 8) }
            fun int(v:Int) { word(v); word(v ushr 16) }
            val bytes=(count*2).toInt()
            out.writeBytes("RIFF"); int(36+bytes); out.writeBytes("WAVEfmt "); int(16)
            word(1); word(1); int(rate); int(rate*2); word(2); word(16)
            out.writeBytes("data"); int(bytes)
            for(i in 0L until count) word(sample(i).coerceIn(-32768,32767))
        }
    }

    // Bounded page cache for long recordings. PCM is signed 16-bit little endian.
    class Samples(val file:File,val rate:Int,val offset:Long=0) : Closeable {
        val count=(file.length()-offset)/2
        private val reader=RandomAccessFile(file,"r")
        private val pages=Array(8){ByteArray(16384)}
        private val ids=LongArray(8){-1}
        operator fun get(i:Long):Int {
            if(i !in 0 until count) return 0
            val id=i/8192
            val slot=(id%8).toInt()
            val page=pages[slot]
            if(ids[slot]!=id) {
                reader.seek(offset+id*16384)
                reader.readFully(page,0,min(16384L,(count-id*8192)*2).toInt())
                ids[slot]=id
            }
            val j=(i%8192).toInt()*2
            return (page[j].toInt() and 255) or (page[j+1].toInt() shl 8)
        }
        fun peaks():List<Float> {
            require(count>0)
            val bars=IntArray(160)
            for(i in 0L until count) {
                val b=(i*160/count).toInt()
                bars[b]=max(bars[b],abs(this[i]))
            }
            val top=max(1,bars.max())
            return bars.map { sqrt(it.toFloat()/top) }
        }
        // Crossfade adjacent resampled grains. Source hops follow tempo, intra-grain
        // interpolation follows pitch, so the output length is independent of pitch.
        fun export(out:File,region:Region,tempo:Int,st:Int,cents:Int,gains:List<Int> = listOf(0,0,0)) {
            val a=frame(region.a,rate).coerceIn(0,count-1)
            val b=frame(region.b,rate).coerceIn(a+1,count)
            val hop=max(1,rate/32)
            val velocity=tempo/100.0
            val pitch=ratio(st,cents)
            val focus=Focus(rate).apply { levels(gains) }
            fun grain(center:Long,delta:Long):Double {
                val pos=(center*velocity+delta*pitch).coerceIn(0.0,(b-a-1).toDouble())
                val i=pos.toLong()
                val v=this[a+i]
                return v+(this[min(b-1,a+i+1)]-v)*(pos-i)
            }
            wav(out,rate,((b-a)/velocity).roundToLong()) { i ->
                val d=i%hop
                val blend=0.5-0.5*cos(PI*d/hop)
                focus.sample((grain(i-d,d)*(1-blend)+grain(i-d+hop,d-hop)*blend).roundToInt())
            }
        }
        override fun close()=reader.close()
    }
}
