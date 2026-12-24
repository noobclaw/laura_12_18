package com.lauraco.vaulthome

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.AtomicFile
import androidx.compose.runtime.*
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Base64

data class Panel(val key:String,val room:Room?=null,val bin:Bin?=null,val item:Item?=null)

class Vault(val store:Store) {
    val host:Activity get()=store.host
    fun t(key:String)=store.t(key)
    var panel by mutableStateOf<Panel?>(null)
    var paywall by mutableStateOf(false)
    var privacy by mutableStateOf(false)
    private val file=AtomicFile(File(host.noBackupFilesDir,"home.json"))
    private var damaged=false
    var home by mutableStateOf(try {
        if(file.baseFile.exists() || File(file.baseFile.path+".bak").exists())
            Backup.json.decodeFromString<Home>(file.readFully().decodeToString()).checked()
        else demo()
    } catch(_:Exception) {
        damaged=true
        store.notifyUser("fileerror")
        Home()
    })
        private set

    private fun demo()=Home.demo { name ->
        val id=when(name) {
            "camera" -> R.drawable.camera
            "headset" -> R.drawable.headset
            else -> R.drawable.laptop
        }
        host.resources.openRawResource(id).use { Base64.getEncoder().encodeToString(it.readBytes()) }
    }
    fun reset() {
        val keep=home.clearDemo()
        val sample=demo()
        write(keep.copy(rooms=(keep.rooms+sample.rooms).distinctBy { it.id },
            boxes=(keep.boxes+sample.boxes).distinctBy { it.id },items=keep.items+sample.items))
    }
    fun open(key:String,room:Room?=null,bin:Bin?=null,item:Item?=null) {
        if(key=="unlock" || ((key=="add" || key=="scan") && home.items.size>=30 && !store.pro)) paywall=true
        else panel=Panel(key,room,bin,item)
    }
    fun write(next:Home,restoring:Boolean=false,close:Boolean=false):Boolean {
        if(damaged && !restoring) { store.notifyUser("fileerror"); return false }
        try {
            next.permitted(home.items.size,store.pro || restoring)
            val bytes=Backup.json.encodeToString(Home.serializer(),next).toByteArray()
            val out=file.startWrite()
            try { out.write(bytes); file.finishWrite(out) }
            catch(e:Exception) { file.failWrite(out); throw e }
            home=next
            damaged=false
            if(close) panel=null
            return true
        } catch(_:Limit) { paywall=true }
        catch(_:IllegalArgumentException) { store.notifyUser("invalid") }
        catch(_:Exception) { store.notifyUser("fileerror") }
        return false
    }
    fun remove(p:Panel) {
        val rooms=home.rooms.filterNot { it.id==p.room?.id }
        val boxes=home.boxes.filter { b -> b.id!=p.bin?.id && rooms.any { it.id==b.room } }
        val items=home.items.filter { i -> i.id!=p.item?.id && boxes.any { it.id==i.box } }
        write(home.copy(rooms=rooms,boxes=boxes,items=items),close=true)
    }
    fun read(uri:Uri)=requireNotNull(host.contentResolver.openInputStream(uri)).use { it.readBytes() }
    fun thumbnail(uri:Uri):String {
        val opts=BitmapFactory.Options().apply { inJustDecodeBounds=true }
        host.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it,null,opts) }
        require(opts.outWidth>0 && opts.outHeight>0)
        var sample=1
        while(maxOf(opts.outWidth,opts.outHeight)/sample>1200) sample*=2
        opts.inJustDecodeBounds=false
        opts.inSampleSize=sample
        val image=requireNotNull(host.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it,null,opts) })
        return Base64.getEncoder().encodeToString(image.bytes(Bitmap.CompressFormat.JPEG))
    }
    fun share(name:String,mime:String,make:()->ByteArray) {
        runCatching {
            val dir=File(host.cacheDir,"sheets").apply { mkdirs() }
            val output=File(dir,name)
            output.writeBytes(make())
            val uri=FileProvider.getUriForFile(host,host.packageName+".sheets",output)
            host.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                type=mime
                putExtra(Intent.EXTRA_STREAM,uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            },name))
        }.onFailure { store.notifyUser("fileerror") }
    }
    fun pdf(labels:Boolean) {
        if(!store.pro) { paywall=true; return }
        share(if(labels) "Labels.pdf" else "VaultHome.pdf","application/pdf") {
            Reports.pdf(home,labels,::t)
        }
    }
}

fun Bitmap.bytes(format:Bitmap.CompressFormat):ByteArray = ByteArrayOutputStream().also {
    check(compress(format,80,it))
}.toByteArray()
