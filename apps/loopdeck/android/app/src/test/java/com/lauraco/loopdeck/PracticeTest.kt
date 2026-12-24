package com.lauraco.loopdeck

import org.junit.*
import org.junit.Assert.*
import org.junit.rules.TemporaryFolder
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

class PracticeTest {
    @get:Rule val tmp=TemporaryFolder()

    @Test fun TC_LD_01() {
        assertEquals(3,demos.size)
        demos.indices.forEach { i ->
            val file=tmp.newFile()
            Sound.demo(i,file)
            assertEquals(44L+listOf(16,12,14)[i]*22050*2,file.length())
            assertEquals("RIFF",file.inputStream().use { String(it.readNBytes(4)) })
            Sound.Samples(file,Sound.hz,44).use {
                val bars=it.peaks()
                assertEquals(160,bars.size)
                assertTrue(bars.all { v -> v in 0f..1f } && bars.max()>0f)
            }
        }
    }
    @Test fun TC_LD_02() {
        val r=Region(1.0,3.0).move(true,4.0,4.0).move(false,0.0,4.0)
        assertTrue(r.a<r.b)
        assertEquals(4800L,frame(r.b,48000)-frame(r.a,48000))
        assertEquals(2.0,ratio(12,0),1e-8)
        assertEquals(0.5,ratio(-12,0),1e-8)
        assertEquals(1.02930224,ratio(0,50),1e-6)
        val focus=Focus(44100)
        assertEquals(1000,focus.sample(1000))
        focus.levels(listOf(6,0,0))
        repeat(2000) { focus.sample(1000) }
        assertEquals(1995,focus.sample(1000))
    }
    @Test fun TC_LD_03() {
        val files=mutableListOf("a","b","c")
        assertFalse(allowed(files.size,false))
        files.removeAt(1)
        assertTrue(allowed(files.size,false))
        assertTrue(allowed(100,true))
        assertEquals(48000L*3600,frame(3600.0,48000))
    }
    @Test fun TC_LD_04() {
        assertEquals(-3f,Stage(mirror=true).scaled(8f).scaleX,0f)
        assertEquals(1f,Stage().scaled(.5f).scaleX,0f)
        val r=Region(0.0,2.0).move(true,0.1,2.0).move(false,1.9,2.0)
        assertEquals(0.1,r.a,1e-9); assertEquals(1.9,r.b,1e-9)
        assertEquals(listOf(25,76,200),listOf(24,75+1,205).map(::speed))
        val ramp=Ramp(start=65)
        assertEquals(listOf(65,65,70,95,100,100),listOf(0,1,2,13,14,30).map(ramp::rate))
    }
    @Test fun TC_LD_05() {
        val m=Section("Intro",0.1,1.1,75,-2,"-2,4,1",25)
        val data=Pack("Midnight Riff",listOf(m)).bytes()
        assertEquals(listOf(m),Pack.merge(data,16.0,emptyList()))
        assertEquals(listOf(m),Pack.merge(data,16.0,listOf(m)))
        assertThrows(IllegalArgumentException::class.java) { Pack.merge(data,0.9,emptyList()) }
        val input=tmp.newFile()
        Sound.demo(0,input)
        val output=tmp.newFile()
        Sound.Samples(input,Sound.hz,44).use { it.export(output,Region(0.1,1.1),75,-2,25) }
        assertEquals(44L+29400*2,output.length())
        assertEquals("RIFF",output.inputStream().use { String(it.readNBytes(4)) })
        assertTrue(output.readBytes().drop(44).any { it.toInt()!=0 })
    }
    @Test fun parityAndLivePrices() {
        val pattern=Regex("""[\p{Sc}]\s*\d+[.,]\d{2}|\d+[.,]\d{2}\s*[\p{Sc}]""")
        val base=File("src/main")
        val xml=DocumentBuilderFactory.newInstance().newDocumentBuilder()
        val locales=listOf("","-b+zh+Hans","-b+zh+Hant","-ja","-ko","-de","-fr","-es","-pt-rBR","-it")
        locales.forEach { locale ->
            val list=xml.parse(File(base,"res/values$locale/strings.xml")).getElementsByTagName("string")
            val keys=(0 until list.length).map { i ->
                val item=list.item(i)
                assertTrue(item.textContent.isNotBlank())
                assertFalse(pattern.containsMatchIn(item.textContent))
                item.attributes.getNamedItem("name").nodeValue
            }
            assertEquals(words.keys,keys.toSet())
            assertEquals(words.size,keys.size)
        }
        val ui=File(base,"java/com/lauraco/loopdeck/Panels.kt").readText()
        assertTrue(ui.contains("formattedPrice"))
        assertFalse(pattern.containsMatchIn(ui))
    }
}
