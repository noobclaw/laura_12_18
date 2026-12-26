package com.lauraco.leafvox


import android.content.Intent
import android.graphics.*
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.res.stringResource as tr
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File

object ShareCardRenderer {
    fun bitmap(doc: Document,hidden: Boolean): Bitmap {
        val image = Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
        val canvas = Canvas(image)
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG)
        paint.shader = LinearGradient(0f,0f,1080f,1350f,0xff19554a.toInt(),0xff0d312b.toInt(),Shader.TileMode.CLAMP)
        canvas.drawRect(0f,0f,1080f,1350f,paint)
        paint.shader = null
        paint.color = 0x50ffcd83
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 2f
        repeat(40) {
            val u = it/40f
            canvas.drawPath(Path().apply {
                moveTo(370f,1350f)
                cubicTo(370f+700*u,970f,1080f-700*u,1030f+u*420,1080f,840f)
            },paint)
        }
        paint.style = Paint.Style.FILL
        paint.color = 0xfff7f4ec.toInt()
        paint.typeface = Typeface.create(Typeface.SERIF,Typeface.BOLD)
        paint.textSize = 58f
        canvas.drawText("LeafVox",84f,152f,paint)
        canvas.drawLine(84f,205f,996f,205f,paint)
        val percent = (doc.progress*100).toInt().toString()+"%"
        val quote = if (hidden) percent else "“"+doc.current.text.take(180)+"”"
        paint.textSize = if (hidden) 160f else 59f
        paint.typeface = Typeface.SERIF
        val layout = StaticLayout.Builder.obtain(quote,0,quote.length,paint,912)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL).setMaxLines(9).build()
        canvas.save()
        canvas.translate(84f,320f)
        layout.draw(canvas)
        canvas.restore()
        paint.textSize = 37f
        paint.typeface = Typeface.DEFAULT_BOLD
        if (!hidden) canvas.drawText(doc.title.take(38),84f,1060f,paint)
        canvas.drawText(if (hidden) "LeafVox" else "$percent   ·   "+doc.current.page+" / "+doc.pages,84f,1220f,paint)
        paint.color = 0x55ffffff
        canvas.drawRect(84f,1110f,996f,1120f,paint)
        paint.color = 0xffd9822b.toInt()
        canvas.drawRect(84f,1110f,84f+912f*doc.progress,1120f,paint)
        return image
    }
    fun png(image: Bitmap): ByteArray = ByteArrayOutputStream().use {
        check(image.compress(Bitmap.CompressFormat.PNG,100,it)); it.toByteArray()
    }
}
@Composable fun SharePanel(doc: Document,activity: MainActivity,close: ()->Unit) {
    var hidden by remember { mutableStateOf(false) }
    val snapshot = remember { doc }
    val image = remember(hidden) { ShareCardRenderer.bitmap(snapshot,hidden) }
    AlertDialog(onDismissRequest = close,text = {
        Column {
            Image(image.asImageBitmap(),null,Modifier.fillMaxWidth().heightIn(max = 390.dp))
            Row {
                Text(tr(R.string.hide),Modifier.weight(1f))
                Switch(checked = hidden,onCheckedChange = { hidden = it })
            }
        }
    },confirmButton = {
        TextButton(onClick = {
            val dir = File(activity.cacheDir,"exports").apply { mkdirs() }
            val file = File(dir,if (hidden) "progress.png" else "quote.png")
            file.writeBytes(ShareCardRenderer.png(image))
            val uri = FileProvider.getUriForFile(activity,activity.packageName+".cards",file)
            activity.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                type = "image/png"; putExtra(Intent.EXTRA_STREAM,uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            },"LeafVox"))
            close()
        }) { Text(tr(R.string.share)) }
    },dismissButton = { TextButton(onClick = close) { Text(tr(R.string.cancel)) } })
}
