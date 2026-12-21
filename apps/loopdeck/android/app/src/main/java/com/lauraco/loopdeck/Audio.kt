package com.lauraco.loopdeck

import android.media.*
import android.media.audiofx.Equalizer
import android.view.Surface
import java.io.*
import java.nio.ByteOrder
import kotlin.math.*
import kotlinx.coroutines.*
import kotlin.coroutines.coroutineContext

data class Prepared(val source:File,val pcm:File?,val rate:Int,val video:Boolean,
                    val length:Double,val peaks:List<Float>) {
    fun samples()=Sound.Samples(requireNotNull(pcm),rate,if(pcm==source) 44 else 0)
    companion object {
        suspend fun load(file:File,cache:File,demo:Boolean):Prepared {
            if(demo) return Sound.Samples(file,Sound.hz,44).use {
                Prepared(file,file,Sound.hz,false,it.count.toDouble()/Sound.hz,it.peaks())
            }
            val extractor=MediaExtractor()
            val raw=File.createTempFile("mix",".pcm",cache)
            try {
                file.inputStream().use { extractor.setDataSource(it.fd) }
                val formats=(0 until extractor.trackCount).map { extractor.getTrackFormat(it) }
                val video=formats.firstOrNull { it.getString(MediaFormat.KEY_MIME)?.startsWith("video/")==true }
                val index=formats.indexOfFirst { it.getString(MediaFormat.KEY_MIME)?.startsWith("audio/")==true }
                if(index<0) {
                    raw.delete()
                    val duration=requireNotNull(video).getLong(MediaFormat.KEY_DURATION)/1e6
                    require(duration>0)
                    return Prepared(file,null,0,true,duration,List(160){0f})
                }
                extractor.selectTrack(index)
                val format=formats[index]
                val decoder=MediaCodec.createDecoderByType(requireNotNull(format.getString(MediaFormat.KEY_MIME)))
                var rate=format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                var channels=format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                var floating=false
                try {
                    decoder.configure(format,null,null,0)
                    decoder.start()
                    val info=MediaCodec.BufferInfo()
                    var eof=false
                    raw.outputStream().buffered(65536).use { output ->
                        while(true) {
                            coroutineContext.ensureActive()
                            if(!eof) {
                                val slot=decoder.dequeueInputBuffer(5000)
                                if(slot>=0) {
                                    val size=extractor.readSampleData(requireNotNull(decoder.getInputBuffer(slot)),0)
                                    eof=size<0
                                    if(eof) decoder.queueInputBuffer(slot,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                    else {
                                        decoder.queueInputBuffer(slot,0,size,extractor.sampleTime,0)
                                        extractor.advance()
                                    }
                                }
                            }
                            val id=decoder.dequeueOutputBuffer(info,5000)
                            if(id==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                                val f=decoder.outputFormat
                                rate=f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                                channels=f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                                floating=f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                                    f.getInteger(MediaFormat.KEY_PCM_ENCODING)==AudioFormat.ENCODING_PCM_FLOAT
                                require(channels in 1..32 && rate>0)
                            } else if(id>=0) {
                                if(info.size>0) {
                                    val buf=requireNotNull(decoder.getOutputBuffer(id)).order(ByteOrder.LITTLE_ENDIAN)
                                    buf.position(info.offset); buf.limit(info.offset+info.size)
                                    require(channels>0)
                                    val stride=channels*(if(floating) 4 else 2)
                                    while(buf.remaining()>=stride) {
                                        var sum=0
                                        repeat(channels){ sum+=if(floating) (buf.float.coerceIn(-1f,1f)*32767).toInt() else buf.short.toInt() }
                                        val v=sum/channels
                                        output.write(v); output.write(v ushr 8)
                                    }
                                }
                                decoder.releaseOutputBuffer(id,false)
                                if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                            }
                        }
                    }
                } finally { decoder.release() }
                return Sound.Samples(raw,rate).use {
                    Prepared(file,raw,rate,video!=null,it.count.toDouble()/rate,it.peaks())
                }
            } catch(e:Exception) { raw.delete(); throw e }
            finally { extractor.release() }
        }
    }
    fun discard() { if(source!=pcm) pcm?.delete() }
}

// Queue exact PCM ranges continuously, including the next A immediately after B.
// Only video or a failed mixer configuration needs the MediaPlayer seek monitor.
class Transport(private val scope:CoroutineScope,private val tick:(Double,Int,Boolean)->Unit) {
    private var media:MediaPlayer?=null
    private var audio:AudioTrack?=null
    private var eq:Equalizer?=null
    private var data:Prepared?=null
    private var surface:Surface?=null
    private var region=Region(0.0,1.0)
    private var loop=false
    private var running=false
    private var seeking=false
    private var writer:Job?=null
    private var previous=0L
    private var headEpoch=0L
    private var cycles=0L
    private var tempo=100
    private var pitch=1f
    @Volatile private var gains=listOf(0,0,0)
    private var startFrame=0L
    private var frames=0L
    private var initialOffset=0L
    var aspect=16f/9f
    fun prepare(p:Prepared):MediaPlayer {
        val next=MediaPlayer()
        try {
            next.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
            p.source.inputStream().use { next.setDataSource(it.fd) }
            next.prepare()
            return next
        } catch(e:Exception) { next.release(); throw e }
    }
    fun open(p:Prepared,next:MediaPlayer) {
        close()
        data=p
        media=next
        next.setSurface(surface)
        if(next.videoHeight>0) aspect=next.videoWidth.toFloat()/next.videoHeight
        next.setOnSeekCompleteListener { if(it===media) seeking=false }
        next.setOnCompletionListener { if(it===media && running && audio==null && !seeking) wrap() }
        next.setOnErrorListener { _,_,_ -> running=false; tick(0.0,0,true); true }
    }
    fun attach(target:Surface?) { surface=target; media?.setSurface(target) }
    fun detach(old:Surface?) { if(surface===old) attach(null) }
    fun preview(s:Double) {
        seeking=true
        media?.seekTo((s*1000).roundToLong(),MediaPlayer.SEEK_CLOSEST)
    }
    fun stop() {
        running=false
        eq?.release(); eq=null
        writer?.cancel(); writer=null
        val track=audio
        audio=null
        if(track!=null) {
            runCatching { track.pause(); track.flush() }
            track.release()
        }
        media?.let { if(it.isPlaying) it.pause() }
    }
    fun close() {
        stop(); media?.release(); media=null
        data?.discard(); data=null
    }
    fun tune(percent:Int,st:Int,cents:Int,levels:List<Int>) {
        tempo=percent
        pitch=ratio(st,cents).toFloat()
        gains=levels
        if(running) applyControls()
    }
    private fun applyControls() {
        val params=PlaybackParams().allowDefaults().setSpeed(tempo/100f).setPitch(pitch)
        val track=audio
        if(track!=null) {
            track.playbackParams=params
            return
        }
        media?.playbackParams=params
        if(gains.all { it==0 }) { eq?.setEnabled(false); return }
        val session=media?.audioSessionId ?: return
        val effect=eq ?: Equalizer(0,session).also { eq=it }
        val bounds=effect.bandLevelRange
        for(i in 0 until effect.numberOfBands.toInt()) {
            val band=i.toShort()
            val freq=effect.getCenterFreq(band)
            val v=gains[when { freq<400000 -> 0; freq<3500000 -> 1; else -> 2 }]
            effect.setBandLevel(band,(v*100).coerceIn(bounds[0].toInt(),bounds[1].toInt()).toShort())
        }
        effect.setEnabled(true)
    }
    fun start(pos:Double,r:Region,repeat:Boolean,stream:Boolean) {
        val p=data ?: return
        stop()
        region=r; loop=repeat
        if(stream) {
            startFrame=frame(r.a,p.rate)
            frames=frame(r.b,p.rate)-startFrame
            require(frames>0)
            initialOffset=(frame(pos,p.rate)-startFrame).coerceIn(0,frames-1)
            previous=0; headEpoch=0; cycles=0
            val track=AudioTrack.Builder().setAudioFormat(AudioFormat.Builder().setSampleRate(p.rate)
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
                .setBufferSizeInBytes(max(32768,AudioTrack.getMinBufferSize(p.rate,
                    AudioFormat.CHANNEL_OUT_MONO,AudioFormat.ENCODING_PCM_16BIT)*4))
                .setTransferMode(AudioTrack.MODE_STREAM).build()
            audio=track
            running=true; applyControls(); track.play()
            val a=startFrame
            val count=frames
            val offset=initialOffset
            writer=scope.launch(Dispatchers.IO) {
                try {
                    RandomAccessFile(requireNotNull(p.pcm),"r").use { f ->
                        val base=(if(p.source==p.pcm) 44L else 0L)+a*2
                        f.seek(base+offset*2)
                        val buffer=ByteArray(8192)
                        val focus=Focus(p.rate)
                        var left=(count-offset)*2
                        while(isActive) {
                            val size=min(left,buffer.size.toLong()).toInt()
                            f.readFully(buffer,0,size)
                            focus.levels(gains)
                            focus.process(buffer,size)
                            var sent=0
                            while(sent<size && isActive) {
                                val n=track.write(buffer,sent,size-sent,AudioTrack.WRITE_BLOCKING)
                                check(n>0)
                                sent+=n
                            }
                            left-=size
                            if(left==0L) { f.seek(base); left=count*2 }
                        }
                    }
                } catch(e:Exception) {
                    if(isActive) withContext(Dispatchers.Main) {
                        if(audio===track) tick(0.0,0,true)
                    }
                }
            }
        } else {
            preview(pos)
            running=true; applyControls(); media?.start()
        }
    }
    private fun wrap() {
        if(loop) {
            preview(region.a)
            media?.start()
            tick(region.a,1,false)
        } else tick(0.0,0,true)
    }
    fun poll() {
        if(!running) return
        val track=audio
        if(track!=null) {
            val now=Integer.toUnsignedLong(track.playbackHeadPosition)
            if(now<previous) headEpoch+=4294967296L
            previous=now
            val total=initialOffset+headEpoch+now
            val delta=total/frames-cycles
            cycles=total/frames
            tick((startFrame+total%frames).toDouble()/requireNotNull(data).rate,delta.toInt(),false)
        } else if(!seeking) {
            val pos=(media?.currentPosition ?: return)/1000.0
            if(loop && pos>=region.b) wrap() else tick(pos,0,false)
        }
    }
}
