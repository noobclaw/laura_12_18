package com.lauraco.leafvox


import android.graphics.BitmapFactory
import android.speech.tts.Voice
import java.util.Locale
import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34],manifest = Config.NONE)
class LeafVoxTest {
    private fun blocks(name: String = "sample_layout_fixture"): List<Block> {
        val input = requireNotNull(javaClass.getResourceAsStream("/$name.json"))
        return input.bufferedReader().use { DocumentLayoutParser.parse(Json.decodeFromString<List<Line>>(it.readText())) }
    }
    private fun document() = Document("Private","PDF",blocks())
    @Test fun tc01Samples() {
        val sample = Document("Paper","PDF",blocks("attention"),true)
        assertTrue(sample.blocks.any { it.column == 2 })
        assertTrue(sample.length > 100)
        assertTrue(Shelf(listOf(sample)).canImportFree)
    }
    @Test fun tc02Columns() {
        val all = blocks()
        for (page in 1..4) {
            val visible = all.filter { it.page == page && !it.isSkipped }
            assertEquals(listOf(1,1,2,2,2),visible.map { it.column })
            assertEquals("Left algorithm  continues.Right $page.Second .",visible.joinToString("") { it.text })
        }
        val input = listOf(Line(1,"R2",.55,.7,.4),Line(1,"L1",.05,.3,.4),Line(1,"R1",.55,.2,.4),Line(1,"L2",.05,.6,.4))
        assertEquals(listOf("L1","L2","R1","R2"),DocumentLayoutParser.parse(input).map { it.text })
        assertNull(DocumentLayoutParser.gutter(listOf(Line(1,"one column"))))
    }
    @Test fun tc03Restore() {
        val d = document()
        listOf(SkipReason.header,SkipReason.footer,SkipReason.pageNumber).forEach { why ->
            assertEquals(4,d.blocks.count { it.skipReason == why && it.isSkipped })
        }
        val raw = d.applyFilters(Filters.Off)
        assertTrue(raw.blocks.none { it.isSkipped })
        assertEquals(d.blocks.map { it.original },raw.blocks.map { it.original })
        assertEquals(SkipReason.manual,raw.blocks.first().filtered(Filters.Off,true).skipReason)
        val lines = (1..5).map { Line(it,if (it <= 2) "repeat" else "part$it",0.0,.05,1.0) }
        assertEquals(2,DocumentLayoutParser.parse(lines).count { it.isSkipped })
    }
    @Test fun tc04Hyphens() {
        assertEquals(8,blocks().count { it.skipReason == SkipReason.citation })
        assertTrue(blocks().any { "algo-\nrithm" in it.original && "algorithm" in it.text })
        assertEquals(SkipReason.pageNumber,DocumentLayoutParser.parse(listOf(Line(1,"Page 10"))).single().skipReason)
    }
    @Test fun tc05LanguageLock() {
        val d = Document("Test","TXT",DocumentLayoutParser.parse(listOf(Line(1,"42. USA. 10%."))),lockedLanguage = "de-DE")
        assertEquals("de-DE",d.copy(position = d.seek(.8f)).lockedLanguage)
    }
    @Test fun tc06OfflineOnly() {
        val manifest = File("src/main/AndroidManifest.xml").readLines()
        assertTrue(manifest.single { "permission.INTERNET" in it }.contains("tools:node=\"remove\""))
        val local = Voice("local",Locale.US,300,200,false,emptySet())
        val remote = Voice("cloud",Locale.US,500,100,true,emptySet())
        val foreign = Voice("fr",Locale.FRANCE,500,100,false,emptySet())
        val pending = Voice("missing",Locale.US,500,100,false,setOf("notInstalled"))
        assertEquals(listOf(local),offlineVoices(listOf(remote,local,foreign,pending),"en-US"))
        assertTrue(offlineVoices(listOf(remote),"en-US").isEmpty())
    }
    @Test fun tc07AtomicRelaunch() {
        val dir = java.nio.file.Files.createTempDirectory("leafvox").toFile()
        val file = File(dir,"shelf.json")
        val pos = Position(1,0,4)
        val doc = document().copy(position = pos,bookmarks = listOf(pos),lockedLanguage = "ja-JP",totalListeningSeconds = 42)
        val shelf = Shelf(listOf(document(),doc),active = 1)
        LibraryStore(file).save(shelf)
        assertEquals(shelf,LibraryStore(file).read())
        file.delete(); dir.delete()
    }
    @Test fun tc08Preview() {
        assertTrue(Shelf(List(2) { document() }).canImportFree)
        assertFalse(Shelf(List(3) { document() }).canImportFree)
        assertTrue(document().copy(previewSeconds = 299).canPreview)
        assertFalse(document().copy(previewSeconds = 300).canPreview)
        assertEquals("com.lauraco.leafvox.pro",StoreManager.PRODUCT_ID)
    }
    @Test fun tc09Png() {
        val image = ShareCardRenderer.bitmap(document(),true)
        val bytes = ShareCardRenderer.png(image)
        assertArrayEquals(byteArrayOf(-119,80,78,71),bytes.take(4).toByteArray())
        val decoded = BitmapFactory.decodeByteArray(bytes,0,bytes.size)
        assertEquals(1080,decoded.width)
        assertEquals(1350,decoded.height)
        assertTrue(image.sameAs(ShareCardRenderer.bitmap(document().copy(title = "Secret"),true)))
    }
    @Test fun tc10Languages() {
        val files = File("src/main/res").walk().filter { it.name == "strings.xml" }.toList()
        assertEquals(10,files.size)
        val keys = files.map { file ->
            val elements = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).getElementsByTagName("string")
            (0 until elements.length).map { elements.item(it).attributes.getNamedItem("name").nodeValue }.toSet()
        }
        assertEquals(1,keys.distinct().size)
        assertTrue(keys.first().size >= 70)
    }
}
