package com.lauraco.cueweave

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.encodeToString
import org.junit.Assert.*
import org.junit.Test

class CueWeaveTest {
    @Serializable
    data class Corpus(val cues: List<CaptionCue>, val srt: String, val vtt: String)
    private val corpus = Json.decodeFromString<Corpus>(
        requireNotNull(javaClass.getResourceAsStream("/sample_captions_fixture.json")).bufferedReader().use { it.readText() }
    )
    private val engine = WordLockedTimelineEngine(corpus.cues)
    private val demo = CaptionProject("Demo","demo.mp4",45000,60f,1080,engine)

    @Test fun tc01Demo() {
        assertTrue(demo.demo)
        assertEquals("WITHOUT",engine.words.single { 12480L in it.startMs until it.endMs }.text)
        assertEquals(6,StudioPreset.entries.size)
        val codec = Json { encodeDefaults = true }
        assertEquals(demo,codec.decodeFromString<CaptionProject>(codec.encodeToString(demo)))
    }

    @Test fun tc02EditsKeepEveryAnchor() {
        for (cue in engine.cues) for (old in cue.words) {
            for (text in listOf("Corrected!","two words","Café 東京 ✨")) {
                val changed = engine.editWordText(cue.id,old.id,text)
                assertEquals(engine.words.filterNot { it.id == old.id },
                    changed.words.filter { it.endMs <= old.startMs || it.startMs >= old.endMs })
                val parts = changed.words.filter { it.startMs >= old.startMs && it.endMs <= old.endMs }
                assertEquals(old.startMs,parts.first().startMs)
                assertEquals(old.endMs,parts.last().endMs)
                assertEquals(old.id,parts.first().id)
                assertEquals(text,parts.joinToString(" ") { it.text })
                assertTrue(parts.all { it.endMs > it.startMs && it.isEmphasized == old.isEmphasized })
                assertTrue(parts.zipWithNext().all { (a,b) -> a.endMs == b.startMs })
            }
        }
        assertThrows(IllegalArgumentException::class.java) { WordLockedTimelineEngine.distribute("a b",0,1) }
        assertThrows(IllegalArgumentException::class.java) { WordLockedTimelineEngine.distribute(" ",0,100) }
    }

    @Test fun tc03SplitMerge() {
        engine.cues.forEachIndexed { i,c ->
            for (index in 1 until c.words.size) {
                val split = engine.splitCue(c.id,index)
                assertEquals(engine.cues.size+1,split.cues.size)
                assertEquals(engine.words,split.words)
                assertTrue(split.cues.zipWithNext().all { (a,b) -> a.endMs <= b.startMs })
                assertEquals(engine,split.mergeCues(c.id,split.cues[i+1].id))
            }
            assertEquals(engine,engine.splitCue(c.id,0))
        }
        assertEquals(engine,engine.mergeCues("c1","c3"))
    }

    @Test fun tc03RewrapAndClamp() {
        for (length in 18..42) for (lines in 1..2) {
            val out = engine.autoRewrap(length,lines)
            fun anchors(track: WordLockedTimelineEngine) = track.words.map { Triple(it.id,it.startMs,it.endMs) }
            assertEquals(anchors(engine),anchors(out))
            assertTrue(out.cues.all { it.text.lines().size <= lines && it.text.lines().all { l -> l.length <= length } })
        }
        assertEquals(engine.cues[0].endMs,engine.shiftCue("c1",Long.MIN_VALUE).cues[1].startMs)
        assertEquals(engine.cues[2].startMs,engine.shiftCue("c1",Long.MAX_VALUE).cues[1].endMs)
    }

    @Test fun tc04Utf8() {
        for (vtt in listOf(false,true)) {
            val source = if (vtt) corpus.vtt else corpus.srt
            val parsed = SrtVttCodec.parse("\uFEFF"+source.replace("\n","\r\n"))
            assertEquals(1250L,parsed.first().startMs)
            assertEquals(3800L,parsed.first().endMs)
            assertEquals("Café 東京\n你好 세계",parsed.first().text)
            assertEquals(source,SrtVttCodec.serialize(parsed,vtt))
        }
        val sample = "WEBVTT\n\n00:01.000 --> 00:03.000 align:start\nA &amp; B\n"
        assertEquals("A & B",SrtVttCodec.parse(sample).single().text)
        assertThrows(IllegalArgumentException::class.java) { SrtVttCodec.parse(corpus.srt+"\n"+corpus.srt) }
        assertThrows(IllegalArgumentException::class.java) { SrtVttCodec.parse(corpus.srt.replace(',', '.')) }
        assertThrows(IllegalArgumentException::class.java) { SrtVttCodec.parse("WEBVTT\n\n") }
    }

    @Test fun tc05RotationAndRates() {
        for (fps in listOf(24f,25f,30f,60f)) {
            val info = VideoInfo(1920,1080,90,1000,fps,true)
            assertEquals(9f/16f,info.aspect,0.001f)
            assertEquals(16f/9f,info.copy(rotation=180).aspect,0.001f)
            assertEquals(fps,info.fps,0f)
            ExportIntegrityVerifier.verifyMetadata(info.copy(width=1080,height=1920,rotation=0),info,fps)
            listOf(info.copy(width=0),info.copy(height=0),info.copy(duration=0),info.copy(audio=false),
                info.copy(rotation=0),info.copy(fps=12f)).forEach { bad ->
                assertThrows(IllegalArgumentException::class.java) {
                    ExportIntegrityVerifier.verifyMetadata(bad,info,fps)
                }
            }
        }
    }

    @Test fun tc06Limits() {
        assertTrue(demo.copy(durationMs=60000).allowsVideo(false,false))
        assertFalse(demo.allowsVideo(false,true))
        assertFalse(demo.copy(durationMs=60001).allowsVideo(false,false))
        assertTrue(demo.copy(durationMs=60001).allowsVideo(true,true))
    }
}
