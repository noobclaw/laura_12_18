package com.lauraco.vaulthome

import android.graphics.BitmapFactory
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

import android.graphics.Bitmap
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.*
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

@Composable fun Sheet(v:Vault,title:String,close:()->Unit,content:@Composable ColumnScope.()->Unit) {
    Dialog(onDismissRequest=close,properties=DialogProperties(usePlatformDefaultWidth=false)) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(.94f).imePadding().background(linen,RoundedCornerShape(20.dp)).padding(18.dp)) {
            Row(Modifier.fillMaxWidth(),between,center) {
                Heading(title,23,Modifier.weight(1f))
                TextButton(close) { Text(v.t("done")) }
            }
            HorizontalDivider(color=edge)
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(vertical=12.dp),
                verticalArrangement=Arrangement.spacedBy(10.dp),content=content)
        }
    }
}
@Composable fun Privacy(v:Vault) {
    AlertDialog(onDismissRequest={v.privacy=false},title={Text(v.t("privacy"))},
        text={Text(v.t("local")+"\n\nhttps://256btc.com/privacy/")},
        confirmButton={TextButton({v.store.link()}) { Text(v.t("privacy")) }},
        dismissButton={TextButton({v.privacy=false}) { Text(v.t("done")) }})
}
@Composable fun Paywall(v:Vault) {
    val s=v.store
    Sheet(v,"VaultHome Pro",{v.paywall=false}) {
        Image(painterResource(R.drawable.ic_brand),null,Modifier.size(96.dp).clip(RoundedCornerShape(20.dp)).align(Alignment.CenterHorizontally))
        Text(v.t("benefits"),fontSize=18.sp)
        Text(v.t("freeplan"),color=muted)
        val price=s.product?.oneTimePurchaseOfferDetails?.formattedPrice
        if(s.pro) Heading(v.t("forever"),20)
        else Button({s.buy()},enabled=!s.busy) {
            Text(v.t("unlock")+(price?.let { " · "+it } ?: ""))
        }
        TextButton({s.connect(true)}) { Text(v.t("purchases")) }
        TextButton({v.privacy=true}) { Text(v.t("privacy")) }
    }
}
@Composable fun Confirm(v:Vault,title:String,positive:String,close:()->Unit,action:()->Unit) {
    AlertDialog(onDismissRequest=close,title={Text(v.t(title))},
        confirmButton={TextButton({action();close()}) { Text(v.t(positive)) }},
        dismissButton={TextButton(close) { Text(v.t("cancel")) }})
}
@Composable fun Editor(v:Vault,p:Panel) {
    val h=v.home
    Sheet(v,v.t(p.key),{v.panel=null}) {
        when(p.key) {
            "settings" -> Settings(v)
            "csv" -> Wizard(v)
            "add","scan","edit" -> ItemEditor(v,p.item,p.bin)
            "share" -> {
                var hidden by remember { mutableStateOf(false) }
                Row(verticalAlignment=center) {
                    Text(v.t("hide"),Modifier.weight(1f))
                    Switch(hidden,{hidden=it})
                }
                val card=remember(h,hidden,v.store.lang) { Reports.card(v.host,h,hidden,v::t) }
                Image(card.asImageBitmap(),null,Modifier.fillMaxWidth())
                Button({v.share("VaultHome.png","image/png") { card.bytes(Bitmap.CompressFormat.PNG) }}) { Text(v.t("share")) }
            }
            "delete" -> {
                Text(p.bin?.name ?: p.room?.name.orEmpty())
                Text(v.t("confirm"))
                Button({v.remove(p)},colors=ButtonDefaults.buttonColors(containerColor=Color(0xFFC2410C))) { Text(v.t("delete")) }
            }
            else -> {
                var name by rememberSaveable { mutableStateOf(if(p.key=="rename") p.bin?.name ?: p.room?.name.orEmpty() else "") }
                Field(v,"name",name) { name=it }
                Button({
                    val label=name.trim()
                    val next=when {
                        p.key=="addroom" -> h.copy(rooms=h.rooms+Room(label))
                        p.key=="addbox" -> h.copy(boxes=h.boxes+Bin(requireNotNull(p.room).id,label))
                        p.bin!=null -> h.copy(boxes=h.boxes.map { if(it.id==p.bin.id) it.copy(name=label) else it })
                        else -> h.copy(rooms=h.rooms.map { if(it.id==p.room?.id) it.copy(name=label) else it })
                    }
                    v.write(next,close=true)
                },enabled=name.isNotBlank()) { Text(v.t("save")) }
            }
        }
    }
}

