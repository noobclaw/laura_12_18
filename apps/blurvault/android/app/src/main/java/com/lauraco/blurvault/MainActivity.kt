package com.lauraco.blurvault

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.*
import androidx.compose.runtime.*
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.*
import java.io.File
import java.util.UUID

val modes=listOf("photos","pdf","scrub")
val styles=listOf("blackout","pixelate","blur","frost")
private typealias Masks=Map<Int,List<Area>>
private data class Session(val source:Source,val title:String,val index:Int,val boxes:Masks,
    val style:Int,val power:Float,val undo:List<Masks>,val redo:List<Masks>)

class MainActivity:ComponentActivity() {
    lateinit var store:Store
    var source by mutableStateOf<Source?>(null)
    var mode by mutableIntStateOf(1)
    var index by mutableIntStateOf(0)
    var name by mutableStateOf("Invoice_0482.pdf")
    var frame by mutableStateOf<Frame?>(null)
    var preview by mutableStateOf<Bitmap?>(null)
    var boxes by mutableStateOf<Masks>(emptyMap())
    val areas get()=boxes[index].orEmpty()
    val history=mutableStateListOf<Masks>()
    val future=mutableStateListOf<Masks>()
    var style by mutableIntStateOf(0)
    var power by mutableFloatStateOf(.55f)
    var png by mutableStateOf(false)
    var busy by mutableStateOf(false)
    var verified by mutableStateOf(false)
    var sheet by mutableStateOf("")
    var preferred by mutableIntStateOf(0)
    var dpi by mutableIntStateOf(150)
    var strip by mutableStateOf(true)
    private var rendering:Job?=null
    private val photos=registerForActivityResult(PickMultipleVisualMedia()) { if(it.isNotEmpty()) load(0,it) }
    private val photo=registerForActivityResult(PickVisualMedia()) { if(it!=null) load(mode,listOf(it)) }
    private val document=registerForActivityResult(OpenDocument()) { if(it!=null) load(1,listOf(it)) }
    private val sessions=mutableMapOf<Int,Session>()
    private var saving:Source?=null
    private fun selected(uri:Uri?) {
        // A restored picker result must never export the launch demo in place of the user's document.
        if(uri!=null) {
            if(saving!=null && saving===source) export(uri) else store.notifyUser("fileerror")
        }
        saving=null
    }
    private val pdfOut=registerForActivityResult(CreateDocument("application/pdf"),::selected)
    private val jpgOut=registerForActivityResult(CreateDocument("image/jpeg"),::selected)
    private val pngOut=registerForActivityResult(CreateDocument("image/png"),::selected)
    private val batch=registerForActivityResult(OpenDocumentTree(),::selected)

    override fun onCreate(state:Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge()
        store=Store(this)
        preferred=store.preference("style","0").toInt().coerceIn(0,3)
        dpi=store.preference("dpi","150").toInt()
        strip=store.preference("strip","true").toBoolean()
        setContent { Bench(this) }
        if(state==null) {
            listOf("proof","work").forEach { folder ->
                File(cacheDir,folder).listFiles()?.forEach { it.delete() }
            }
        }
        load(1)
    }
    override fun onResume() { super.onResume(); store.connect() }
    override fun onDestroy() { store.close(); super.onDestroy() }
    fun pick() {
        if(mode==1) document.launch(arrayOf("application/pdf"))
        else {
            val request=PickVisualMediaRequest(PickVisualMedia.ImageOnly)
            if(mode==0 && store.pro) photos.launch(request) else photo.launch(request)
        }
    }
    private fun temp(folder:String="work",suffix:String="") =
        File(File(cacheDir,folder).apply { mkdirs() },UUID.randomUUID().toString()+suffix)

