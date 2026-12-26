package com.lauraco.leafvox

import kotlinx.serialization.Serializable
import java.util.UUID

@Serializable
data class Line(val page: Int, val text: String, val x: Double = .05, val y: Double = .5, val width: Double = .9)

@Serializable
enum class SkipReason { header, footer, pageNumber, citation, manual }

@Serializable
data class Filters(val margins: Boolean = true, val numbers: Boolean = true, val citations: Boolean = true) {
    fun skips(reason: SkipReason?) = when (reason) {
        SkipReason.header, SkipReason.footer -> margins
        SkipReason.pageNumber -> numbers
        SkipReason.citation -> citations
        else -> false
    }
    companion object { val Off = Filters(false, false, false) }
}

@Serializable
data class Block(
    val page: Int, val column: Int, val original: String, val detected: SkipReason?,
    val isSkipped: Boolean = false, val skipReason: SkipReason? = null, val overrideSkip: Boolean? = null
) {
    @kotlinx.serialization.Transient
    val text = original.replace(DocumentLayoutParser.hyphen, "")
    val sentences get() = DocumentLayoutParser.sentence.findAll(text).map { it.range }.toList()
    fun filtered(filters: Filters, overrideValue: Boolean? = overrideSkip): Block {
        val skip = overrideValue ?: filters.skips(detected)
        return copy(isSkipped = skip, overrideSkip = overrideValue,
            skipReason = if (!skip) null else if (overrideValue == true) SkipReason.manual else detected)
    }
}

object DocumentLayoutParser {
    val hyphen = Regex("""(?<=\p{L})-\s*\n\s*(?=\p{L})""")
    val sentence = Regex("""[^.!?。！？]+[.!?。！？]*|[.!?。！？]+""")
    private val citation = Regex("""\[\s*\d+(?:\s*,\s*\d+)*\s*]|\([\p{L}][^()\n]{0,70},\s*\d{4}[a-z]?\)""")
    private val number = Regex("""(?i)\s*(?:page\s+)?\d+\s*""")
    private fun band(l: Line) = when {
        l.y <= .1 -> "h" + l.text.trim().lowercase()
        l.y >= .9 -> "f" + l.text.trim().lowercase()
        else -> null
    }
    fun gutter(lines: List<Line>): Double? {
        val body = lines.filter { band(it) == null && it.width < .64 }
        val bins = IntArray(100)
        for (l in body) for (i in bins.indices) if (i/100.0 in l.x..(l.x+l.width)) bins[i]++
        val split = (32..68).filter { bins[it] == 0 }.minByOrNull { kotlin.math.abs(it-50) }?.div(100.0) ?: return null
        return split.takeIf { body.any { it.x + it.width <= split } && body.any { it.x >= split } }
    }
    fun parse(input: List<Line>, filters: Filters = Filters()): List<Block> {
        val pages = input.groupBy { it.page }.toSortedMap()
        val freq = pages.values.flatMap { it.mapNotNull(::band).distinct() }.groupingBy { it }.eachCount()
        return buildList {
            for ((page, lines) in pages) {
                val split = gutter(lines)
                fun column(l: Line): Int {
                    if (split == null || band(l) != null || (l.x < split && l.x + l.width > split)) return 0
                    return if (l.x < split) 1 else 2
                }
                val ordered = lines.sortedWith(compareBy<Line> { if (it.y >= .9) 3 else column(it) }
                    .thenBy { it.y }.thenBy { it.x })
                var i = 0
                while (i < ordered.size) {
                    val l = ordered[i++]
                    val col = column(l)
                    var raw = l.text
                    val count = band(l)?.let { freq[it] } ?: 0
                    val reason = when {
                        number.matches(raw) -> SkipReason.pageNumber
                        count >= 2 && count*5 >= pages.size*2 -> if (l.y <= .1) SkipReason.header else SkipReason.footer
                        else -> null
                    }
                    while (reason == null && raw.trimEnd().endsWith("-") && i < ordered.size &&
                        column(ordered[i]) == col && band(ordered[i]) == null) raw += "\n" + ordered[i++].text
                    fun emit(value: String, why: SkipReason?) {
                        if (value.isNotEmpty()) add(Block(page, col, value, why).filtered(filters))
                    }
                    if (reason != null) { emit(raw, reason); continue }
                    var start = 0
                    for (match in citation.findAll(raw)) {
                        emit(raw.substring(start, match.range.first), null)
                        emit(match.value, SkipReason.citation)
                        start = match.range.last + 1
                    }
                    emit(raw.substring(start), null)
                }
            }
        }
    }
}

@Serializable
data class Position(val blockIndex: Int = 0, val sentenceIndex: Int = 0, val charOffset: Int = 0)

@Serializable
data class Document(
    val title: String, val format: String, val blocks: List<Block>, val sample: Boolean = false,
    val documentId: String = UUID.randomUUID().toString(), val position: Position = Position(),
    val totalListeningSeconds: Int = 0, val previewSeconds: Int = 0, val bookmarks: List<Position> = emptyList(),
    val filterSettings: Filters = Filters(), val lockedLanguage: String = "en-US", val voiceName: String? = null
) {
    val current get() = blocks[position.blockIndex]
    val pages get() = blocks.last().page
    val canPreview get() = previewSeconds < 300
    val length get() = blocks.sumOf { if (it.isSkipped) 0 else it.text.length }
    val progress get() = ((blocks.take(position.blockIndex).sumOf { if (it.isSkipped) 0 else it.text.length } +
        position.charOffset).toFloat()/length.coerceAtLeast(1)).coerceIn(0f,1f)
    fun applyFilters(f: Filters, reset: Boolean = false) = copy(filterSettings = f, blocks = blocks.map {
        it.filtered(f, if (reset || (f != filterSettings && f.skips(it.detected) != filterSettings.skips(it.detected))) null else it.overrideSkip)
    })
    fun seek(fraction: Float): Position {
        var offset = ((length-1).coerceAtLeast(0)*fraction.coerceIn(0f,1f)).toInt()
        for ((i,b) in blocks.withIndex()) if (!b.isSkipped) {
            if (offset < b.text.length) {
                val ranges = b.sentences
                val j = ranges.indexOfLast { it.first <= offset }.coerceAtLeast(0)
                return Position(i,j,ranges[j].first)
            }
            offset -= b.text.length
        }
        return Position()
    }
}

@Serializable
data class Shelf(val docs: List<Document>, val active: Int = 0, val rate: Float = 1f,
                 val language: String = "en", val defaults: Filters = Filters()) {
    val current get() = docs[active]
    val canImportFree get() = docs.count { !it.sample } < 3
    fun replacing(doc: Document) = copy(docs = docs.toMutableList().also { it[active] = doc })
}
