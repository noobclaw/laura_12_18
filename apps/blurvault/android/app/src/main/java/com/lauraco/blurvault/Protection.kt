package com.lauraco.blurvault

import kotlin.math.*

data class Area(val x:Float, val y:Float, val r:Float, val b:Float, val active:Boolean=true) {
    fun contains(u:Float,v:Float) = u in x..r && v in y..b
    fun pixels(w:Int,h:Int) = intArrayOf(floor(x*w).toInt().coerceIn(0,w),
        floor(y*h).toInt().coerceIn(0,h), ceil(r*w).toInt().coerceIn(0,w),
        ceil(b*h).toInt().coerceIn(0,h))
    companion object {
        fun drag(x:Float,y:Float,u:Float,v:Float) = Area(min(x,u).coerceIn(0f,1f),
            min(y,v).coerceIn(0f,1f),max(x,u).coerceIn(0f,1f),max(y,v).coerceIn(0f,1f))
    }
}

val invoiceAreas = listOf(Area(.062f,.31f,.42f,.367f),Area(.062f,.437f,.535f,.498f))
val patterns = Regex("""[\w.+-]+@[\w.-]+\.\w{2,}|\b\d{3}-\d{2}-\d{4}\b|\+?\d[\d ().-]{6,}\d|\b[A-Z]{2,4}[- ]?\d{3,5}\b|(?:ID|SSN|Account)\s*#?\s*[\w-]{4,}""",RegexOption.IGNORE_CASE)
fun photoAreas() = listOf(
    "ABC-4821" to Area(.335f,.435f,.665f,.57f),
    "j.mercer@example.com" to Area(.08f,.80f,.56f,.865f),
    "+1 503 555 0142" to Area(.08f,.87f,.41f,.932f)
).filter { patterns.containsMatchIn(it.first) }.map { it.second }

// Find horizontal runs of high contrast character edges. Suggestions require review.
fun textBands(gray:IntArray,w:Int,h:Int):List<Area> {
    val boxes=mutableListOf<Area>()
    var start=-1
    var left=w
    var right=0
    for (y in 0..h) {
        var changes=0
        var lo=w
        var hi=0
        if(y<h) for(x in 1 until w) {
            if(abs(gray[y*w+x]-gray[y*w+x-1])>48) {
                changes++
                lo=min(lo,x)
                hi=x
            }
        }
        if(changes>=8) {
            if(start<0) start=y
            left=min(left,lo)
            right=max(right,hi)
        } else if(start>=0) {
            if(y-start in 3..max(6,h/5)) boxes+=Area.drag((left-8f)/w,(start-5f)/h,(right+8f)/w,(y+5f)/h)
            start=-1
            left=w
            right=0
        }
    }
    return boxes.take(40)
}

fun blackout(pixels:IntArray,w:Int,area:Area) {
    val (x,y,r,b)=area.pixels(w,pixels.size/w)
    for(j in y until b) pixels.fill(0xff000000.toInt(),j*w+x,j*w+r)
}

// Convolve a reduced patch with a normalized separable Gaussian kernel.
fun gaussian(src:IntArray,w:Int,h:Int,sigma:Double):IntArray {
    val radius=ceil(3*sigma).toInt()
    val weights=DoubleArray(2*radius+1){ exp(-((it-radius).toDouble().pow(2))/(2*sigma*sigma)) }
    val total=weights.sum()
    fun pass(input:IntArray,vertical:Boolean)=IntArray(src.size) { i ->
        var red=0.0
        var green=0.0
        var blue=0.0
        for(d in -radius..radius) {
            val j=if(vertical) (i/w+d).coerceIn(0,h-1)*w+i%w else i-i%w+(i%w+d).coerceIn(0,w-1)
            val c=input[j]
            val a=weights[d+radius]/total
            red+=((c ushr 16) and 255)*a
            green+=((c ushr 8) and 255)*a
            blue+=(c and 255)*a
        }
        (255 shl 24) or (red.roundToInt() shl 16) or (green.roundToInt() shl 8) or blue.roundToInt()
    }
    return pass(pass(src,false),true)
}

// Retain only JPEG decoding segments and JFIF. Reject truncated encodes.
fun stripTags(input:ByteArray):ByteArray {
    val out=java.io.ByteArrayOutputStream()
    fun octet(i:Int)=input[i].toInt() and 255
    require(octet(0)==255 && octet(1)==216)
    out.write(input,0,2)
    var i=2
    while(i<input.size) {
        require(octet(i)==255)
        val id=octet(i+1)
        if(id==0xda) {
            require(octet(input.size-2)==255 && octet(input.size-1)==217)
            out.write(input,i,input.size-i)
            return out.toByteArray()
        }
        val length=octet(i+2)*256+octet(i+3)
        require(length>=2 && length<=input.size-i-2)
        if(id !in 0xe1..0xef && id!=0xfe) out.write(input,i,length+2)
        i+=length+2
    }
    error("JPEG")
}
