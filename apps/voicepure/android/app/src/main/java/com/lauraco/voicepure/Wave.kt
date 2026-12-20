package com.lauraco.voicepure

import java.io.*
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.*

class WaveWriter(private val file: File, private val rate: Int, private val bits: Int = 16) : Closeable {
    private val stream = file.outputStream().buffered(65536)
    private val scale = (1 shl (bits-1))-1
    private var bytes = 0L
    init { stream.write(ByteArray(44)) }
    fun write(x: Double) {
        val v = if(x.isFinite()) (x.coerceIn(-1.0,1.0)*scale).roundToInt() else 0
        stream.write(v); stream.write(v shr 8)
        if(bits==24) stream.write(v shr 16)
        bytes += bits/8
        require(bytes<=0xffffffffL-36)
    }
    override fun close() {
        if(bytes%2==1L) stream.write(0)
        stream.close()
        val block = bits/8
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray())
            putInt((36+bytes+bytes%2).toInt()); put("WAVEfmt ".toByteArray())
            putInt(16); putShort(1); putShort(1)
            putInt(rate); putInt(rate*block); putShort(block.toShort()); putShort(bits.toShort())
            put("data".toByteArray()); putInt(bytes.toInt())
        }
        RandomAccessFile(file,"rw").use { it.write(header.array()) }
    }
}

data class Source(val raw: File, val rate: Int, val original: File? = null,
                  val video: Boolean = false, val offsetUs: Long = 0, val demo: Int? = null) {
    val samples = (raw.length()-44)/2
    val seconds = samples.toDouble()/rate
}

data class Render(val source: Source, val clean: File, val before: FloatArray, val after: FloatArray,
                  val reduction: Double, val mix: Mix)

fun generate(file: File, kind: Int): Source {
    val demo = Demo(kind)
    WaveWriter(file,44100).use { writer -> repeat(44100*12) { writer.write(demo.sample(it)) } }
    return Source(file,44100,demo=kind)
}

fun render(source: Source, file: File, mix: Mix, bits: Int = 16, check: () -> Unit = {}): Render {
    val engine = Engine(source.rate,mix)
    val hop = Engine.HOP
    val input = DoubleArray(hop)
    val output = DoubleArray(hop)
    val before = DoubleArray(144)
    val after = DoubleArray(144)
    val count = IntArray(144)
    val length = source.samples
    require(length>0)
    var read = 0L
    var written = 0L
    source.raw.inputStream().buffered(65536).use { stream ->
        DataInputStream(stream).readFully(ByteArray(44))
        WaveWriter(file,source.rate,bits).use { writer ->
            while(written<length) {
                check()
                for(i in input.indices) {
                    if(read>=length) { input[i]=0.0; continue }
                    val lo = stream.read()
                    val hi = stream.read()
                    require(hi>=0)
                    val x = (lo or (hi shl 8)).toShort()/32768.0
                    val index = (read*144/length).toInt()
                    input[i]=x
                    before[index]+=x*x
                    count[index]++
                    read++
                }
                if(engine.process(input,output)) for(y in output) {
                    if(written==length) break
                    after[(written*144/length).toInt()]+=y*y
                    writer.write(y)
                    written++
                }
            }
        }
    }
    // Compare the same quietest fifth of non-silent regions for the noise meter.
    val quiet = before.indices.filter { before[it]>1e-10 }.sortedBy { before[it]/count[it] }
    val bins = quiet.take(max(1,quiet.size/5))
    val db = 10*log10((bins.sumOf { after[it] }+1e-12)/(bins.sumOf { before[it] }+1e-12))
    fun rms(a: DoubleArray) = FloatArray(144) { sqrt(a[it]/max(1,count[it])).toFloat() }
    return Render(source,file,rms(before),rms(after),db,mix)
}
