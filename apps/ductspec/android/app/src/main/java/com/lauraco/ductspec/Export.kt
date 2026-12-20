package com.lauraco.ductspec

import android.content.Intent
import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.content.FileProvider
import java.io.File
import java.io.OutputStream
import java.time.Instant
import java.util.UUID

private val dark = Color.rgb(11,18,32)
private val cyan = Color.rgb(87,230,255)
private val orange = Color.rgb(249,115,22)
private fun Canvas.label(text:String,x:Float,y:Float,width:Float,size:Float,color:Int=Color.WHITE) {
    val p=TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color=color
        textSize=size
        typeface=Typeface.DEFAULT_BOLD
    }
    drawText(TextUtils.ellipsize(text.replace('\n',' '),p,width,TextUtils.TruncateAt.END).toString(),x,y,p)
}

fun Store.card(j:Job):Bitmap {
    val result=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
    val logo=BitmapFactory.decodeResource(host.resources,R.mipmap.ic_launcher)
    val canvas=Canvas(result)
    with(canvas) {
        drawColor(dark)
        drawBitmap(logo,null,Rect(65,55,167,157),null)
        label("DuctSpec",192f,130f,550f,67f,cyan)
        label(j.fluid,765f,125f,285f,48f,orange)
        label(j.name.ifBlank { t("charge") },65f,264f,950f,56f)
        if(include) label(j.address,65f,336f,950f,37f,Color.LTGRAY)
        val bg=Paint().apply { color=Color.rgb(19,30,49) }
        listOf("sh","sc","air","flow","diameter","speed").forEachIndexed { i,k ->
            val x=62f+i%2*490
            val y=375f+i/2*267
            drawRoundRect(x,y,x+460,y+235,30f,30f,bg)
            label(t(k),x+25,y+70,410f,34f,if(i==0) orange else cyan)
            label(show(k,j.readings.getValue(k)),x+25,y+170,410f,54f)
        }
        label(Instant.ofEpochMilli(j.date).toString(),65f,1260f,940f,35f,Color.LTGRAY)
    }
    return result
}

fun writePdf(lines:List<String>,out:OutputStream) {
    val doc = PdfDocument()
    try {
        val p=Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize=14f; color=Color.BLACK }
        val wrapped=buildList<String> {
            for(line in lines) for(part in line.lines()) {
                var rest=part
                while(rest.isNotEmpty()) {
                    val count=p.breakText(rest,true,540f,null).coerceAtLeast(1)
                    add(rest.take(count))
                    rest=rest.drop(count)
                }
            }
        }
        wrapped.ifEmpty { listOf("") }.chunked(26).forEachIndexed { index,chunk ->
            val page=doc.startPage(PdfDocument.PageInfo.Builder(612,792,index+1).create())
            try {
                val canvas=page.canvas
                canvas.drawRect(0f,0f,612f,86f,Paint().apply { color=dark })
                canvas.label("DuctSpec",36f,55f,500f,31f,cyan)
                chunk.forEachIndexed { i,line -> canvas.drawText(line,36f,120f+25*i,p) }
            } finally { doc.finishPage(page) }
        }
        doc.writeTo(out)
    } finally { doc.close() }
}

fun Store.csv(j:Job):String {
    fun quote(value:String):String {
        val prefix=if(value.trimStart().firstOrNull()?.let { it in "=+-@" }==true) "'" else ""
        return "\""+prefix+value.replace("\"","\"\"")+"\""
    }
    val rows=mutableListOf(t("job") to j.name,t("model") to j.model,"PT" to j.fluid,
        "ISO 8601" to Instant.ofEpochMilli(j.date).toString(),t("duct") to t(j.material),
        t("reports") to t(j.verdict),t("notes") to j.notes)
    if(include) rows.add(t("address") to j.address)
    for(k in reportKeys) {
        val u=scale(k,system)
        rows.add(t(k)+" ("+u.unit+")" to u.number(j.readings.getValue(k),4))
    }
    return rows.joinToString("\r\n") { quote(it.first)+","+quote(it.second) }
}

fun Store.share(job:Job?,kind:String) {
    if(job==null) { notifyUser("invalid"); return }
    if(!pro && kind!="png") { modal="pro"; return }
    runCatching {
        val dir=File(host.cacheDir,"sheets").apply { mkdirs() }
        dir.listFiles()?.filter { System.currentTimeMillis()-it.lastModified()>86400000L }?.forEach { it.delete() }
        val file=File(dir,"DuctSpec-"+UUID.randomUUID()+"."+kind)
        val mime=when(kind) {
            "pdf" -> { file.outputStream().use { writePdf(job.lines(this),it) }; "application/pdf" }
            "csv" -> { file.writeText(csv(job)); "text/csv" }
            else -> {
                val image=card(job)
                try { file.outputStream().use { check(image.compress(Bitmap.CompressFormat.PNG,100,it)) } }
                finally { image.recycle() }
                "image/png"
            }
        }
        val uri=FileProvider.getUriForFile(host,host.packageName+".sheets",file)
        val intent=Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM,uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        host.startActivity(Intent.createChooser(intent,null))
    }.onFailure { notifyUser("fileerror") }
}
