package com.lauraco.voicepure

import android.content.Context
import android.media.*
import android.net.Uri
import java.io.*
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlinx.coroutines.ensureActive
import kotlin.coroutines.coroutineContext
import kotlin.math.*

private fun MediaExtractor.track(type: String) = (0 until trackCount).firstOrNull {
    getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith(type)==true
}

private fun MediaFormat.int(key: String, fallback: Int) = if(containsKey(key)) getInteger(key) else fallback
private fun MediaFormat.rate() = getInteger(MediaFormat.KEY_SAMPLE_RATE).also { require(it in 8000..192000) }

private fun WaveWriter.unpack(bytes: ByteBuffer, format: MediaFormat) {
    bytes.order(ByteOrder.LITTLE_ENDIAN)
    val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
    require(channels in 1..32)
    val encoding = format.int(MediaFormat.KEY_PCM_ENCODING,AudioFormat.ENCODING_PCM_16BIT)
    val width = when(encoding) {
        AudioFormat.ENCODING_PCM_16BIT -> 2
        AudioFormat.ENCODING_PCM_FLOAT -> 4
        AudioFormat.ENCODING_PCM_8BIT -> 1
        21 -> 3 // ENCODING_PCM_24BIT_PACKED
        22 -> 4 // ENCODING_PCM_32BIT
        else -> error("PCM")
    }
    while(bytes.remaining()>=channels*width) {
        var x = 0.0
        repeat(channels) {
            x += when(encoding) {
                AudioFormat.ENCODING_PCM_FLOAT -> bytes.float.toDouble()
                AudioFormat.ENCODING_PCM_8BIT -> ((bytes.get().toInt() and 255)-128)/128.0
                21 -> ((bytes.short.toInt() and 65535) or (bytes.get().toInt() shl 16))/8388608.0
                22 -> bytes.int/2147483648.0
                else -> bytes.short/32768.0
            }
        }
        write(x/channels)
    }
}

