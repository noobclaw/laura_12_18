package com.lauraco.leafvox


import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.util.Xml
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import org.xmlpull.v1.XmlPullParser
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.URI
import java.util.zip.ZipInputStream

object DocumentImporter {
    fun document(name: String, format: String, lines: List<Line>): Document {
        require(lines.any { it.text.isNotBlank() })
        return Document(name, format, DocumentLayoutParser.parse(lines))
    }
    fun paragraphs(text: String, page: Int = 1) =
        text.replace("\r\n","\n").split("\n\n").filter { it.isNotBlank() }.map { Line(page,it) }

    // Worker thread only. Bundled ML Kit model needs no service download.
    fun read(context: Context, uri: Uri, scan: String? = null): Document {
        val resolver = context.contentResolver
        val name = scan ?: resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        } ?: "LeafVox"
        val title = name.substringBeforeLast('.')
        val mime = resolver.getType(uri).orEmpty()
        if (scan != null || mime.startsWith("image/")) {
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            resolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it,null,opts) }
            require(opts.outWidth > 0 && opts.outHeight > 0)
            while (maxOf(opts.outWidth,opts.outHeight)/opts.inSampleSize.coerceAtLeast(1) > 3200) {
                opts.inSampleSize = opts.inSampleSize.coerceAtLeast(1)*2
            }
            opts.inJustDecodeBounds = false
            val angle = runCatching {
                resolver.openInputStream(uri)!!.use {
                    when (ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION,1)) {
                        ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                        ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                        ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                        else -> 0f
                    }
                }
            }.getOrDefault(0f)
            val source = requireNotNull(resolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it,null,opts) })
            val bmp = if (angle == 0f) source else Bitmap.createBitmap(source,0,0,source.width,source.height,
                Matrix().apply { setRotate(angle) },true)
            return try { document(title,"OCR",ocr(bmp,1)) }
            finally { bmp.recycle(); if (bmp !== source) source.recycle() }
        }
        if (name.endsWith(".pdf",true) || mime == "application/pdf") {
            val lines = mutableListOf<Line>()
            var scanned = false
            resolver.openFileDescriptor(uri,"r")!!.use { fd ->
                PdfRenderer(fd).use { renderer ->
                    repeat(renderer.pageCount) { i ->
                        renderer.openPage(i).use { p ->
                            val native = if (Build.VERSION.SDK_INT >= 35) {
                                p.textContents.mapNotNull { part ->
                                    val box = part.bounds.firstOrNull() ?: return@mapNotNull null
                                    Line(i+1,part.text,box.left.toDouble()/p.width,
                                        box.centerY().toDouble()/p.height,box.width().toDouble()/p.width)
                                }
                            } else emptyList()
                            if (native.sumOf { it.text.length } >= 20 && native.size > 1) {
                                lines.addAll(native)
                            } else {
                                val factor = 2000.0/maxOf(p.width,p.height)
                                val bmp = Bitmap.createBitmap((p.width*factor).toInt().coerceAtLeast(1),
                                    (p.height*factor).toInt().coerceAtLeast(1),Bitmap.Config.ARGB_8888)
                                try {
                                    bmp.eraseColor(Color.WHITE)
                                    p.render(bmp,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                    val result = ocr(bmp,i+1)
                                    lines.addAll(result.ifEmpty { native })
                                    scanned = true
                                } finally { bmp.recycle() }
                            }
                        }
                    }
                }
            }
            return document(title,if (scanned) "OCR" else "PDF",lines)
        }
        return resolver.openInputStream(uri)!!.use { input ->
            when {
                name.endsWith(".epub",true) || mime.contains("epub") -> document(title,"EPUB",chapters(input,false))
                name.endsWith(".docx",true) -> document(title,"DOCX",chapters(input,true))
                else -> document(title,"TXT",paragraphs(input.bufferedReader().readText()))
            }
        }
    }
    private fun ocr(bitmap: Bitmap,page: Int): List<Line> {
        val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        try {
            val image = InputImage.fromBitmap(bitmap,0)
            val width = bitmap.width
            val height = bitmap.height
            return Tasks.await(reader.process(image)).textBlocks.flatMap { it.lines }.mapNotNull { l ->
                val b = l.boundingBox ?: return@mapNotNull null
                Line(page,l.text,b.left.toDouble()/width,b.exactCenterY().toDouble()/height,b.width().toDouble()/width)
            }
        } finally { reader.close() }
    }
    private fun chapters(input: InputStream,docx: Boolean): List<Line> {
        val files = mutableMapOf<String,ByteArray>()
        var budget = 64*1024*1024
        ZipInputStream(input).use { zip ->
            val buffer = ByteArray(16384)
            while (true) {
                val entry = zip.nextEntry ?: break
                val out = ByteArrayOutputStream()
                while (true) {
                    val count = zip.read(buffer)
                    if (count < 0) break
                    budget -= count
                    require(budget >= 0)
                    out.write(buffer,0,count)
                }
                if (!entry.isDirectory) files[entry.name] = out.toByteArray()
            }
        }
        var opf = ""
        val spine = mutableListOf<String>()
        val items = mutableMapOf<String,String>()
        fun xml(key: String): String {
            val parser = Xml.newPullParser()
            parser.setFeature(XmlPullParser.FEATURE_PROCESS_DOCDECL,false)
            parser.setInput(files.getValue(key).inputStream(),null)
            var ignored = 0
            val out = StringBuilder()
            while (parser.eventType != XmlPullParser.END_DOCUMENT) {
                when (parser.eventType) {
                    XmlPullParser.START_TAG -> when (parser.name) {
                        "rootfile" -> opf = parser.getAttributeValue(null,"full-path")
                        "item" -> items[parser.getAttributeValue(null,"id")] = parser.getAttributeValue(null,"href")
                        "itemref" -> spine.add(parser.getAttributeValue(null,"idref"))
                        "head","style","script" -> ignored++
                        "br" -> out.append('\n')
                    }
                    XmlPullParser.TEXT -> if (ignored == 0) out.append(parser.text)
                    XmlPullParser.END_TAG -> when (parser.name) {
                        "head","style","script" -> ignored--
                        "p","li","h1","h2","h3" -> out.append("\n\n")
                    }
                }
                parser.next()
            }
            return out.toString()
        }
        if (docx) return paragraphs(xml("word/document.xml"))
        xml("META-INF/container.xml")
        xml(opf)
        return spine.flatMapIndexed { i,id ->
            val path = URI(null,null,"/$opf",null).resolve(items.getValue(id)).normalize().path.removePrefix("/")
            paragraphs(xml(path),i+1)
        }
    }
}
