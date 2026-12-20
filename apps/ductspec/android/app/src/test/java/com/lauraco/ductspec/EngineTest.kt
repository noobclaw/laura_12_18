package com.lauraco.ductspec

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

class EngineTest {
    private val pt = PT(File("src/main/assets/pt.csv").readText())
    @Test fun dualGlide() {
        val b = requireNotNull(pt.at("R-454B",118.0))
        assertTrue(b.bubble < b.dew)
        assertEquals(42.089,b.bubble,0.01)
        assertEquals(44.756,b.dew,0.01)
        assertEquals(2.667,b.glide,0.01)
        assertNotEquals(b.glide,pt.at("R-454B",50.0)?.glide ?: 0.0,0.01)
        assertEquals(10.99,requireNotNull(pt.at("R-407C",70.0)).glide,0.02)
        assertNull(pt.at("R-454B",600.0))
        assertNull(pt.at("R-32",Double.NaN))
        assertNull(pt.pressure("R-22",300.0,true))
    }
    @Test fun saturationAndInversion() {
        val anchors = listOf(113.3,120.95,118.79,68.55,35.05,86.90,80.24)
        for((i,f) in fluids.withIndex()) {
            assertEquals(anchors[i],requireNotNull(pt.pressure(f,40.0,false)),0.03)
            for(dew in listOf(false,true)) for(x in listOf(-20.0,12.4,40.0,85.2,130.0)) {
                val sea = requireNotNull(pt.pressure(f,x,dew))
                val local = requireNotNull(pt.pressure(f,x,dew,5000.0))
                assertEquals(2.47,local-sea,0.03)
                val pair = requireNotNull(pt.at(f,local,5000.0))
                assertEquals(x,if(dew) pair.dew else pair.bubble,0.0001)
                assertTrue(pair.glide >= 0)
            }
        }
        assertEquals(40.0,requireNotNull(pt.at("R-410A",118.36)).dew,0.02)
        assertEquals(40.0,requireNotNull(pt.at("R-32",120.95)).bubble,0.02)
    }
    @Test fun chargeAndAir() {
        val v = defaults.toMutableMap()
        val c = requireNotNull(Charge.solve(pt,fluids[0],v,false,0.0))
        assertEquals(12.2444,c.sh,0.001)
        assertEquals(10.0,c.sc,0.001)
        assertEquals("optimal",c.zone)
        v["liquid"]=97.0
        assertEquals("under",Charge.solve(pt,fluids[0],v,false,0.0)?.zone)
        v["suction"]=49.0
        val fixed = requireNotNull(Charge.solve(pt,fluids[0],v,true,0.0))
        assertEquals(13.0,fixed.shTarget,0.001)
        assertEquals("over",fixed.zone)
        assertTrue(requireNotNull(Air.solve(v)).passes)
        v["flow"]=800.0
        assertFalse(requireNotNull(Air.solve(v)).passes)
        assertEquals(18.0,scale("air",1).base(10.0),0.00001)
        assertEquals(32.0,scale("supply",1).base(0.0),0.00001)
    }
    @Test fun huebscherAndReverse() {
        assertEquals(15.23375,Duct.equivalent(20.0,10.0),0.0001)
        val v=defaults.toMutableMap()
        val d=requireNotNull(Duct.solve(v,"size",false,false))
        assertEquals(15.42446,d.diameter,0.0001)
        assertEquals(2.0,d.width/d.height,0.0001)
        assertTrue(requireNotNull(Duct.solve(v,"size",true,false)).diameter>d.diameter)
        v["width"]=d.width
        v["height"]=d.height
        v["diameter"]=d.diameter
        for(mode in listOf("rect","round")) {
            val rev=requireNotNull(Duct.solve(v,mode,false,true))
            assertEquals(0.08,rev.friction,0.000001)
            assertTrue(rev.noisy)
        }
        assertEquals(864.0,requireNotNull(Duct.solve(defaults,"rect",false,false)).speed,0.01)
        v["flow"]=0.0
        assertNull(Duct.solve(v,"size",false,false))
    }
    @Test fun translations() {
        val suffixes=listOf("","-b+zh+Hans","-b+zh+Hant","-ja","-ko","-de","-fr","-es","-pt-rBR","-it")
        fun read(suffix:String):Map<String,String> {
            val file=File("src/main/res/values$suffix/strings.xml")
            val nodes=DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).getElementsByTagName("string")
            return (0 until nodes.length).associate {
                val n=nodes.item(it)
                n.attributes.getNamedItem("name").nodeValue to n.textContent
            }.also { assertEquals(nodes.length,it.size) }
        }
        fun formats(value:String) = Regex("""%(?:\d+\$)?[-+0-9.]*[a-zA-Z@%]""").findAll(value).map { it.value }.sorted().toList()
        val en=read("")
        assertEquals(words.keys,en.keys)
        assertEquals(10,languages.toSet().size)
        for(s in suffixes) {
            val localized=read(s)
            assertEquals(s,en.keys,localized.keys)
            for((k,v) in localized) {
                assertTrue(s+k,v.isNotBlank())
                assertEquals(s+k,formats(en.getValue(k)),formats(v))
            }
        }
    }
}
