package com.lauraco.rigvolt

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

class EngineTest {
    @Test fun roundTrip() {
        val cases=listOf(Triple(12.0,"8",0.33503027594),Triple(24.0,"10",0.53311851894),Triple(48.0,"14",1.34817471616))
        for((v,g,drop) in cases) {
            val x=requireNotNull(Run(voltage=v,amps=20.0,feet=10.0).solution)
            assertEquals(g,x.cable.awg)
            assertEquals(drop,x.drop,1e-8)
            assertEquals(100*drop/v,x.percent,1e-8)
            assertEquals(20*drop,x.loss,1e-8)
            assertTrue(x.percent<=3)
        }
        assertEquals("12",Run(amps=20.0,feet=10.0,critical=false).solution?.cable?.awg)
    }
    @Test fun insulationMarginAndFuses() {
        val r=Run(amps=20.0,feet=1.0)
        assertEquals("16",r.solution?.cable?.awg)
        assertEquals(25.0,requireNotNull(r.solution).limit,1e-8)
        assertEquals("14",r.copy(extra=true).solution?.cable?.awg)
        assertEquals("14",r.copy(marine=false).solution?.cable?.awg)
        val bundle=r.copy(marine=false,bundled=true)
        assertEquals(0.525,bundle.factor,1e-9)
        assertEquals("8",bundle.solution?.cable?.awg)
        val cases=listOf(Triple(20.0,25,"Blade"),Triple(30.0,40,"MRBF"),Triple(110.0,150,"ANL"),Triple(180.0,225,"Class-T"))
        for((amps,fuse,kind) in cases) {
            val x=requireNotNull(r.copy(amps=amps).solution)
            assertEquals(fuse,x.fuse)
            assertEquals(kind,x.type)
            assertTrue(x.fuse>=amps*1.25 && x.fuse<=x.limit)
        }
        assertNull(Run(amps=321.0).solution)
        assertNull(Run(amps=310.0,feet=1.0,extra=true).solution)
        assertNull(Run(amps=0.0).solution)
        assertNull(Run(amps=30.0,feet=10000.0).solution)
    }
    @Test fun winterAndSolar() {
        val r=Rig(loads=listOf(Load("AC",88.0,2.0,true),Load("DC",100.0,10.0)))
        assertEquals(1200.0,r.wh,1e-8)
        assertEquals(100.0,r.ah,1e-8)
        assertEquals(375.0,r.solar,0.0)
        assertEquals(40.0,r.mppt,0.0)
        assertEquals(36.0,r.pvMin,0.0)
        assertEquals(200.0,r.inverter,0.0)
        listOf(20,0,-10,-20).forEachIndexed { i,temp ->
            val cold=r.copy(temp=temp)
            assertEquals(listOf(1.0,0.9,0.8,0.6)[i],cold.capacity,1e-8)
            assertEquals(listOf(236.0,262.0,295.0,393.0)[i],cold.bank,0.0)
            assertEquals(temp<0,cold.blocked)
        }
        assertEquals(0.89,r.copy(temp=-1).capacity,1e-8)
        assertTrue(r.copy(temp=-1).blocked)
        val agm=r.copy(lithium=false,temp=-20,charger=50)
        assertFalse(agm.blocked)
        assertEquals(800.0,agm.bank,0.0)
        assertEquals(600.0,agm.offset,0.0)
        assertEquals(200.0,agm.solar,0.0)
        val full=agm.copy(drive=3.0,schedule=List(3){Run()})
        assertEquals(0.0,full.solar,0.0)
        assertEquals(5,full.runs.size)
        assertNull(full.runs[0].solution)
        assertFalse(full.canSave(false))
        assertTrue(full.canSave(true))
    }
    @Test fun savedCircuitsAreSnapshots() {
        val initial=Rig().runs
        val r=Rig(voltage=48.0,schedule=initial)
        assertEquals(96.0,r.runs[0].voltage,0.0)
        assertEquals(initial[3].amps/4,r.runs[3].amps,1e-9)
        val restored=Json.decodeFromString<Rig>(Json.encodeToString(r))
        assertEquals(12.0,restored.schedule[3].voltage,0.0)
        assertEquals(initial[3].amps,restored.schedule[3].amps,1e-9)
        assertTrue(restored.schedule.all { it.solution!=null })
    }
    @Test fun everyLocale() {
        val dirs=listOf("","-zh-rCN","-zh-rTW","-es","-de","-fr","-ja","-ko","-pt","-it")
        assertEquals(10,languages.toSet().size)
        assertEquals(80,words.size)
        for(dir in dirs) {
            val f=File("src/main/res/values$dir/strings.xml")
            val nodes=DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(f).getElementsByTagName("string")
            val names=(0 until nodes.length).map { i ->
                val node=nodes.item(i)
                assertTrue(node.textContent.isNotBlank())
                node.attributes.getNamedItem("name").nodeValue
            }
            assertEquals(words.size,nodes.length)
            assertEquals(words.keys,names.toSet())
        }
    }
}
