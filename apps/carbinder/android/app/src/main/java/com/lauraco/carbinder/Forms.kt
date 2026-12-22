package com.lauraco.carbinder

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.unit.dp
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.*

@Composable fun Field(label:String,value:String,change:(String)->Unit) {
    OutlinedTextField(value,change,Modifier.fillMaxWidth(),label={Text(label)},singleLine=true)
}
@Composable fun MainActivity.VehicleForm(old:Vehicle?) {
    var name by remember { mutableStateOf(old?.name.orEmpty()) }
    var vin by remember { mutableStateOf(old?.vin.orEmpty()) }
    var meter by remember { mutableStateOf(old?.meter?.toString().orEmpty()) }
    var kind by remember { mutableIntStateOf(old?.kind ?: 0) }
    var d by remember { mutableIntStateOf(old?.d ?: 0) }
    var u by remember { mutableIntStateOf(old?.u ?: 2) }
    var e by remember { mutableIntStateOf(old?.e ?: 1) }
    var c by remember { mutableIntStateOf(old?.c ?: 0) }
    Field(t("name"),name) { name=it }
    Choice(t("vehicle"),(0..5).map { t("v"+it) },kind) { kind=it }
    Field("VIN",vin) { vin=it }
    Choice(t("distance"),listOf("mi","km",t("hours")),d) { next ->
        if(old!=null && (next==2)!=(old.d==2) && old.entries.isNotEmpty()) error="error_data"
        else {
            if(next!=2 && d!=2 && d!=next) meter=meter.toDoubleOrNull()?.let { (if(next==1) it*1.609344 else it/1.609344).toString() }.orEmpty()
            d=next
        }
    }
    Field(t("meter")+" • "+distances[d],meter) { meter=it }
    Choice(t("volume"),volumes,u) { u=it }
    Choice(t("economy"),economies,e) { e=it }
    Choice(t("currency"),currencies,c) { c=it }
    Action(t("save")) {
        runCatching {
            val n=name.trim()
            val m=meter.toDouble()
            require(book.cars.none { it.name==n && it!=old })
            val base=if(old==null || ((old.d==2)!=(d==2))) Vehicle(n,m,d=d) else old
            val df=if(base.d==d) 1.0 else if(d==1) 1.609344 else 1/1.609344
            val liters=listOf(3.785411784,4.54609,1.0)
            val factor=liters[base.u]/liters[u]
            val v=base.copy(name=n,meter=m,vin=vin,kind=kind,d=d,u=u,e=e,c=c,start=minOf(m,base.start*df),
                entries=base.entries.map { it.copy(meter=it.meter*df,fuel=it.fuel*factor) },
                rules=base.rules.map { it.copy(due=it.due*df,span=it.span*df) })
            val b=if(old==null) book.put(v) else Book(book.cars.map { if(it==old) v else it })
            if(old==null && !allowed(store.pro,b.cars.size)) gate() else commit(b,select=n)
        }.onFailure { error="error_data" }
    }
}
@Composable fun MainActivity.Interval(v:Vehicle,r:Rule) {
    var span by remember { mutableStateOf(r.span.reading()) }
    var months by remember { mutableStateOf(r.months.toString()) }
    var due by remember { mutableStateOf(r.due.reading()) }
    var date by remember { mutableStateOf(r.date) }
    Heading(t("s"+r.kind))
    Field(t("interval")+" • "+distances[v.d],span) { span=it }
    Field(t("months"),months) { months=it }
    Field(t("next_due")+" • "+distances[v.d],due) { due=it }
    Field(t("date")+" YYYY-MM-DD",date) { date=it }
    Action(t("save")) {
        runCatching {
            val new=r.copy(span=span.toDouble(),months=months.toInt(),due=due.toDouble(),date=date)
            commit(book.put(v.copy(rules=v.rules.map { if(it.kind==r.kind) new else it })))
        }.onFailure { error="error_data" }
    }
}
@Composable fun Photo(encoded:String) {
    val photo=remember(encoded) {
        runCatching {
            val bytes=Base64.decode(encoded,Base64.DEFAULT)
            BitmapFactory.decodeByteArray(bytes,0,bytes.size)?.asImageBitmap()
        }.getOrNull()
    }
    if(photo!=null) Image(photo,null,Modifier.fillMaxWidth().heightIn(max=630.dp))
}
@Composable fun MainActivity.EntryForm(v:Vehicle) {
    val completion=if(page=="complete") rule?.kind else null
    var fuelMode by remember { mutableStateOf(page=="fill") }
    var title by remember { mutableStateOf(if(completion!=null) t("s"+completion) else "") }
    var date by remember { mutableStateOf(today()) }
    var meter by remember { mutableStateOf(v.meter.toString()) }
    var cost by remember { mutableStateOf("") }
    var volume by remember { mutableStateOf("") }
    var shop by remember { mutableStateOf("") }
    var photo by remember { mutableStateOf("") }
    var raw by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    fun parse(s:String) {
        raw=s
        val a=parseReceipt(s)
        if(a.shop.isNotEmpty()) shop=a.shop
        if(a.date.isNotEmpty()) date=a.date
        if(a.cost.isNotEmpty()) cost=a.cost
        if(a.meter.isNotEmpty()) meter=a.meter
    }
    fun recognize(bmp:Bitmap,encoded:String) {
        photo=encoded
        val reader=TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        reader.process(InputImage.fromBitmap(bmp,0)).addOnSuccessListener { parse(it.text) }
            .addOnCompleteListener { reader.close();busy=false }
    }
    val scope=rememberCoroutineScope()
    val picker=rememberLauncherForActivityResult(PickVisualMedia()) { uri ->
        if(uri!=null) scope.launch {
            busy=true
            runCatching {
                val result=withContext(Dispatchers.IO) {
                    val bounds=BitmapFactory.Options().apply { inJustDecodeBounds=true;inSampleSize=1 }
                    contentResolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it,null,bounds) }
                    bounds.inJustDecodeBounds=false
                    while(maxOf(bounds.outWidth,bounds.outHeight)/bounds.inSampleSize>2200) bounds.inSampleSize*=2
                    val decoded=contentResolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it,null,bounds)!! }
                    val orientation=runCatching {
                        contentResolver.openInputStream(uri)!!.use {
                            ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION,ExifInterface.ORIENTATION_NORMAL)
                        }
                    }.getOrNull()
                    val angle=when(orientation) {
                        ExifInterface.ORIENTATION_ROTATE_90 -> 90
                        ExifInterface.ORIENTATION_ROTATE_180 -> 180
                        ExifInterface.ORIENTATION_ROTATE_270 -> 270
                        else -> 0
                    }
                    val bmp=if(angle==0) decoded else Bitmap.createBitmap(decoded,0,0,decoded.width,decoded.height,
                        Matrix().apply { postRotate(angle.toFloat()) },true)
                    val buffer=ByteArrayOutputStream()
                    bmp.compress(Bitmap.CompressFormat.JPEG,87,buffer)
                    bmp to Base64.encodeToString(buffer.toByteArray(),Base64.NO_WRAP)
                }
                recognize(result.first,result.second)
            }.onFailure { busy=false;error="error_data" }
        }
    }
    if(completion==null) Choice(t("log_entry"),listOf(t("service"),t("fill")),if(fuelMode) 1 else 0) { fuelMode=it==1 }
    if(!fuelMode) Field(t("service"),title) { title=it }
    Field(t("shop"),shop) { shop=it }
    Field(t("date")+" YYYY-MM-DD",date) { date=it }
    Field(t("meter")+" • "+distances[v.d],meter) { meter=it }
    Field(t("cost")+" • "+currencies[v.c],cost) { cost=it }
    if(fuelMode) Field(t("volume")+" • "+volumes[v.u],volume) { volume=it }
    if(busy) LinearProgressIndicator()
    else Action(t("save")) {
        runCatching {
            val amount=if(fuelMode) volume.toDouble() else 0.0
            require(!fuelMode || amount>0)
            val item=Entry(date,if(fuelMode) t("fuel") else title.ifBlank { t("service") },shop,
                meter.toDouble(),cost.ifBlank { "0" }.toDouble(),amount,photo)
            require(item.valid())
            commit(book.put(v.log(item,completion)),aha=true)
        }.onFailure { error="error_data" }
    }
    OutlinedButton({picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))}) { Text("+ "+t("receipt")) }
    TextButton({
        busy=true
        parse(sample)
        val (bmp,encoded)=receiptImage(sample)
        recognize(bmp,encoded)
    },enabled=!busy) { Text(t("sample")) }
    if(photo.isNotEmpty()) Photo(photo)
    OutlinedTextField(raw,{raw=it},Modifier.fillMaxWidth(),label={Text(t("text_receipt"))})
    TextButton({parse(raw)}) { Text(t("parse_receipt")) }
}
@Composable fun MainActivity.Settings() {
    Choice(t("language"),languages,lang) { language(it) }
    TextButton({privacy()}) { Text(t("privacy")) }
    TextButton({rate()}) { Text(t("rate")) }
    TextButton({gate()}) { Text("♛ "+t("pro")) }
    DataButtons()
}
@Composable fun MainActivity.Paywall() {
    Panel {
        Heading("♛  CarBinder Pro")
        Text(t("unlock"))
        if(store.pro) Tag("Pro ✓")
        else Action(store.product?.oneTimePurchaseOfferDetails?.formattedPrice ?: t("pro")) { store.buy() }
        TextButton({store.restore(true)}) { Text(t("restore_pro")) }
        TextButton({privacy()}) { Text(t("privacy")) }
    }
}
@Composable fun MainActivity.DataButtons() {
    Column(Modifier.fillMaxWidth()) {
      Row(Modifier.horizontalScroll(rememberScrollState())) {
        TextButton({pickCSV.launch(arrayOf("*/*"))}) { Text(t("import_csv")) }
        TextButton({share("csv","text/csv",CSV.export(book).toByteArray())}) { Text(t("export_csv")) }
      }
      Row(Modifier.horizontalScroll(rememberScrollState())) {
        TextButton({page="scan"; batch=null}) { Text(t("scan")) }
        TextButton({undo()}) { Text(t("rollback")) }
      }
      Row(Modifier.horizontalScroll(rememberScrollState())) {
        TextButton({share("cbbackup","application/octet-stream",Archive.encode(book))}) { Text(t("backup")) }
        TextButton({pickBackup.launch(arrayOf("*/*"))}) { Text(t("restore")) }
      }
    }
}
@Composable fun MainActivity.Scanner() {
    val data=batch
    if(data==null) {
        Tag(t("guard_iso")+" ✓  "+book.cars.sumOf { it.entries.count { a -> validDate(a.date) } })
        Action(t("import_csv")) { pickCSV.launch(arrayOf("*/*")) }
        return
    }
    val count=data.rows.count { it.broken }
    Heading(data.source+" • "+data.rows.size)
    if(count>0) {
        var date by remember { mutableStateOf(today()) }
        Tag(t("scan")+" • "+count,red)
        Field(t("date")+" YYYY-MM-DD",date) { date=it }
        Action(t("repair")) { if(validDate(date)) batch=data.repair(date) else error="error_data" }
    } else Action(t("import_csv")) {
        if(!data.permitted(book,store.pro)) gate()
        else runCatching { commit(data.merge(book),true,data.rows.first().name) }.onFailure { error="error_data" }
    }
    data.rows.forEach { r ->
        Panel {
            Text(r.name+" • "+r.item.title)
            Tag(r.raw+" → "+r.item.date,if(r.broken) red else teal)
            Text(r.item.meter.reading()+" "+distances[r.d]+" • "+r.item.cost.fmt(2)+" "+currencies[r.c])
        }
    }
}
