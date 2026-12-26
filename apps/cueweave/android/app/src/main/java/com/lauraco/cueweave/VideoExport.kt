@file:androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
package com.lauraco.cueweave

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.PorterDuff
import android.media.*
import android.net.Uri
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.effect.CanvasOverlay
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.OverlayEffect
import androidx.media3.transformer.*
import kotlinx.coroutines.*
import java.io.File
import java.nio.ByteBuffer
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.abs

data class VideoInfo(val width: Int, val height: Int, val rotation: Int, val duration: Long,
                     val fps: Float, val audio: Boolean) {
    val aspect get() = if (rotation % 180 == 0) width.toFloat()/height else height.toFloat()/width
}

inline fun <T> File.extract(block: (MediaExtractor) -> T): T {
    val extractor = MediaExtractor()
    try {
        extractor.setDataSource(absolutePath)
        return block(extractor)
    } finally { extractor.release() }
}
fun MediaExtractor.track(prefix: String) = (0 until trackCount).firstOrNull {
    getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith(prefix) == true
}

object ExportIntegrityVerifier {
    fun inspect(file: File, checkFrame: Boolean = false): VideoInfo = file.extract { ex ->
        val index = requireNotNull(ex.track("video/"))
        val format = ex.getTrackFormat(index)
        val reader = MediaMetadataRetriever()
        try {
            reader.setDataSource(file.absolutePath)
            fun meta(key: Int) = reader.extractMetadata(key)
            val width = format.getInteger(MediaFormat.KEY_WIDTH)
            val height = format.getInteger(MediaFormat.KEY_HEIGHT)
            val duration = requireNotNull(meta(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull())
            require(width > 0 && height > 0 && duration > 100)
            val rotation = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            val fps = runCatching { format.getInteger(MediaFormat.KEY_FRAME_RATE).toFloat() }.getOrNull()
                ?: meta(MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE)?.toFloatOrNull()
                ?: run {
                    ex.selectTrack(index)
                    val start = ex.sampleTime
                    var last = start
                    var count = 0
                    while (count < 120 && ex.advance()) { count++; last = ex.sampleTime }
                    if (last > start) count * 1_000_000f / (last-start) else 30f
                }
            if (checkFrame) requireNotNull(reader.getFrameAtTime(duration*500, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)).recycle()
            VideoInfo(width,height,rotation,duration,fps.takeIf { it > 0 } ?: 30f,ex.track("audio/") != null)
        } finally { reader.release() }
    }
    fun verify(file: File, source: VideoInfo, expected: Float) {
        val output = inspect(file,true)
        verifyMetadata(output, source, expected)
    }
    fun verifyMetadata(output: VideoInfo, source: VideoInfo, expected: Float) {
        require(output.width > 0 && output.height > 0 && output.duration > 100)
        require(!source.audio || output.audio)
        require(abs(output.aspect - source.aspect) < 0.03f)
        require(abs(output.duration - source.duration) < 500)
        require(abs(output.fps - expected) <= 1.5f)
    }
}

object NativeFPSVideoBurnInExporter {
    suspend fun export(context: Context, source: File, project: CaptionProject, limit: Int): File = withContext(Dispatchers.IO) {
        val info = ExportIntegrityVerifier.inspect(source)
        val target = if (limit > 0) minOf(info.fps, limit.toFloat()) else info.fps
        val temp = File.createTempFile("render", ".mp4", context.cacheDir)
        val output = outputFile(context, "mp4")
        try {
            val art = CaptionArtwork(context)
            val overlay = object : CanvasOverlay(true) {
                override fun onDraw(canvas: Canvas, presentationTimeUs: Long) {
                    canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
                    val ms = presentationTimeUs/1000
                    val cue = project.timeline.cues.firstOrNull { ms >= it.startMs && ms < it.endMs } ?: return
                    art.draw(canvas, cue, project.style, ms)
                }
            }
            val effects = mutableListOf<Effect>()
            if (target < info.fps) effects.add(FrameDropEffect.createDefaultFrameDropEffect(target))
            effects.add(OverlayEffect(listOf(overlay)))
            val item = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(source)))
                .setEffects(Effects(emptyList(),effects)).build()
            withContext(Dispatchers.Main) {
                suspendCancellableCoroutine<Unit> { cont ->
                    val transformer = Transformer.Builder(context)
                        .setVideoMimeType(MimeTypes.VIDEO_H264)
                        .setAudioMimeType(MimeTypes.AUDIO_AAC)
                        .addListener(object : Transformer.Listener {
                            override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                                if (cont.isActive) cont.resume(Unit)
                            }
                            override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                                if (cont.isActive) cont.resumeWithException(exportException)
                            }
                        }).build()
                    cont.invokeOnCancellation { android.os.Handler(context.mainLooper).post { transformer.cancel() } }
                    transformer.start(item,temp.absolutePath)
                }
            }
            mux(temp, output)
            ExportIntegrityVerifier.verify(output,info,target)
            output
        } catch (e: Exception) {
            output.delete()
            throw e
        } finally { temp.delete() }
    }

    // Copy encoded samples without synthesizing timestamps or decoding a second time.
    private fun mux(input: File, output: File) = input.extract { reader ->
        val writer = MediaMuxer(output.absolutePath,MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        try {
            val tracks = listOfNotNull(requireNotNull(reader.track("video/")),reader.track("audio/"))
            val ids = tracks.associateWith { i ->
                reader.selectTrack(i)
                val f = reader.getTrackFormat(i)
                if (f.containsKey(MediaFormat.KEY_ROTATION)) writer.setOrientationHint(f.getInteger(MediaFormat.KEY_ROTATION))
                writer.addTrack(f)
            }
            writer.start()
            var data = ByteBuffer.allocateDirect(8*1024*1024)
            val info = MediaCodec.BufferInfo()
            while (reader.sampleTrackIndex >= 0) {
                data.clear()
                if (android.os.Build.VERSION.SDK_INT >= 28 && reader.sampleSize > data.capacity()) {
                    data = ByteBuffer.allocateDirect(reader.sampleSize.toInt())
                }
                val count = reader.readSampleData(data,0)
                if (count < 0) break
                val sync = reader.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0
                info.set(0,count,reader.sampleTime,if (sync) MediaCodec.BUFFER_FLAG_KEY_FRAME else 0)
                writer.writeSampleData(ids.getValue(reader.sampleTrackIndex),data,info)
                reader.advance()
            }
            writer.stop()
        } finally { writer.release() }
    }
}

fun outputFile(context: Context, ext: String) = File.createTempFile("CueWeave-", ".$ext",
    File(context.cacheDir,"exports").apply { mkdirs() })