suspend fun decode(context: Context, uri: Uri, dir: File): Source {
    val local = File(dir,"input.media")
    requireNotNull(context.contentResolver.openInputStream(uri)).use { src ->
        local.outputStream().use { src.copyTo(it) }
    }
    val raw = File(dir,"original.wav")
    val extractor = MediaExtractor()
    var decoder: MediaCodec? = null
    var writer: WaveWriter? = null
    try {
        extractor.setDataSource(local.path)
        val video = extractor.track("video/")!=null
        val track = requireNotNull(extractor.track("audio/"))
        val format = extractor.getTrackFormat(track)
        extractor.selectTrack(track)
        val offset = max(0L,extractor.sampleTime)
        val mime = requireNotNull(format.getString(MediaFormat.KEY_MIME))
        var rate = format.rate()
        if(mime==MediaFormat.MIMETYPE_AUDIO_RAW) {
            val sink = WaveWriter(raw,rate)
            writer = sink
            val buffer = ByteBuffer.allocateDirect(1024*1024)
            while(true) {
                coroutineContext.ensureActive()
                buffer.clear()
                val length = extractor.readSampleData(buffer,0)
                if(length<0) break
                buffer.position(0); buffer.limit(length)
                sink.unpack(buffer,format)
                if(!extractor.advance()) break
            }
        } else {
            val codec = MediaCodec.createDecoderByType(mime)
            decoder = codec
            codec.configure(format,null,null,0)
            codec.start()
            val info = MediaCodec.BufferInfo()
            var end = false
            var idle = 0
            while(true) {
                coroutineContext.ensureActive()
                require(idle++<1500)
                val index = if(end) -1 else codec.dequeueInputBuffer(5000)
                if(index>=0) {
                    val buffer = requireNotNull(codec.getInputBuffer(index))
                    val length = extractor.readSampleData(buffer,0)
                    end = length<0
                    codec.queueInputBuffer(index,0,max(0,length),if(end) 0L else extractor.sampleTime,
                        if(end) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                    if(!end) extractor.advance()
                    idle = 0
                }
                val out = codec.dequeueOutputBuffer(info,5000)
                if(out>=0) {
                    idle = 0
                    if(info.size>0) {
                        val fmt = codec.getOutputFormat(out)
                        if(writer==null) { rate=fmt.rate(); writer=WaveWriter(raw,rate) }
                        require(fmt.rate()==rate)
                        requireNotNull(writer).unpack(requireNotNull(codec.getOutputBuffer(out)),fmt)
                    }
                    codec.releaseOutputBuffer(out,false)
                    if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
        }
        writer?.close()
        writer = null
        require(raw.length()>44)
        return Source(raw,rate,local,video,offset)
    } finally {
        decoder?.release()
        extractor.release()
        writer?.close()
    }
}

// Feed interleaved mono PCM16 to the system AAC encoder. Video samples stay compressed.
suspend fun encode(render: Render, target: File, video: Boolean, strip: Boolean) {
    val source = render.source
    val rate = source.rate
    val mime = MediaFormat.MIMETYPE_AUDIO_AAC
    val format = MediaFormat.createAudioFormat(mime,rate,1).apply {
        setInteger(MediaFormat.KEY_AAC_PROFILE,MediaCodecInfo.CodecProfileLevel.AACObjectLC)
        setInteger(MediaFormat.KEY_BIT_RATE,min(128000,rate*3))
    }
    val extractor = MediaExtractor()
    var muxer: MediaMuxer? = null
    var encoder: MediaCodec? = null
    try {
        val mux = MediaMuxer(target.path,MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        muxer = mux
        var picture = -1
        var capacity = 0
        if(video) {
            val path = requireNotNull(source.original).path
            extractor.setDataSource(path)
            val id = requireNotNull(extractor.track("video/"))
            extractor.selectTrack(id)
            val fmt = extractor.getTrackFormat(id)
            capacity = fmt.int(MediaFormat.KEY_MAX_INPUT_SIZE,8*1024*1024).coerceIn(1024*1024,32*1024*1024)
            mux.setOrientationHint(fmt.int(MediaFormat.KEY_ROTATION,0))
            picture = mux.addTrack(fmt)
            if(!strip) {
                val reader = MediaMetadataRetriever()
                try {
                    reader.setDataSource(path)
                    val geo = reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_LOCATION).orEmpty()
                    Regex("""([+-][0-9.]+)([+-][0-9.]+)""").find(geo)?.let {
                        val lat = it.groupValues[1].toFloatOrNull()
                        val lon = it.groupValues[2].toFloatOrNull()
                        if(lat!=null && lon!=null && abs(lat)<=90 && abs(lon)<=180) mux.setLocation(lat,lon)
                    }
                } finally { reader.release() }
            }
        }
        val codec = MediaCodec.createEncoderByType(mime)
        encoder = codec
        codec.configure(format,null,null,MediaCodec.CONFIGURE_FLAG_ENCODE)
        codec.start()
        val info = MediaCodec.BufferInfo()
        var audio = -1
        var frames = 0L
        var end = false
        var idle = 0
        val offset = if(video) source.offsetUs else 0L
        DataInputStream(render.clean.inputStream().buffered()).use { input ->
            input.readFully(ByteArray(44))
            val chunk = ByteArray(4096)
            while(true) {
                coroutineContext.ensureActive()
                require(idle++<1500)
                val index = if(end) -1 else codec.dequeueInputBuffer(5000)
                if(index>=0) {
                    val buffer = requireNotNull(codec.getInputBuffer(index))
                    val size = minOf(buffer.remaining()/2,chunk.size/2,(source.samples-frames).coerceAtMost(2048).toInt())*2
                    end = size==0
                    input.readFully(chunk,0,size)
                    buffer.put(chunk,0,size)
                    codec.queueInputBuffer(index,0,size,frames*1000000/rate,
                        if(end) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                    frames += size/2
                    idle = 0
                }
                val out = codec.dequeueOutputBuffer(info,5000)
                if(out==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    audio = mux.addTrack(codec.outputFormat)
                    mux.start()
                } else if(out>=0) {
                    idle = 0
                    if(info.size>0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG==0 && info.presentationTimeUs>=0) {
                        info.presentationTimeUs += offset
                        mux.writeSampleData(audio,requireNotNull(codec.getOutputBuffer(out)),info)
                    }
                    codec.releaseOutputBuffer(out,false)
                    if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM!=0) break
                }
            }
        }
        if(video) {
            var buffer = ByteBuffer.allocateDirect(capacity)
            while(extractor.sampleTime>=0) {
                coroutineContext.ensureActive()
                if(android.os.Build.VERSION.SDK_INT>=28 && extractor.sampleSize>buffer.capacity()) {
                    require(extractor.sampleSize<=64*1024*1024)
                    buffer=ByteBuffer.allocateDirect(extractor.sampleSize.toInt())
                }
                buffer.clear()
                val size = extractor.readSampleData(buffer,0)
                if(size<0) break
                val flags = if(extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC!=0) MediaCodec.BUFFER_FLAG_KEY_FRAME else 0
                info.set(0,size,extractor.sampleTime,flags)
                mux.writeSampleData(picture,buffer,info)
                if(!extractor.advance()) break
            }
        }
        mux.stop()
    } finally {
        encoder?.release()
        extractor.release()
        muxer?.release()
    }
}