    private fun <T> task(work:()->T,done:(T)->Unit) {
        if(busy) return
        busy=true
        lifecycleScope.launch {
            try { done(withContext(Dispatchers.IO) { work() }) }
            catch(e:CancellationException) { throw e }
            catch(_:Exception) { store.notifyUser("fileerror") }
            catch(_:OutOfMemoryError) { store.notifyUser("fileerror") }
            finally { busy=false }
        }
    }
    private fun rememberSession() {
        val src=source ?: return
        sessions[mode]=Session(src,name,index,boxes,style,power,history.toList(),future.toList())
    }
    fun switch(next:Int) {
        if(next==mode || busy) return
        rememberSession()
        val saved=sessions[next]
        if(saved==null) { load(next); return }
        task({ Engine.preview(saved.source,saved.index) }) {
            mode=next
            source=saved.source
            index=saved.index
            name=saved.title
            frame=it
            preview=null
            boxes=saved.boxes
            style=saved.style
            power=saved.power
            history.clear()
            history.addAll(saved.undo)
            future.clear()
            future.addAll(saved.redo)
            redraw()
        }
    }
    fun load(next:Int,uris:List<Uri> = emptyList()) {
        val demo=uris.isEmpty()
        val sample=if(next==1) "Invoice_0482.pdf" else "Demo.jpg"
        task({
            val files=if(demo) listOf(temp().also { f ->
                assets.open(sample).use { input -> f.outputStream().use { input.copyTo(it) } }
            }) else uris.map { uri ->
                temp().also { f ->
                    requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                        f.outputStream().use { input.copyTo(it) }
                    }
                }
            }
            val src=Source(files,next==1,demo,if(next==1) Engine.count(files.first()) else files.size)
            val title=if(demo) sample else contentResolver.query(uris.first(),arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)
                ?.use { if(it.moveToFirst()) it.getString(0) else null }.orEmpty()
            Triple(src,Engine.preview(src,0),title)
        }) { (src,image,title) ->
            if(mode==next) source?.files?.forEach { it.delete() }
            sessions.remove(next)
            mode=next
            source=src
            name=title
            index=0
            history.clear()
            future.clear()
            style=if(next==1) preferred.coerceAtMost(1) else preferred
            boxes=when {
                !demo || next==2 -> emptyMap()
                next==1 -> (0 until src.count).associateWith { invoiceAreas }
                else -> mapOf(0 to photoAreas())
            }
            frame=image
            preview=null
            redraw()
        }
    }
    fun page(i:Int) {
        val src=source ?: return
        if(i !in 0 until src.count) return
        task({ Engine.preview(src,i) }) {
            index=i
            frame=it
            preview=null
            redraw()
        }
    }
    fun redraw() {
        verified=false
        rendering?.cancel()
        val original=frame?.bitmap ?: return
        val masks=areas
        val kind=style
        val intensity=power
        rendering=lifecycleScope.launch {
            delay(45)
            try {
                preview=withContext(Dispatchers.Default) {
                    Engine.burn(requireNotNull(original.copy(Bitmap.Config.ARGB_8888,true)),masks,kind,intensity)
                }
            } catch(e:CancellationException) { throw e }
            catch(_:Exception) { preview=null; store.notifyUser("fileerror") }
            catch(_:OutOfMemoryError) { preview=null; store.notifyUser("fileerror") }
        }
    }
    fun edit(next:List<Area>) {
        history.add(boxes)
        future.clear()
        boxes=boxes+(index to next)
        redraw()
    }
    fun undo(redo:Boolean) {
        val from=if(redo) future else history
        if(from.isEmpty()) return
        (if(redo) history else future).add(boxes)
        boxes=from.removeAt(from.lastIndex)
        redraw()
    }
    fun draw(a:Area) {
        if(a.r-a.x<.015f && a.b-a.y<.015f) {
            val hit=areas.indexOfLast { it.contains(a.x,a.y) }
            if(hit>=0) edit(areas.mapIndexed { i,old -> if(i==hit) old.copy(active=!old.active) else old })
        } else if(a.x<a.r && a.y<a.b) edit(areas+a)
    }
    fun scan() {
        val bmp=frame?.bitmap ?: return
        task({ Engine.suggest(bmp) }) { found ->
            val all=(areas+found).distinct()
            if(all==areas) store.notifyUser("nohits") else edit(all)
        }
    }
    fun requestSave(confirmed:Boolean=false) {
        val src=source ?: return
        saving=src
        when {
            !store.pro && !src.demo && src.count>(if(src.pdf) 2 else 1) -> sheet="pro"
            !strip && !confirmed && !src.pdf -> sheet="confirm"
            src.pdf -> pdfOut.launch("BlurVault.pdf")
            src.count>1 -> batch.launch(null)
            png -> pngOut.launch("BlurVault.png")
            else -> jpgOut.launch("BlurVault.jpg")
        }
    }
    private fun export(destination:Uri?) {
        val src=source ?: return
        val masks=boxes
        val kind=style
        val strength=power
        val resolution=dpi
        val lossless=png
        val full=store.pro || mode==2
        val lines=listOf(store.t("proof"),store.t("verified"),store.t(if(src.pdf) "flat" else "clean"),
            store.t("offline")+" · "+store.t(modes[mode])+" × "+src.count)
        verified=false
        task({
            for(i in src.files.indices) {
                val output=temp()
                try {
                    if(src.pdf) Engine.flatten(src,output,masks,kind,strength,resolution)
                    else Engine.clean(src.files[i],output,masks[i].orEmpty(),kind,strength,full,lossless)
                    if(destination!=null) {
                        val uri=if(src.files.size==1) destination else {
                            val dir=DocumentsContract.buildDocumentUriUsingTree(destination,DocumentsContract.getTreeDocumentId(destination))
                            val type=if(lossless) "image/png" else "image/jpeg"
                            val ext=if(lossless) ".png" else ".jpg"
                            requireNotNull(DocumentsContract.createDocument(contentResolver,dir,type,"BlurVault-"+(i+1)+ext))
                        }
                        requireNotNull(contentResolver.openOutputStream(uri,"wt")).use { out ->
                            output.inputStream().use { it.copyTo(out) }
                        }
                    }
                } finally { output.delete() }
            }
            if(destination==null) proofCard(lines) else null
        }) { card ->
            verified=true
            if(card!=null) {
                val uri=FileProvider.getUriForFile(this,packageName+".proof",card)
                val intent=Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM,uri)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                startActivity(Intent.createChooser(intent,store.t("proof")))
            } else store.notifyUser("verified")
        }
    }
    fun share() = export(null)
    private fun proofCard(lines:List<String>):File {
        val bmp=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
        val canvas=Canvas(bmp)
        canvas.drawColor(0xfff8fafc.toInt())
        val paint=Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { isFakeBoldText=true }
        canvas.drawBitmap(BitmapFactory.decodeResource(resources,R.mipmap.ic_launcher),null,Rect(80,94,252,266),paint)
        (listOf("BlurVault")+lines).forEachIndexed { i,line ->
            paint.textSize=if(i==0) 98f else 49f
            paint.color=if(i==2) 0xff0d9488.toInt() else 0xff0f172a.toInt()
            if(paint.measureText(line)>920) paint.textSize*=920/paint.measureText(line)
            canvas.drawText(line,80f,405f+i*188,paint)
        }
        return temp("proof",".png").also { file ->
            file.outputStream().use { check(bmp.compress(Bitmap.CompressFormat.PNG,100,it)) }
            bmp.recycle()
        }
    }
}