@Composable fun Settings(v:Vault) {
    val h=v.home
    val s=v.store
    var review by remember { mutableStateOf(false) }
    var candidate by remember { mutableStateOf<Home?>(null) }
    val restore=rememberLauncherForActivityResult(OpenDocument()) { uri ->
        if(uri!=null) runCatching { candidate=PortableZIP.restore(v.read(uri)) }.onFailure { s.notifyUser("fileerror") }
    }
    var zip by rememberSaveable { mutableStateOf(false) }
    val backup=rememberLauncherForActivityResult(CreateDocument("application/octet-stream")) { uri ->
        if(uri!=null) runCatching {
            val bytes=if(zip) PortableZIP.export(h) else Backup.export(h)
            requireNotNull(v.host.contentResolver.openOutputStream(uri)).use { it.write(bytes) }
            s.notifyUser("done")
        }.onFailure { s.notifyUser("fileerror") }
    }
    MenuButton(v.t("language")+" · "+languageNames[languages.indexOf(s.lang)],languageNames) { s.settings(languages[it]) }
    TextButton({v.privacy=true}) { Text(v.t("privacy")) }
    TextButton({review=true}) { Text(v.t("rate")) }
    if(review) Confirm(v,"review","rate",{review=false}) { s.review() }
    MenuButton(v.t("currency")+" · "+h.currency,currencies) { v.write(h.copy(currency=currencies[it])) }
    HorizontalDivider(color=edge)
    Button({zip=false;backup.launch("VaultHome.vhbackup")}) { Text(v.t("backup")) }
    TextButton({zip=true;backup.launch("VaultHome.zip")}) { Text(v.t("backup")+" · ZIP") }
    TextButton({restore.launch(arrayOf("*/*"))}) { Text(v.t("restore")) }
    candidate?.let { next ->
        Confirm(v,"replace","restore",{candidate=null}) { v.write(next,restoring=true,close=true) }
    }
    TextButton({v.share("VaultHome.csv","text/csv") { CSV.export(h) }}) { Text(v.t("exportcsv")) }
    Text(v.t("local"),color=muted)
    HorizontalDivider(color=edge)
    TextButton({v.write(h.clearDemo(),close=true)}) { Text(v.t("clear")) }
    TextButton({v.reset()}) { Text(v.t("reset")) }
    TextButton({v.paywall=true}) { Text(v.t(if(s.pro) "forever" else "unlock")) }
}

