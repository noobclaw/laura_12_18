package com.lauraco.roofseam

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.math.sqrt
import kotlinx.serialization.json.Json
import kotlinx.serialization.encodeToString

class EngineTest {
    @Test fun pitchAndTilt() {
        assertEquals(1.0,Pitch(0.0).rise,0.0)
        assertEquals(24.0,Pitch(25.0).rise,0.0)
        assertEquals(45.0,Pitch(12.0).angle,1e-9)
        assertEquals(sqrt(1.25),Pitch(6.0).slope,1e-9)
        assertEquals(1.5,Pitch(6.0).hip,1e-9)
        assertEquals(sqrt(6.0),Pitch(24.0).hip,1e-9)
        assertEquals(6.0,Pitch.sensor(-1/sqrt(1.25)),1e-9)
    }
    @Test fun setB() {
        val p=Plane()
        assertEquals(12,p.count)
        val expected=listOf(18,34,50,66,82,82,82,82,66,50,34,18)
        p.cuts.forEachIndexed { i,c ->
            assertEquals(i+1,c.number)
            assertEquals(expected[i].toDouble(),c.length,1e-8)
            assertEquals(i!=5 && i!=6,c.tapered)
        }
        assertEquals(664.0,p.coil*12,1e-8)
        assertEquals(46,p.clips)
        assertEquals(92.0,Job().quote().quantities.getValue("screws"),0.0)
        assertEquals(16.0,p.trim.getValue("drip"),1e-8)
        assertEquals(112*80.0/144,p.area,1e-8)
    }
    @Test fun cutsAndTrim() {
        for(w in widths) for(kind in kinds) {
            val p=Plane(kind=kind,width=163.0,coverage=w,hem=false)
            assertEquals(163.0,p.cuts.sumOf { it.right-it.left },1e-8)
            for((l,r) in p.cuts.zip(p.cuts.reversed())) {
                assertEquals(l.length,r.length,1e-8)
                assertEquals(l.start,r.end,1e-8)
                assertTrue(l.length>0)
            }
        }
        val v=Plane(kind="valley",width=160.0)
        assertEquals(82.0,v.cut(0).length,1e-8)
        assertEquals(18.0,v.cut(4).length,1e-8)
        assertEquals(160*sqrt(2.0)/12,v.trim.getValue("flashing"),1e-7)
        assertEquals(0,Plane(width=10.0).clips)
        assertFalse(Plane(width=0.0).valid)
        val equal=Plane(inset=0.0)
        assertEquals(equal.run*equal.pitch.hip,kotlin.math.hypot(equal.span,equal.height),1e-8)
        assertEquals(22.0,Plane(inset=64.0).cut(0).length,1e-8)
    }
    @Test fun shingleWasteAndRevision() {
        val p=Plane(kind="gable",width=360.0,run=360/Pitch(6.0).slope)
        var job=Job(planes=listOf(p),metal=false)
        val first=job.quote()
        assertEquals(10.0,first.waste,0.0)
        assertEquals(30.0,first.quantities.getValue("bundles"),0.0)
        assertEquals(1.0,first.quantities.getValue("underlay"),0.0)
        assertEquals(5.0,first.quantities.getValue("shield"),0.0)
        job=job.copy(revisions=listOf(first),customWaste=15.0)
        val second=job.quote()
        assertEquals(2,second.number)
        assertEquals(32.0,second.quantities.getValue("bundles"),0.0)
        assertEquals(2.0,second.quantities.getValue("underlay"),0.0)
        assertEquals(6.0,second.quantities.getValue("shield"),0.0)
        assertEquals(2.0,second.delta(first,"bundles"),0.0)
        job=job.copy(rates=job.rates+("labor" to 160.0))
        assertEquals(9000L,job.quote().total-second.total)
        assertEquals(150.0,first.rates.getValue("labor"),0.0)
        job=job.copy(metal=true,planes=job.planes+Plane(kind="shed",building=2,gauge="aluminum"))
        assertEquals(-30.0,job.quote().delta(first,"bundles"),0.0)
        assertTrue(job.quote().delta(first,"aluminum")>0)
        val restored=Json.decodeFromString<Job>(Json.encodeToString(job)).validated()
        assertEquals(first.total,restored.revisions.first().total)
        assertEquals(job.quote().total,restored.quote().total)
    }
    @Test fun allLanguages() {
        val dirs=listOf("values","values-zh-rCN","values-zh-rTW","values-es","values-de","values-fr","values-ja","values-ko","values-pt","values-it")
        assertEquals(10,languages.distinct().size)
        assertEquals(93,words.size)
        for(dir in dirs) {
            val doc=DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File("src/main/res/$dir/strings.xml"))
            val nodes=doc.getElementsByTagName("string")
            assertEquals(words.size,nodes.length)
            val keys=(0 until nodes.length).map {
                val n=nodes.item(it)
                assertTrue(n.textContent.isNotBlank())
                n.attributes.getNamedItem("name").nodeValue
            }
            assertEquals(dir,words.keys,keys.toSet())
        }
    }
}
