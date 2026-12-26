package com.lauraco.cueweave

import java.util.Locale

object SrtVttCodec {
    fun timestamp(ms: Long, vtt: Boolean) = String.format(Locale.ROOT, "%02d:%02d:%02d%s%03d",
        ms/3600000, ms/60000%60, ms/1000%60, if (vtt) "." else ",", ms%1000)

    fun serialize(cues: List<CaptionCue>, vtt: Boolean) = (if (vtt) "WEBVTT\n\n" else "") +
        cues.mapIndexed { i, c ->
            val body = if (vtt) c.text.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;") else c.text
            (i+1).toString()+"\n"+timestamp(c.startMs,vtt)+" --> "+timestamp(c.endMs,vtt)+"\n"+body+"\n"
        }.joinToString("\n")

    fun parse(input: String): List<CaptionCue> {
        val source = input.removePrefix("\uFEFF").replace("\r\n","\n").replace('\r','\n')
        val vtt = source.startsWith("WEBVTT")
        val pattern = Regex((if (vtt) "(?:[0-9]{2,6}:)?" else "[0-9]{2,6}:") +
            "[0-5][0-9]:[0-5][0-9]" + (if (vtt) "\\." else ",") + "[0-9]{3}")
        fun time(s: String): Long {
            require(pattern.matches(s))
            val parts = s.split(':',',','.').map { it.toLong() }
            return parts.dropLast(1).fold(0L) { a, b -> a*60+b }*1000 + parts.last()
        }
        val result = mutableListOf<CaptionCue>()
        source.split(Regex("\n[ \t]*\n+")).forEachIndexed { index, block ->
            val lines = block.trim().lines()
            val first = lines.first()
            if (block.isBlank() || vtt && (index == 0 || first.startsWith("NOTE") || first in listOf("STYLE","REGION"))) return@forEachIndexed
            val i = if ("-->" in first) 0 else 1
            require(lines.size > i+1 && (vtt || i == 1 && first.toIntOrNull() != null))
            val fields = lines[i].trim().split(Regex("\\s+"))
            require(fields.size >= 3 && fields[1] == "-->")
            val a = time(fields[0])
            val b = time(fields[2])
            require(a >= (result.lastOrNull()?.endMs ?: 0L))
            var body = lines.drop(i+1).joinToString("\n")
            if (vtt) body = body.replace("&lt;","<").replace("&gt;",">").replace("&amp;","&")
            result.add(CaptionCue(WordLockedTimelineEngine.distribute(body,a,b)))
        }
        require(result.isNotEmpty())
        return result
    }
}
