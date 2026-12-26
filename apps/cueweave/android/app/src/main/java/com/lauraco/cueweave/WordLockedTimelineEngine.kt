package com.lauraco.cueweave

import kotlinx.serialization.Serializable
import java.util.UUID

@Serializable
data class TimedWord(
    val text: String, val startMs: Long, val endMs: Long,
    val id: String = UUID.randomUUID().toString(),
    val isEmphasized: Boolean = false, val breakBefore: Boolean = false
)
@Serializable
data class CaptionCue(val words: List<TimedWord>, val id: String = UUID.randomUUID().toString()) {
    val startMs get() = words.first().startMs
    val endMs get() = words.last().endMs
    val text get() = buildString {
        words.forEachIndexed { i, w ->
            if (i > 0) append(if (w.breakBefore) '\n' else ' ')
            append(w.text)
        }
    }
}

@Serializable
enum class StudioPreset { GOLD, BOX, CINEMA, THIRD, CORAL, MINIMAL }
@Serializable
data class CaptionStyle(val preset: StudioPreset = StudioPreset.GOLD, val size: Float = 42f, val y: Float = 72f)

@Serializable
data class CaptionProject(
    val title: String, val file: String, val durationMs: Long, val fps: Float, val resolution: Int,
    val timeline: WordLockedTimelineEngine, val style: CaptionStyle = CaptionStyle(),
    val id: String = UUID.randomUUID().toString(), val exported: Boolean = false,
    val modified: Long = System.currentTimeMillis(), val wave: List<Float> = emptyList()
) {
    val demo get() = file == "demo.mp4"
    fun allowsVideo(pro: Boolean, used: Boolean) = pro || (!used && durationMs <= 60000)
}

@Serializable
data class WordLockedTimelineEngine(val cues: List<CaptionCue>) {
    val words get() = cues.flatMap { it.words }
    companion object {
        fun distribute(text: String, from: Long, to: Long): List<TimedWord> {
            val parts = text.lines().flatMap { line ->
                line.trim().split(Regex("\\s+")).filter { it.isNotBlank() }.mapIndexed { i, s -> s to (i == 0) }
            }
            require(parts.isNotEmpty() && from >= 0 && to - from >= parts.size)
            val total = parts.sumOf { it.first.codePointCount(0, it.first.length) }
            var count = 0
            var cursor = from
            return parts.mapIndexed { i, (token, line) ->
                count += token.codePointCount(0, token.length)
                val next = from + i + 1 + (to-from-parts.size)*count/total
                TimedWord(token, cursor, next, breakBefore = line && i > 0).also { cursor = next }
            }
        }
    }

    fun editWordText(cueId: String, wordId: String, newText: String) = copy(cues = cues.map { cue ->
        if (cue.id != cueId) cue else cue.copy(words = cue.words.flatMap { old ->
            if (old.id != wordId) listOf(old) else distribute(newText, old.startMs, old.endMs).mapIndexed { i, w ->
                w.copy(id = if (i == 0) old.id else w.id, isEmphasized = old.isEmphasized,
                    breakBefore = if (i == 0) old.breakBefore else w.breakBefore)
            }
        })
    })

    fun splitCue(cueId: String, atWordIndex: Int) = copy(cues = cues.flatMap { c ->
        if (c.id != cueId || atWordIndex !in 1 until c.words.size) listOf(c)
        else listOf(c.copy(words = c.words.take(atWordIndex)), CaptionCue(c.words.drop(atWordIndex)))
    })

    fun mergeCues(firstCueId: String, secondCueId: String): WordLockedTimelineEngine {
        val i = cues.indexOfFirst { it.id == firstCueId }
        if (i < 0 || cues.getOrNull(i+1)?.id != secondCueId || cues[i].endMs > cues[i+1].startMs) return this
        val list = cues.toMutableList()
        list[i] = cues[i].copy(words = cues[i].words + list.removeAt(i+1).words)
        return copy(cues = list)
    }

    fun shiftCue(cueId: String, deltaMs: Long) = copy(cues = cues.mapIndexed { i, c ->
        if (c.id != cueId) c else {
            val d = deltaMs.coerceIn((cues.getOrNull(i-1)?.endMs ?: 0L)-c.startMs,
                (cues.getOrNull(i+1)?.startMs ?: Long.MAX_VALUE)-c.endMs)
            c.copy(words = c.words.map { it.copy(startMs = it.startMs+d, endMs = it.endMs+d) })
        }
    })

    fun autoRewrap(maxCharsPerLine: Int = 24, maxLines: Int = 2): WordLockedTimelineEngine {
        val groups = mutableListOf<MutableList<TimedWord>>()
        var length = 0
        var line = 0
        words.forEach { w ->
            val prev = groups.lastOrNull()?.lastOrNull()
            val wrap = length + 1 + w.text.length > maxCharsPerLine
            if (prev == null || w.startMs - prev.endMs >= 650 || (wrap && line+1 >= maxLines)) {
                groups.add(mutableListOf())
                length = 0
                line = 0
            }
            val newLine = wrap && length > 0
            if (newLine) { line++; length = 0 }
            length += w.text.length + if (length == 0) 0 else 1
            groups.last().add(w.copy(breakBefore = newLine))
        }
        return WordLockedTimelineEngine(groups.map { CaptionCue(it) })
    }
}
