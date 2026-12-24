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
import android.graphics.Paint
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import java.io.ByteArrayOutputStream

@Composable fun Choice(value:String,choices:List<String>,click:(Int)->Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        Action(value) { expanded=true }
        DropdownMenu(expanded=expanded,onDismissRequest={expanded=false}) {
            choices.forEachIndexed { i,label ->
                DropdownMenuItem(text={Text(label)},onClick={expanded=false;click(i)})
            }
        }
    }
}
@Composable fun ToggleRow(value:String,checked:Boolean,click:(Boolean)->Unit) {
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
        Label(value,14,ink,true,Modifier.weight(1f),3)
        Switch(checked,click)
    }
}
@Composable fun Pin(s:Store) {
    var value by remember { mutableStateOf("") }
    Column(Modifier.fillMaxWidth().padding(24.dp),verticalArrangement=Arrangement.spacedBy(15.dp)) {
        Label("RentLedger",24,bright,true)
        Label(s.t(if(s.enabled) "pin" else "setPin"),16,lines=3)
        OutlinedTextField(value,{ if(it.length<=4 && it.all { c->c in '0'..'9' }) value=it },
            visualTransformation=PasswordVisualTransformation(),keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.NumberPassword))
        Action(s.t(if(s.locked) "unlock" else "save"),true) {s.pin(value);value=""}
    }
}
@Composable fun About(s:Store) {
    Row(Modifier.fillMaxWidth().panel(),verticalAlignment=Alignment.CenterVertically) {
        Image(painterResource(R.drawable.ic_brand),null,Modifier.size(70.dp).clip(RoundedCornerShape(14.dp)))
        Label(s.t("pitch"),13,ink,mod=Modifier.padding(start=12.dp),lines=14)
    }
}
@Composable fun Settings(s:Store) {
    var mode by remember { mutableStateOf("") }
    val picker=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if(uri!=null) s.attempt {
            val bytes=requireNotNull(s.host.contentResolver.openInputStream(uri)).use { it.readBytes() }
            s.replacement=null
            s.imports=emptyList()
            if(mode=="backup") {
                s.replacement=Book.restore(bytes)
                s.page="preview"
            } else {
                s.csvSource=bytes.decodeToString()
                s.csvHeader=LegacyCSV.rows(s.csvSource).first()
                s.mapping=LegacyCSV.suggest(s.csvHeader)
                s.page="import"
            }
        }
    }
    val b=s.book
    Choice(s.t("language")+" · "+languageNames[languages.indexOf(s.lang)],languageNames) { s.language(languages[it]) }
    Action(s.t("privacy")) { s.page="privacy" }
    Choice(s.t("format")+" · "+b.format,formats) { s.attempt { s.write(b.copy(format=formats[it])) } }
    Choice(s.t("currency")+" · "+b.currency,currencies) { s.attempt { s.write(b.copy(currency=currencies[it])) } }
    ToggleRow(s.t("lock"),s.enabled) {s.page="pin"}
    Action(s.t("csv")) {s.export("RentLedger.csv",b.csv().encodeToByteArray(),"text/csv")}
    Action(s.t("backup")) {s.export("RentLedger.rlbackup",b.backup(),"application/octet-stream")}
    Action(s.t("recover")) {mode="backup";picker.launch(arrayOf("*/*"))}
    Label("Landlordy · Landlord Studio · Excel\nproperty,unit,tenant,rent,openingBalance,date",12,muted,lines=4)
    Action(s.t("import")) {mode="csv";picker.launch(arrayOf("*/*"))}
    if(b.units.any {it.demo}) Action(s.t("clear")) { s.attempt { s.write(b.clearDemo()) } }
    Action(s.t("reset")) {
        if(b.clearDemo().units.isNotEmpty()) s.notifyUser("demoOnly")
        else s.attempt {s.write(Book.sample().copy(format=b.format,currency=b.currency));s.month=first(today)}
    }
    Action(s.t("rate")) {s.page="rate"}
    About(s)
}
@Composable fun Mapping(s:Store) {
    val fields=listOf("property","unit","tenant","opening","date","rent")
    Label("Landlordy · Landlord Studio · Excel",13,muted)
    fields.forEachIndexed { i,key ->
        val selected=s.csvHeader.getOrNull(s.mapping[i]) ?: "—"
        Choice(s.t(key)+" · "+selected,listOf("—")+s.csvHeader) { j ->
            s.mapping=s.mapping.toMutableList().apply {this[i]=j-1}
        }
    }
    Action(s.t("preview"),true) {
        s.attempt {
            s.imports=LegacyCSV.read(s.csvSource,s.book,s.mapping)
            s.page="preview"
        }
    }
}
@Composable fun Preview(s:Store) {
    val next=s.replacement
    val entries=next?.units ?: s.imports
    if(next!=null) Label(s.t("replace"),15,gold,lines=6)
    else Action(s.t("import")) {s.page="import"}
    entries.forEach { r ->
        Label(r.title+" · "+r.tenant+"\n"+s.book.date(r.start)+"  "+(next ?: s.book).money(r.balance),mod=Modifier.panel(),lines=5)
    }
    Action(s.t("save"),true) {
        s.attempt {
            if(next!=null) s.write(next,true)
            else if(!s.book.canAdd(entries.size,s.pro)) {s.page="pro";return@attempt}
            else s.write(s.book.copy(units=s.book.units+entries))
            s.imports=emptyList()
            s.csvSource=""
            s.replacement=null
            s.page="roll"
            s.tab=s.page
        }
    }
}
@Composable fun Paywall(s:Store) {
    Label("♕  RentLedger Pro",22,gold,true)
    Label(s.t("free"),mod=Modifier.panel(),lines=10)
    Label(s.t("benefits"),mod=Modifier.panel(),lines=10)
    if(s.pro) Label(s.t("forever"),16,bright,true)
    else Action(s.t("unlock")+" · "+(s.product?.oneTimePurchaseOfferDetails?.formattedPrice ?: s.t("price")),true) {s.buy()}
    Action(s.t("restore")) {s.connect(true)}
    Action(s.t("privacy")) {s.page="privacy"}
}
@Composable fun Properties(s:Store) {
    Action("+ "+s.t("add"),true) {s.page=if(s.book.canAdd(1,s.pro)) "add" else "pro"}
    s.book.units.forEach { r ->
        Column(Modifier.fillMaxWidth().panel(),verticalArrangement=Arrangement.spacedBy(9.dp)) {
            Label(r.title,17,ink,true)
            Label(r.tenant+" · "+s.book.money(r.rent)+" / "+s.t(r.cycle),14,muted)
            listOf("lease" to r.lease,"safety" to r.safety).forEach { (key,d) ->
                if(d.isNotEmpty()) Row(verticalAlignment=Alignment.CenterVertically) {
                    Label(s.t(key)+" · "+s.book.date(d),12,mod=Modifier.weight(1f),lines=3)
                    if(d<=shift(today,30)) Pill(s.t(if(d<today) "overdue" else "soon"),if(d<today) red else gold)
                }
            }
            Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
                TextButton({s.selected=r.id;s.page="edit"}) {Text(s.t("edit"))}
                TextButton({s.selected=r.id;s.page="ledger"}) {Text(s.t("ledger"))}
            }
        }
    }
}
@Composable fun Table(rows:List<List<String>>) {
    rows.drop(1).forEach { row ->
        Row(Modifier.fillMaxWidth()) {row.forEach { Label(it,11,ink,mod=Modifier.weight(1f),lines=6) }}
        HorizontalDivider(color=border)
    }
}
fun Store.statement(r:Rental) {
    if(!pro) page="pro"
    else attempt {export("Statement.pdf",pdf(book.statement(r,::t)),"application/pdf")}
}
@Composable fun Pages(s:Store) {
    val b=s.book
    val year=s.month.take(4)
    when(s.page) {
        "settings"-> Settings(s)
        "import"-> Mapping(s)
        "preview"-> Preview(s)
        "pin"-> Pin(s)
        "privacy"-> {
            About(s)
            Label(s.t("notice"),lines=12)
            Action("https://256btc.com/privacy/") {s.link()}
        }
        "about"-> About(s)
        "pro"-> Paywall(s)
        "share"-> Sharing(s)
        "rate"-> {
            Label(s.t("review"),lines=5)
            Action(s.t("rate"),true) {s.page="settings";s.review()}
        }
        "properties"-> Properties(s)
        "ledger"-> s.current?.let { r ->
            Label(r.title+" · "+r.tenant,16,ink,true)
            Action("+ "+s.t("payment"),true) {s.page="payment"}
            Action("+ "+s.t("charge")) {s.page="charge"}
            if(r.rent>0) Action(s.t("postRent")+" · "+b.date(r.next)) {
                s.attempt {s.write(b.copy(units=b.units.map {if(it.id==r.id) it.postRent() else it}))}
            }
            Action(s.t("statement")+" · Pro") {s.statement(r)}
            Table(b.statement(r,s::t))
        }
        "expenses"-> {
            Action("+ "+s.t("expense"),true) {s.editing="";s.page=if(s.current==null) "add" else "expense"}
            Action(s.t("post")) {s.attempt {s.write(b.post(s.month))}}
            b.expenses.filter { first(it.date)==s.month }.sortedByDescending { it.date }.forEach { e ->
                Row(Modifier.fillMaxWidth().clickable {s.selected=e.unitId;s.editing=e.id;s.page="expense"}.panel(),verticalAlignment=Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Label(s.t(e.category)+(if(e.recurring) " ↻" else "")+(if(e.receipt.isEmpty()) "" else " ◩"),15,ink,true)
                        Label(b.units.first {it.id==e.unitId}.title+" · "+b.date(e.date),12,muted)
                    }
                    Label(b.money(e.amountCents),15,gold,true)
                }
            }
        }
        "tax"-> {
            Label("IRS Schedule E · "+year,22,ink,true)
            val rows=b.annual(year,s::t,s.pro)
            Action(s.t("annual")+" · Pro",true) {
                if(!s.pro) s.page="pro" else s.attempt {s.export("Schedule-E-$year.pdf",pdf(rows),"application/pdf")}
            }
            Action("Schedule E · CSV") {s.export("Schedule-E-$year.csv",csvText(rows).encodeToByteArray(),"text/csv")}
            Action(s.t("csv")) {s.export("RentLedger.csv",b.csv().encodeToByteArray(),"text/csv")}
            b.units.forEach { r -> Action(s.t("statement")+" · "+r.title+" · Pro") {s.statement(r)} }
            Table(rows)
        }
        else-> Editor(s)
    }
}

