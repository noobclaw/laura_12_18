package com.lauraco.blurvault

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.*
import org.junit.Test

class SecurityTest {
    @Test fun coordinateMappingClampsAndRoundsOutward() {
        assertArrayEquals(intArrayOf(0,21,81,100),Area.drag(.801f,1.1f,-.3f,.219f).pixels(100,100))
    }
    @Test fun blackoutMutatesOnlySelectedPixels() {
        val data=IntArray(16){-1}
        blackout(data,4,Area(.25f,.25f,.75f,.75f))
        data.indices.forEach { i ->
            assertEquals(if(i in listOf(5,6,9,10)) 0xff000000.toInt() else -1,data[i])
        }
    }
    @Test fun piiDetection() {
        for(value in listOf("me@example.net","000-12-3456","+1 503 555 0142","ABC-4821","Account # 987654321"))
            assertTrue(value,patterns.containsMatchIn(value))
        assertFalse(patterns.containsMatchIn("Total due"))
        assertEquals(3,photoAreas().size)
    }
    @Test fun stripsRealExifBlockFromJpeg() {
        val original=File("src/main/assets/Demo.jpg").readBytes()
        fun String.bytes()=toByteArray(Charsets.ISO_8859_1)
        val clean=stripTags(original)
        for(marker in listOf("Exif\u0000\u0000","Demo X1","2026:10:15")) {
            assertTrue(original.toString(Charsets.ISO_8859_1).contains(marker))
            assertFalse(clean.toString(Charsets.ISO_8859_1).contains(marker))
        }
        assertArrayEquals(original.copyOfRange(253,original.size),clean.copyOfRange(2,clean.size))
        assertArrayEquals(clean,stripTags(clean))
        assertTrue(runCatching { stripTags("bad".bytes()) }.isFailure)
    }
    @Test fun everyLanguageCoversAllKeys() {
        val directories=File("src/main/res").listFiles()!!.filter { File(it,"strings.xml").exists() }
        assertEquals(setOf("values","values-zh-rCN","values-zh-rTW","values-es","values-de",
            "values-fr","values-ja","values-ko","values-pt","values-it"),directories.map { it.name }.toSet())
        val parser=DocumentBuilderFactory.newInstance().newDocumentBuilder()
        directories.forEach { dir ->
            val nodes=parser.parse(File(dir,"strings.xml")).getElementsByTagName("string")
            assertEquals(words.size,nodes.length)
            val keys=(0 until nodes.length).map {
                assertTrue(nodes.item(it).textContent.isNotBlank())
                nodes.item(it).attributes.getNamedItem("name").nodeValue
            }
            assertEquals(dir.name,words.keys,keys.toSet())
        }
    }
}
