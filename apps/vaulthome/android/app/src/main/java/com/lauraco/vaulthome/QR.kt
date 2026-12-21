package com.lauraco.vaulthome

/** QR Model 2, version 4-L, byte mode, single Reed-Solomon block, mask 0.
 * Box codes are stable ASCII identifiers, independent of rename and room moves. */
object QR {
    const val size = 33
    private fun multiply(a:Int,b:Int):Int {
        var x=a
        var result=0
        for(i in 0..7) {
            if((b shr i) and 1 != 0) result=result xor x
            x=x shl 1
            if(x>=256) x=x xor 0x11d
        }
        return result
    }

    private fun codewords(value:String):IntArray {
        val bytes=value.toByteArray()
        require(bytes.size<=78)
        val words=IntArray(100)
        var bit=0
        fun put(n:Int,width:Int) {
            for(i in width-1 downTo 0) {
                val flag=(n ushr i) and 1
                words[bit/8]=words[bit/8] or (flag shl (7-bit%8))
                bit++
            }
        }
        put(4,4)
        put(bytes.size,8)
        bytes.forEach { put(it.toInt(),8) }
        put(0,4)
        var pad=236
        while(bit<640) { put(pad,8); pad=pad xor 253 }
        var poly=intArrayOf(1)
        var root=1
        repeat(20) {
            val next=IntArray(poly.size+1)
            poly.forEachIndexed { i,v ->
                next[i]=next[i] xor v
                next[i+1]=next[i+1] xor multiply(v,root)
            }
            poly=next
            root=multiply(root,2)
        }
        val rem=words.copyOf()
        for(i in 0 until 80) {
            val lead=rem[i]
            for(j in poly.indices) rem[i+j]=rem[i+j] xor multiply(poly[j],lead)
        }
        rem.copyInto(words,80,80,100)
        return words
    }

    fun matrix(value:String):Array<BooleanArray> {
        val words=codewords(value)
        val pixels=Array(size) { BooleanArray(size) }
        val fixed=Array(size) { BooleanArray(size) }
        fun set(x:Int,y:Int,dark:Boolean) {
            if(x in 0 until size && y in 0 until size) {
                fixed[y][x]=true
                pixels[y][x]=dark
            }
        }
        for(i in 0 until size) {
            set(6,i,i%2==0)
            set(i,6,i%2==0)
        }
        for((x,y) in listOf(3 to 3,29 to 3,3 to 29,26 to 26)) {
            val align=x==26
            val r=if(align) 2 else 4
            for(dy in -r..r) for(dx in -r..r) {
                val d=maxOf(kotlin.math.abs(dx),kotlin.math.abs(dy))
                set(x+dx,y+dy,if(align) d!=1 else d!=4 && d!=2)
            }
        }
        fun format(i:Int) = (0x77c4 shr i) and 1 != 0
        for(i in 0..5) set(8,i,format(i))
        set(8,7,format(6))
        set(8,8,format(7))
        set(7,8,format(8))
        for(i in 9..14) set(14-i,8,format(i))
        for(i in 0..7) set(size-1-i,8,format(i))
        for(i in 8..14) set(8,size-15+i,format(i))
        set(8,size-8,true)
        var right=size-1
        var up=true
        var bit=0
        while(right>0) {
            if(right==6) right--
            for(row in 0 until size) {
                val y=if(up) size-1-row else row
                for(x in right downTo right-1) {
                    if(fixed[y][x]) continue
                    val data=bit<800 && (words[bit/8] shr (7-bit%8)) and 1 != 0
                    pixels[y][x]=data xor ((x+y)%2==0)
                    bit++
                }
            }
            up=!up
            right-=2
        }
        check(bit==807)
        return pixels
    }
}
