package com.lauraco.cueweave

import android.content.Context
import android.media.*
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import java.io.File
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.roundToLong

object OfflineSpeech {
    private fun unpack(context: Context): File {
        val root = File(context.filesDir,"vosk-en-0.15")
        val assets = context.assets
        if (File(root,".ready").isFile) return root
        val source = "vosk-model-small-en-us-0.15"
        fun copy(path: String, file: File) {
            val entries = assets.list(path).orEmpty()
            if (entries.isEmpty()) {
                assets.open(path).use { input -> file.outputStream().use { input.copyTo(it) } }
            } else {
                file.mkdirs()
                for (name in entries) copy("$path/$name", File(file,name))
            }
        }
        copy(source,root)
        check(File(root,"am/final.mdl").length() > 1000000)
        File(root,".ready").createNewFile()
        return root
    }

    fun transcribe(context: Context, video: File, durationMs: Long): Pair<WordLockedTimelineEngine,List<Float>> {
        val peaks = FloatArray((durationMs*32/1000).toInt()+1)
        val words = mutableListOf<TimedWord>()
        var origin = 0L
        fun accept(json: String) {
            val list = JSONObject(json).optJSONArray("result") ?: return
            for (i in 0 until list.length()) {
                val item = list.getJSONObject(i)
                val a = maxOf(words.lastOrNull()?.endMs ?: 0L,origin+(item.getDouble("start")*1000).roundToLong())
                val b = origin+(item.getDouble("end")*1000).roundToLong()
                if (b > a) words.add(TimedWord(item.getString("word"),a,b))
            }
        }
        Model(unpack(context).absolutePath).use { model ->
            Recognizer(model,16000f).use { rec ->
                rec.setWords(true)
                video.extract { reader ->
                    val index = requireNotNull(reader.track("audio/"))
                    reader.selectTrack(index)
                    origin = reader.sampleTime.coerceAtLeast(0)/1000
                    val input = reader.getTrackFormat(index)
                    val codec = MediaCodec.createDecoderByType(requireNotNull(input.getString(MediaFormat.KEY_MIME)))
                    try {
                        codec.configure(input,null,null,0)
                        codec.start()
                        var sent = false
                        val info = MediaCodec.BufferInfo()
                        var phase = 0L
                        while (true) {
                            if (!sent) {
                                val slot = codec.dequeueInputBuffer(10000)
                                if (slot >= 0) {
                                    val data = requireNotNull(codec.getInputBuffer(slot))
                                    data.clear()
                                    val size = reader.readSampleData(data,0)
                                    sent = size < 0
                                    codec.queueInputBuffer(slot,0,size.coerceAtLeast(0),reader.sampleTime.coerceAtLeast(0),
                                        if (sent) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                                    if (!sent) reader.advance()
                                }
                            }
                            val slot = codec.dequeueOutputBuffer(info,10000)
                            if (slot < 0) continue
                            if (info.size > 0) {
                                val format = codec.outputFormat
                                val rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                                val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                                require(rate > 0 && channels > 0)
                                val bytes = requireNotNull(codec.getOutputBuffer(slot)).order(ByteOrder.nativeOrder())
                                bytes.position(info.offset)
                                bytes.limit(info.offset+info.size)
                                val floating = format.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                                    format.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                                val frames = info.size / channels / (if (floating) 4 else 2)
                                val pcm = ShortArray((frames*16000L/rate).toInt()+2)
                                var n = 0
                                var peak = 0f
                                repeat(frames) {
                                    var value = 0
                                    repeat(channels) { value += if (floating) (bytes.float*32767).toInt() else bytes.short.toInt() }
                                    value /= channels
                                    peak = maxOf(peak,abs(value)/32768f)
                                    phase += 16000L
                                    while (phase >= rate) {
                                        pcm[n++] = value.coerceIn(-32768,32767).toShort()
                                        phase -= rate
                                    }
                                }
                                val p = (info.presentationTimeUs*32/1000000).toInt()
                                if (p in peaks.indices) peaks[p] = maxOf(peaks[p],peak)
                                if (n > 0 && rec.acceptWaveForm(pcm,n)) accept(rec.result)
                            }
                            codec.releaseOutputBuffer(slot,false)
                            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                        }
                    } finally { codec.release() }
                }
                accept(rec.finalResult)
            }
        }
        require(words.isNotEmpty())
        return WordLockedTimelineEngine(listOf(CaptionCue(words))).autoRewrap() to peaks.toList()
    }
}
