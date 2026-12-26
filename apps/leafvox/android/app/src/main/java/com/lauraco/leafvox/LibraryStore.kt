package com.lauraco.leafvox


import android.content.Context
import android.util.AtomicFile
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File

class LibraryStore(file: File) {
    private val atomic = AtomicFile(file)
    @Synchronized fun read(): Shelf? {
        if (!atomic.baseFile.exists() && !File(atomic.baseFile.path + ".bak").exists()) return null
        return Json.decodeFromString<Shelf>(atomic.readFully().decodeToString())
    }
    @Synchronized fun save(shelf: Shelf) {
        val bytes = Json.encodeToString(shelf).encodeToByteArray()
        val stream = atomic.startWrite()
        try {
            stream.write(bytes)
            atomic.finishWrite(stream)
        } catch (e: Exception) {
            atomic.failWrite(stream)
            throw e
        }
    }
    companion object {
        fun initial(context: Context): Shelf {
            val lines = context.assets.open("attention.json").bufferedReader().use { Json.decodeFromString<List<Line>>(it.readText()) }
            val guide = listOf(
                Line(1,"Import a paper, scan a page, or paste text. Documents stay on this device."),
                Line(1,"Tap any passage to play it. Open Smart Layout to hear a skipped citation or running header."),
                Line(2,"Select a local voice before a flight. The reading language stays locked to this document, even on numbers."),
                Line(2,"Save a bookmark beside the playback controls. Hold the bookmark to jump back.")
            )
            return Shelf(listOf(
                Document("Attention Is All You Need (Excerpt)","PDF",DocumentLayoutParser.parse(lines),true),
                Document("Offline Reading Guide","TXT",DocumentLayoutParser.parse(guide),true)
            ))
        }
    }
}
