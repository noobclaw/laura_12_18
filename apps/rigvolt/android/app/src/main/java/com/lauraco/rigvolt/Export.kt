package com.lauraco.rigvolt

import android.content.Intent
import android.graphics.*
import android.graphics.pdf.PdfDocument
import androidx.core.content.FileProvider
import java.io.File
import java.io.OutputStream

fun Store.summary(run: Run): String {
    val lead = num(run.voltage)+" V · "+num(run.amps)+" A · 2 × "+distance(run.feet)
    val x = run.solution ?: return lead+" · "+if(run.amps==0.0) "—" else t("unsafe_run")
    val wire = x.cable.awg+" AWG · "+num(x.cable.area)+" mm²"
    return lead+" · "+wire+" · "+x.fuse+" A "+x.type+" · "+num(x.percent)+"%"
}
fun Store.report(r: Rig): List<String> = buildList {
    add(t("daily")+"   "+num(r.wh)+" Wh · "+num(r.ah)+" Ah")
    add(t("bank")+"   "+num(r.bank)+" Ah · "+(if(r.lithium) "LiFePO₄" else "AGM")+" · "+temperature(r.temp))
    add(t("solar")+"   "+num(r.solar)+" W · MPPT "+num(r.mppt)+" A / ≥ "+num(r.pvMin)+" V")
    add(t("inverter")+"   "+num(r.inverter)+" W")
    if(r.blocked) add(t("blocked")+" · "+t("cold"))
    add(t("protect"))
    add(t("verify"))
    fun section(heading: String, runs: List<Run>) {
        add("▸ "+heading)
        val wire=sortedMapOf<String,Double>()
        val fuses=sortedMapOf<String,Int>()
        runs.forEachIndexed { i,run ->
            val rating=t(if(run.marine) "marine" else "auto_wire")
            add("${i+1}. "+title(run)+"   /   "+rating+" · ×"+num(run.factor,3))
            add("     "+summary(run))
            val x=run.solution ?: return@forEachIndexed
            val cable=x.cable.awg+" AWG · "+rating
            wire[cable]=(wire[cable] ?: 0.0)+2*run.feet
            val fuse=x.fuse.toString()+" A "+x.type+" · "+num(run.voltage)+" V DC"
            fuses[fuse]=(fuses[fuse] ?: 0)+1
        }
        add("▸ "+heading+" / "+t("parts")+" · "+t("round_trip"))
        wire.forEach { (k,v) -> add("□  $k   ·   "+distance(v)) }
        fuses.forEach { (k,v) -> add("□  $k   × $v") }
    }
    section(t("system"),r.runs)
    if(r.schedule.isNotEmpty()) section(t("schedule"),r.schedule)
}
internal fun reportPages(lines: List<String>) = lines.chunked(32)

fun wiringPDF(lines: List<String>, voltage: Double, out: OutputStream) {
    val doc = PdfDocument()
    try {
        reportPages(lines).forEachIndexed { index,rows ->
            val page=doc.startPage(PdfDocument.PageInfo.Builder(595,842,index+1).create())
            try {
                val p=Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize=20f; typeface=Typeface.DEFAULT_BOLD }
                page.canvas.drawText("RigVolt   /   "+num(voltage)+" V DC                              #${index+1}",30f,45f,p)
                rows.forEachIndexed { row,line ->
                    val title=line.startsWith("▸")
                    p.textSize=if(title) 13f else 11f
                    p.typeface=if(title) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
                    p.color=if(title) 0xff0d592f.toInt() else Color.BLACK
                    p.textScaleX=1f
                    p.textScaleX=minOf(1f,535f/p.measureText(line).coerceAtLeast(1f))
                    page.canvas.drawText(line,30f,77f+row*23,p)
                }
            } finally { doc.finishPage(page) }
        }
        doc.writeTo(out)
    } finally { doc.close() }
}
fun specCard(s: Store): Bitmap {
    val bitmap=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
    val cg=Canvas(bitmap)
    cg.drawColor(0xff0b1510.toInt())
    cg.translate(44f,0f)
    cg.scale(2f,2f)
    val r=s.rig
    fun line(text:String,y:Int,size:Int,color:Int) {
        val p=Paint(Paint.ANTI_ALIAS_FLAG)
        p.typeface=Typeface.DEFAULT_BOLD
        p.color=color
        p.textSize=size.toFloat()
        p.textScaleX=minOf(1f,496f/p.measureText(text).coerceAtLeast(1f))
        cg.drawText(text,0f,y.toFloat(),p)
    }
    line("RigVolt   /   "+num(r.voltage)+"V DC",50,32,0xffeab308.toInt())
    cg.save()
    cg.translate(0f,75f)
    cg.drawRect(0f,0f,496f,460f,Paint().apply { color=0xff12231a.toInt() })
    drawFlow(cg,s,r,-1)
    cg.restore()
    line(s.t("daily")+"   "+num(r.wh)+" Wh  ·  "+num(r.ah)+" Ah",576,21,Color.WHITE)
    line(s.temperature(r.temp)+"   "+s.t(if(r.blocked) "blocked" else "protect"),612,17,
        if(r.blocked) 0xfff97316.toInt() else 0xff22c55e.toInt())
    line(s.t("verify"),644,12,0xffb7cbbf.toInt())
    return bitmap
}
fun Store.share(pdf: Boolean) {
    if(pdf && !pro) return
    runCatching {
        val dir=File(host.cacheDir,"sheets").apply { mkdirs() }
        val file=File(dir,if(pdf) "RigVolt.pdf" else "RigVolt.png")
        file.outputStream().use { out ->
            if(pdf) wiringPDF(report(rig),rig.voltage,out)
            else check(specCard(this).compress(Bitmap.CompressFormat.PNG,100,out))
        }
        val uri=FileProvider.getUriForFile(host,host.packageName+".sheets",file)
        val send=Intent(Intent.ACTION_SEND).apply {
            type=if(pdf) "application/pdf" else "image/png"
            putExtra(Intent.EXTRA_STREAM,uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        host.startActivity(Intent.createChooser(send,t("share")))
    }.onFailure { notifyUser("fileerror") }
}