@Composable fun Wizard(v:Vault) {
    var input by remember { mutableStateOf<CSV?>(null) }
    val picker=rememberLauncherForActivityResult(OpenDocument()) { uri ->
        if(uri!=null) runCatching { input=CSV(v.read(uri).decodeToString(throwOnInvalidSequence=true)) }
            .onFailure { v.store.notifyUser("fileerror") }
    }
    LaunchedEffect(Unit) { picker.launch(arrayOf("*/*")) }
    Button({picker.launch(arrayOf("*/*"))}) { Text(v.t("csv")) }
    input?.let { csv ->
        val map=remember(csv) { csv.mapping.toMutableStateList() }
        Heading(v.t("mapping")+" · "+csv.rows.size,20)
        CSV.fields.forEachIndexed { i,key ->
            val j=map[i]
            MenuButton(v.t(key)+" → "+(csv.headers.getOrNull(j) ?: "—"),listOf("—")+csv.headers) { map[i]=it-1 }
            csv.rows.first().getOrNull(j)?.let { Text(it,color=muted) }
        }
        Button({
            runCatching {
                val next=csv.applying(v.home,v.t("room"),v.t("box"),map)
                v.write(next,close=true)
            }.onFailure { v.store.notifyUser("invalid") }
        }) { Text(v.t("save")) }
    }
}
@Composable fun Field(v:Vault,key:String,value:String,update:(String)->Unit) {
    OutlinedTextField(value,update,Modifier.fillMaxWidth(),label={Text(v.t(key))},singleLine=key!="paste" && key!="notes")
}
@Composable fun ItemEditor(v:Vault,original:Item?,bin:Bin?) {
    val h=v.home
    var draft by remember { mutableStateOf(original ?: Item(box=bin?.id ?: h.boxes.firstOrNull()?.id.orEmpty(),name="")) }
    var price by rememberSaveable { mutableStateOf(original?.price.orEmpty()) }
    var qty by rememberSaveable { mutableStateOf(draft.qty.toString()) }
    var receipt by rememberSaveable { mutableStateOf("") }
    var room by rememberSaveable { mutableStateOf(h.rooms.firstOrNull()?.id.orEmpty()) }
    var box by rememberSaveable { mutableStateOf("") }
    var deleting by remember { mutableStateOf(false) }
    fun extract(text:String) {
        receipt=text
        val result=ReceiptOCRParser.parse(text)
        price=result.amount.ifEmpty { price }
        draft=draft.copy(merchant=result.merchant.ifEmpty { draft.merchant },
            serial=result.serial.ifEmpty { draft.serial },purchase=result.date.ifEmpty { draft.purchase })
    }
    val photo=rememberLauncherForActivityResult(PickVisualMedia()) { uri:Uri? ->
        if(uri!=null) runCatching { draft=draft.copy(photo=v.thumbnail(uri)) }.onFailure { v.store.notifyUser("fileerror") }
    }
    val file=rememberLauncherForActivityResult(OpenDocument()) { uri ->
        if(uri!=null) runCatching { extract(v.read(uri).decodeToString(throwOnInvalidSequence=true)) }
            .onFailure { v.store.notifyUser("fileerror") }
    }
    fun save() {
        runCatching {
            var next=h
            var entry=draft.copy(name=draft.name.trim(),cents=parsePrice(price),qty=qty.toInt())
            if(h.boxes.isEmpty()) {
                if(h.rooms.isEmpty()) next=h.copy(rooms=listOf(Room(room.ifBlank { v.t("room") })))
                val parent=if(h.rooms.isEmpty()) next.rooms.first().id else room
                val created=Bin(parent,box.ifBlank { v.t("box") })
                next=next.copy(boxes=listOf(created))
                entry=entry.copy(box=created.id)
            }
            val items=if(original==null) h.items+entry else {
                if(entry.id.startsWith("demo-") && entry!=original) entry=entry.copy(id=newId())
                h.items.map { if(it.id==original.id) entry else it }
            }
            v.write(next.copy(items=items),close=true)
        }.onFailure { v.store.notifyUser("invalid") }
    }
    Field(v,"name",draft.name) { draft=draft.copy(name=it) }
    if(h.boxes.isEmpty()) {
        if(h.rooms.isEmpty()) Field(v,"room",room) { room=it }
        else MenuButton(h.rooms.first { it.id==room }.name,h.rooms.map { it.name }) { room=h.rooms[it].id }
        Field(v,"box",box) { box=it }
    } else {
        val locations=h.boxes.map { b -> h.rooms.first { it.id==b.room }.name+" / "+b.name }
        MenuButton(locations[h.boxes.indexOfFirst { it.id==draft.box }],locations) { draft=draft.copy(box=h.boxes[it].id) }
    }
    Field(v,"price",price) { price=it }
    Field(v,"qty",qty) { qty=it }
    Button({save()}) { Text(v.t("save")) }
    HorizontalDivider(color=edge)
    Heading(v.t("scan"),20)
    TextButton({photo.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))}) { Text(v.t("photo")) }
    if(draft.photo.isNotEmpty()) {
        Thumb(draft,true)
        TextButton({draft=draft.copy(photo="")}) { Text(v.t("delete")) }
    }
    TextButton({extract(ReceiptOCRParser.sample)}) { Text(v.t("sample")) }
    Field(v,"paste",receipt) { receipt=it }
    TextButton({extract(receipt)}) { Text(v.t("extract")) }
    TextButton({file.launch(arrayOf("text/*"))}) { Text(v.t("readtext")) }
    Field(v,"merchant",draft.merchant) { draft=draft.copy(merchant=it) }
    Field(v,"serial",draft.serial) { draft=draft.copy(serial=it) }
    Field(v,"purchase",draft.purchase) { draft=draft.copy(purchase=it) }
    Field(v,"warranty",draft.warranty) { draft=draft.copy(warranty=it) }
    Field(v,"notes",draft.notes) { draft=draft.copy(notes=it) }
    Button({save()}) { Text(v.t("save")) }
    if(original!=null) {
        TextButton({deleting=true}) { Text(v.t("delete"),color=Color(0xFFC2410C)) }
        if(deleting) Confirm(v,"confirm","delete",{deleting=false}) { v.remove(Panel("delete",item=original)) }
    }
}