fun card(s:Store,hide:Boolean):Bitmap {
    val bitmap=Bitmap.createBitmap(1080,1350,Bitmap.Config.ARGB_8888)
    val canvas=android.graphics.Canvas(bitmap)
    canvas.drawColor(surface.toArgb())
    val paint=Paint(Paint.ANTI_ALIAS_FLAG)
    fun line(value:String,y:Int,n:Int,color:Color=ink) {
        paint.textSize=n.toFloat()
        paint.color=color.toArgb()
        paint.isFakeBoldText=n>=50
        if(paint.measureText(value)>916) paint.textSize*=916/paint.measureText(value)
        canvas.drawText(value,82f,y.toFloat(),paint)
    }
    val v=s.book.totals(s.month.take(7))
    line("RentLedger",140,80,bright)
    line(s.monthName(),245,52)
    line(s.t("flow")+"    "+(if(hide) "••••" else s.book.money(v.flow)),400,60)
    line("NOI    "+(if(hide) "••••" else s.book.money(v.noi)),510,60,gold)
    line(s.t("roll")+"    "+s.book.units.size,690,50)
    s.book.units.take(4).forEachIndexed { i,r ->
        val status=r.through(shift(s.month,months=1)).status(today)
        line((if(hide) s.t("unit")+" "+(i+1) else r.title)+"    ·    "+s.t(status),800+90*i,43,tone(status))
    }
    line(s.t("offline"),1250,42,bright)
    return bitmap
}
@Composable fun Sharing(s:Store) {
    var hide by remember {mutableStateOf(true)}
    ToggleRow(s.t("hide"),hide) {hide=it}
    val image=remember(hide,s.lang,s.month,s.book) {card(s,hide)}
    Image(image.asImageBitmap(),null,Modifier.fillMaxWidth().aspectRatio(.8f))
    Action(s.t("share"),true) {
        val bytes=ByteArrayOutputStream()
        image.compress(Bitmap.CompressFormat.PNG,100,bytes)
        s.export("RentLedger.png",bytes.toByteArray(),"image/png")
    }
}
