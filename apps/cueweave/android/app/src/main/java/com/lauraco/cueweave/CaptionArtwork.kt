package com.lauraco.cueweave

import android.content.Context
import android.graphics.*
import androidx.core.content.res.ResourcesCompat
import java.io.File
import java.util.Locale

class CaptionArtwork(context: Context) {
    private val bold = ResourcesCompat.getFont(context,R.font.inter700)
    private val medium = ResourcesCompat.getFont(context,R.font.inter500)
    private val gold = 0xFFF5B731.toInt()
    private val coral = 0xFFFF4D2E.toInt()

    fun draw(canvas: Canvas, cue: CaptionCue, style: CaptionStyle, time: Long,
             width: Float = canvas.width.toFloat(), height: Float = canvas.height.toFloat()) {
        val preset = style.preset
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = when (preset) {
                StudioPreset.CINEMA -> Typeface.create(Typeface.SERIF, Typeface.ITALIC)
                StudioPreset.MINIMAL -> medium
                else -> bold
            }
            textSize = width * style.size/460f
        }
        fun text(w: TimedWord) = if (preset == StudioPreset.BOX) w.text.uppercase(Locale.ROOT) else w.text
        val lines = mutableListOf<MutableList<TimedWord>>()
        cue.words.forEach {
            if (lines.isEmpty() || it.breakBefore) lines.add(mutableListOf())
            lines.last().add(it)
        }
        fun span(line: List<TimedWord>) = line.fold(0f) { a,w -> a + paint.measureText(text(w)) + paint.textSize*0.32f }
        paint.textSize *= minOf(1f,width*0.92f/(lines.maxOfOrNull { span(it) } ?: 1f))
        val size = paint.textSize
        val step = size*1.43f
        val rect = Paint(Paint.ANTI_ALIAS_FLAG)
        lines.forEachIndexed { i, row ->
            val y = height*style.y/100 - lines.size*step/2 + step*i
            val len = span(row)
            var x = if (preset == StudioPreset.THIRD) width*0.04f else (width-len)/2
            if (preset == StudioPreset.BOX || preset == StudioPreset.THIRD) {
                rect.color = if (preset == StudioPreset.BOX) Color.WHITE else 0xD0000000.toInt()
                canvas.drawRect(x,y,x+len,y+step,rect)
                if (preset == StudioPreset.THIRD) {
                    rect.color = coral
                    canvas.drawRect(x,y,x+size*0.09f,y+step,rect)
                }
            }
            row.forEach { w ->
                val active = time in w.startMs until w.endMs || w.isEmphasized
                val cell = paint.measureText(text(w)) + size*0.32f
                paint.color = when {
                    active && preset == StudioPreset.GOLD -> {
                        rect.color = gold
                        canvas.drawRoundRect(x,y,x+cell,y+step,size*0.23f,size*0.23f,rect)
                        Color.BLACK
                    }
                    preset == StudioPreset.BOX -> if (active) coral else Color.BLACK
                    active -> gold
                    preset == StudioPreset.CORAL -> coral
                    else -> Color.WHITE
                }
                if (paint.color != Color.BLACK && preset != StudioPreset.BOX)
                    paint.setShadowLayer(size*0.12f,0f,size*0.06f,Color.BLACK) else paint.clearShadowLayer()
                canvas.drawText(text(w),x+size*0.16f,y+step/2-(paint.ascent()+paint.descent())/2,paint)
                x += cell
            }
        }
    }

    fun shareCard(context: Context, project: CaptionProject, cue: CaptionCue, ms: Long): File {
        val bmp = Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        canvas.drawColor(0xFF101217.toInt())
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = bold; textSize = 56f; color = Color.WHITE }
        val image = context.assets.open("alpine.jpg").use { BitmapFactory.decodeStream(it) }
        if (image != null) {
            canvas.drawBitmap(image,Rect(0,image.height/4,image.width,image.height*3/4),Rect(0,180,1080,1130),paint)
            image.recycle()
        }
        canvas.drawText("CueWeave",64f,115f,paint)
        paint.color = coral
        canvas.drawRoundRect(870f,76f,1016f,100f,12f,12f,paint)
        draw(canvas,cue,project.style.copy(y=50f),ms)
        paint.textSize = 42f
        paint.color = Color.WHITE
        canvas.drawText(project.title.take(35),64f,1230f,paint)
        paint.typeface = Typeface.MONOSPACE
        paint.color = gold
        canvas.drawText(SrtVttCodec.timestamp(ms,true),64f,1300f,paint)
        val file = outputFile(context,"png")
        file.outputStream().use { check(bmp.compress(Bitmap.CompressFormat.PNG,100,it)) }
        bmp.recycle()
        return file
    }
}
