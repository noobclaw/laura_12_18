package com.lauraco.rentledger

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.*

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import java.io.ByteArrayOutputStream
import java.util.Base64

private fun scan(s:Store,uri:Uri,done:(String,Long?)->Unit) {
    try {
        val resolver=s.host.contentResolver
        val orientation=runCatching {
            resolver.openInputStream(uri)?.use {
                android.media.ExifInterface(it).getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION,1)
            }
        }.getOrNull()
        val angle=when(orientation) { 3->180f; 6->90f; 8->270f; else->0f }
        val options=BitmapFactory.Options().apply { inJustDecodeBounds=true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it,null,options) }
        options.inJustDecodeBounds=false
        options.inSampleSize=1
        while(max(options.outWidth,options.outHeight)/options.inSampleSize>3200) options.inSampleSize*=2
        val original=requireNotNull(resolver.openInputStream(uri)?.use {BitmapFactory.decodeStream(it,null,options)})
        val scale=minOf(1f,1600f/max(original.width,original.height))
        val transform=android.graphics.Matrix().apply { setScale(scale,scale); postRotate(angle) }
        val bitmap=Bitmap.createBitmap(original,0,0,original.width,original.height,transform,true)
        val image=InputImage.fromBitmap(bitmap,0)
        val out=ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG,80,out)
        val photo=Base64.getEncoder().encodeToString(out.toByteArray())
        val client=when(s.lang) {
            "zh-Hans","zh-Hant" -> TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
            "ja" -> TextRecognition.getClient(JapaneseTextRecognizerOptions.Builder().build())
            "ko" -> TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
            else -> TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        }
        client.process(image).addOnCompleteListener {
            client.close()
            done(photo,if(it.isSuccessful) ExpenseReceiptParser.parse(it.result.text) else null)
        }
    } catch(_:Exception) {done("",null)}
}
@Composable private fun Field(s:Store,fields:MutableMap<String,String>,key:String,numeric:Boolean=false) {
    val hint=if(key in listOf("date","start","lease","safety")) " · "+s.book.format else ""
    OutlinedTextField(fields[key].orEmpty(),{fields[key]=it},modifier=Modifier.fillMaxWidth(),
        label={Text(s.t(key)+hint)},singleLine=true,
        keyboardOptions=KeyboardOptions(keyboardType=if(numeric) KeyboardType.Decimal else KeyboardType.Text))
}
@Composable fun Editor(s:Store) {
    val b=s.book
    val r=s.current
    val editing=s.page=="edit"
    val unitForm=editing || s.page=="add"
    val expense=b.expenses.find { it.id==s.editing && s.page=="expense" }
    val fields=remember {
        mutableStateMapOf("date" to b.date(expense?.date ?: if(first(today)==s.month) today else s.month),
            "start" to b.date(s.month),"owner" to "100","note" to expense?.note.orEmpty(),
            "amount" to (expense?.let { decimal(it.amountCents) } ?: "")).apply {
            if(editing && r!=null) putAll(mapOf("property" to r.property,"unit" to r.unit,"tenant" to r.tenant,
                "rent" to decimal(r.rent),"start" to b.date(r.start),"owner" to r.owner.toString(),
                "lease" to b.date(r.lease),"safety" to b.date(r.safety)))
        }
    }
    var cycle by remember {mutableStateOf(if(editing) r?.cycle ?: "monthly" else "monthly")}
    var method by remember {mutableStateOf("Zelle")}
    var priority by remember {mutableStateOf("")}
    var kind by remember {mutableStateOf("rent")}
    var category by remember {mutableStateOf(expense?.category ?: "repairs")}
    var recurring by remember {mutableStateOf(expense?.recurring ?: false)}
    var deductible by remember {mutableStateOf(expense?.deductible ?: true)}
    var receipt by remember {mutableStateOf(expense?.receipt.orEmpty())}
    var scanning by remember {mutableStateOf(false)}
    val picker=rememberLauncherForActivityResult(PickVisualMedia()) { uri ->
        if(uri!=null) {
            scanning=true
            scan(s,uri) { image,amount ->
                scanning=false
                if(image.isNotEmpty()) receipt=image
                if(amount!=null) fields["amount"]=decimal(amount)
                else s.notifyUser(if(image.isEmpty()) "fileerror" else "manual")
            }
        }
    }
    if(unitForm) {
        for(key in listOf("property","unit","tenant","rent")) Field(s,fields,key,key=="rent")
        Choice(s.t(cycle),cycles.map(s::t)) {cycle=cycles[it]}
        for(key in listOf("start","lease","safety")) Field(s,fields,key)
        if(s.pro) Field(s,fields,"owner",true) else Action(s.t("owner")+" · Pro"){s.page="pro"}
    } else if(r!=null) {
        Choice(r.title,b.units.map { it.title }) {s.selected=b.units[it].id; priority=""}
        Field(s,fields,"date")
        Field(s,fields,"amount",true)
        when(s.page) {
            "payment"-> {
                Choice(s.t(method),methods.map(s::t)) {method=methods[it]}
                Label(s.t("priority"),12,muted,lines=4)
                val charges=r.charges.filter {r.remaining(it)>0}
                val options=listOf(s.t("auto"))+charges.map {s.t(it.kind)+" · "+b.date(it.date)+" · "+b.money(r.remaining(it))}
                Choice(options[charges.indexOfFirst {it.id==priority}+1],options) {priority=charges.getOrNull(it-1)?.id.orEmpty()}
            }
            "charge"->Choice(s.t(kind),kinds.map(s::t)) {kind=kinds[it]}
            "expense"-> {
                Choice(s.t(category),categories.map(s::t)) {category=categories[it]}
                Field(s,fields,"note")
                ToggleRow(s.t(if(deductible) "deduct" else "nonTax"),deductible) {deductible=it}
                ToggleRow(s.t("recurring"),recurring) {recurring=it}
                Action(s.t("photo")) {picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))}
                if(scanning) LinearProgressIndicator()
                if(receipt.isNotEmpty()) {
                    val photo=remember(receipt) {
                        runCatching {val bytes=Base64.getDecoder().decode(receipt);BitmapFactory.decodeByteArray(bytes,0,bytes.size)}.getOrNull()
                    }
                    if(photo!=null) Image(photo.asImageBitmap(),null,Modifier.fillMaxWidth().heightIn(max=320.dp))
                }
                Action(s.t("sample")) {
                    ExpenseReceiptParser.parse("Maple Hardware\nSupplies 42.00\nTax 3.50\nTOTAL 45.50")?.let {
                        fields["amount"]=decimal(it)
                        fields["note"]="Maple Hardware"
                        category="supplies"
                    }
                }
            }
        }
    }
    if(!scanning) Action(s.t("save"),true) {
        s.attempt {
            fun value(key:String)=fields[key].orEmpty().trim()
            fun date(key:String)=if(value(key).isEmpty() && key in listOf("lease","safety")) "" else requireNotNull(b.readDate(value(key)))
            fun amount(key:String)=requireNotNull(cents(value(key))).also {require(it>0)}
            if(unitForm) {
                if(!editing && !b.canAdd(1,s.pro)) {s.page="pro";return@attempt}
                val base=if(editing) requireNotNull(r) else Rental("","","")
                val peer=b.units.firstOrNull { it.property==value("property") && it.id!=base.id }
                val owner=if(peer!=null && (!editing || !s.pro)) peer.owner else if(s.pro) value("owner").toInt() else base.owner
                val updated=base.copy(property=value("property"),unit=value("unit"),tenant=value("tenant"),rent=amount("rent"),owner=owner,
                    cycle=cycle,start=date("start"),lease=date("lease"),safety=date("safety"))
                val units=b.units.map {
                    when {it.id==updated.id -> updated; it.property==updated.property -> it.copy(owner=owner); else -> it}
                }
                s.write(b.copy(units=if(editing) units else units+updated.postRent()))
                s.selected=updated.id
                s.page="ledger"
            } else if(r!=null) {
                val d=date("date")
                val n=amount("amount")
                if(s.page=="expense") {
                    val updated=(expense ?: Expense(r.id,d,category,n)).copy(unitId=r.id,date=d,category=category,amountCents=n,
                        recurring=recurring,deductible=deductible,note=value("note"),receipt=receipt)
                    s.write(b.copy(expenses=b.expenses.filterNot {it.id==updated.id}+updated))
                    s.page="expenses"
                } else {
                    val updated=if(s.page=="charge") r.charge(Charge(d,kind,n)) else r.pay(n,d,method,priority)
                    s.write(b.copy(units=b.units.map {if(it.id==r.id) updated else it}))
                    s.page="ledger"
                }
                s.month=first(d)
                s.savedRecord()
            }
        }
    }
}
