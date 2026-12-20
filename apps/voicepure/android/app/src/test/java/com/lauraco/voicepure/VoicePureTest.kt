package com.lauraco.voicepure

import org.junit.Test
import org.junit.Assert.*
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.math.*

class VoicePureTest {
    @Test fun realNoiseReduction() {
        val n=256*320
        val engine=Engine(44100,Mix(100.0,4.0,40.0,0.0,60))
        var seed=43L
        fun random(): Double {
            seed=seed*16807%2147483647
            return seed/1073741823.5-1
        }
        val voice=DoubleArray(n)
        val noisy=DoubleArray(n+3*256)
        val pink=DoubleArray(8)
        for(i in voice.indices) {
            val t=2*PI*i/44100
            voice[i]=0.18*sin(440*t)+0.12*sin(1200*t)
            pink[min(7,Integer.numberOfTrailingZeros(i+1))]=random()
            noisy[i]=voice[i]+0.24*random()+0.025*pink.sum()+0.18*sin(60*t)
        }
        val clean=DoubleArray(n)
        val out=DoubleArray(256)
        var written=0
        for(start in noisy.indices step 256) {
            if(engine.process(noisy.copyOfRange(start,start+256),out)) {
                out.copyInto(clean,written)
                written+=out.size
            }
        }
        assertEquals(n,written)
        val signal=voice.sumOf { it*it }
        fun snr(pcm: DoubleArray): Double {
            val error=voice.indices.sumOf { val e=pcm[it]-voice[it]; e*e }
            return 10*log10(signal/error)
        }
        val improvement=snr(clean)-snr(noisy)
        assertTrue("SNR gain $improvement dB",improvement>=8.0)
        for(freq in listOf(440,1200)) {
            val dot=voice.indices.sumOf { clean[it]*sin(2*PI*freq*it/44100) }
            assertTrue(2*dot/n>0.8*(if(freq==440) 0.18 else 0.12))
        }
    }

    @Test fun validWav() {
        for(bits in listOf(16,24)) {
            val file=File.createTempFile("voicepure",".wav")
            try {
                val demo=Demo(1)
                WaveWriter(file,44100,bits).use { writer -> repeat(1024) { writer.write(demo.sample(it)) } }
                val b=file.readBytes()
                assertEquals(44+1024*bits/8,b.size)
                assertEquals("RIFF",String(b,0,4))
                assertEquals("WAVEfmt ",String(b,8,8))
                assertEquals("data",String(b,36,4))
                assertEquals(bits,b[34].toInt())
                assertEquals(1,b[20].toInt())
            } finally { file.delete() }
        }
    }

    @Test fun partialHopAndDemoRendering() {
        val raw=File.createTempFile("voicepure-raw",".wav")
        val clean=File.createTempFile("voicepure-clean",".wav")
        try {
            for(kind in 0..2) {
                val demo=Demo(kind)
                val copy=Demo(kind)
                WaveWriter(raw,44100).use { writer ->
                    repeat(4097) {
                        val sample=demo.sample(it)
                        assertEquals(sample,copy.sample(it),0.0)
                        writer.write(sample)
                    }
                }
                val result=render(Source(raw,44100),clean,presets[kind])
                assertTrue(result.reduction.isFinite())
                assertFalse(result.before.contentEquals(result.after))
                assertEquals(44L+4097*2,clean.length())
                assertEquals("RIFF",String(clean.readBytes(),0,4))
            }
        } finally { raw.delete(); clean.delete() }
    }

    @Test fun allLocales() {
        val qualifiers=listOf("","-zh-rCN","-zh-rTW","-es","-de","-fr","-ja","-ko","-pt","-it")
        assertEquals(10,qualifiers.toSet().size)
        val parser=DocumentBuilderFactory.newInstance().newDocumentBuilder()
        for(q in qualifiers) {
            val list=parser.parse(File("src/main/res/values$q/strings.xml")).getElementsByTagName("string")
            val keys=(0 until list.length).map {
                val node=list.item(it)
                assertTrue(node.textContent.isNotBlank())
                node.attributes.getNamedItem("name").nodeValue
            }
            assertEquals(keys.size,keys.toSet().size)
            assertEquals(words.keys,keys.toSet())
        }
    }
}
