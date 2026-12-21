package com.lauraco.shiftstub

import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import java.time.*

@Composable fun Pick(label:String,options:List<String>,index:Int,select:(Int)->Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        Row(Modifier.fillMaxWidth().clickable { expanded=true }.padding(vertical=13.dp),verticalAlignment=Alignment.CenterVertically) {
            Txt(label,m=Modifier.weight(1f))
            Txt(options[index]+"  ▾",14,blue,m=Modifier.widthIn(max=190.dp))
        }
        DropdownMenu(expanded,{ expanded=false }) {
            options.forEachIndexed { i,v->DropdownMenuItem({Txt(v)}, { expanded=false;select(i) }) }
        }
    }
}
@Composable fun Field(title:String,value:String,numeric:Boolean=true,set:(String)->Unit) {
    OutlinedTextField(value,set,Modifier.fillMaxWidth(),label={Text(title)},singleLine=true,
        keyboardOptions=KeyboardOptions(keyboardType=if(numeric) KeyboardType.Decimal else KeyboardType.Text))
}
@Composable fun Toggle(text:String,value:Boolean,set:(Boolean)->Unit) {
    Row(verticalAlignment=Alignment.CenterVertically) { Txt(text,m=Modifier.weight(1f));Switch(value,set) }
}
private fun String.amount()=replace(',','.').toDouble()
private fun Store.attempt(block:()->Unit) {
    try { block() } catch(_:Exception) { notifyUser("invalid") }
}
@Composable fun Sheets(ui:ConsoleState,d:Display,rows:List<Entry>,period:Period) {
    val s=ui.s
    val b=d.book
    val t=d.t
    val full=Modifier.fillMaxWidth()
    val launcher=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri->
        if(uri!=null) s.attempt {
            val data=requireNotNull(s.host.contentResolver.openInputStream(uri)).use { it.readBytes() }
            if(s.modal=="share") {
                if(s.pro) {
                    ui.imported=Importer(data.decodeToString())
                    ui.open("importcsv")
                }
            } else {
                ui.restore=Ledger.restore(data)
                ui.open("restorefile")
            }
        }
    }
    val modal=s.modal
    if(modal.isEmpty()) return
    val close={ui.open("")}
    Dialog(close,properties=DialogProperties(usePlatformDefaultWidth=false)) {
        Column(Modifier.fillMaxSize().background(Color.White).systemBarsPadding().imePadding().padding(20.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Txt(t(modal),21,bold=true,m=Modifier.weight(1f))
                TextButton(close) { Txt(t("done"),15,blue,true) }
            }
            HorizontalDivider(color=rule)
            key(modal) {
                Column(Modifier.verticalScroll(rememberScrollState()).padding(vertical=12.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
                    when(modal) {
                        "settings"->{
                            Pick(t("language"),languageNames,languages.indexOf(s.lang)) { s.language(languages[it]) }
                            Action(t("privacy"),full,false) { ui.open("privacy") }
                            Pick(t("currency"),currencies,currencies.indexOf(b.currency)) { s.save(b.copy(currency=currencies[it])) }
                            Pick(t("weekstart"),(0L..6L).map { d.date(LocalDate.of(2024,1,1).plusDays(it),"EEEE") },b.first-1) {
                                s.save(b.copy(first=it+1))
                            }
                            Pick(t("period"),cycles.map(t),b.cycle) { s.save(b.copy(cycle=it)) }
                            Action(t("backup"),full) { s.attempt { s.share(b.backup(),"ssbackup","application/octet-stream") } }
                            Action(t("restorefile"),full,false) { launcher.launch(arrayOf("*/*")) }
                            Action(t("rateapp"),full,false) { ui.open("rateapp") }
                            if(b.shifts.any { it.demo }) Action(t("clear"),full,false) { s.save(b.clearDemo()) }
                            if(b.clearDemo().jobs.isEmpty() && b.punchJob.isEmpty())
                                Action(t("reset"),full,false) { ui.save(Ledger.sample(),LocalDate.now()) }
                            Action(t("pro"),full,false) { ui.open("pro") }
                            Txt(b.zoneName,12,muted)
                        }
                        "privacy"->{
                            Txt(t("offline"))
                            Action("https://256btc.com/privacy/",full) { s.link() }
                        }
                        "rateapp"->{
                            Txt(t("review"))
                            Action(t("rateapp"),full) { close();s.review() }
                        }
                        "restorefile"->{
                            val next=ui.restore!!
                            Txt(t("replace"))
                            Txt(t("jobs")+" "+next.jobs.size+" · "+t("shifts")+" "+next.shifts.size)
                            if(b.punchJob.isEmpty()) Action(t("restorefile"),full) {
                                if(s.save(next,true)) { ui.focus=next.today;close() }
                            } else Txt(t("punchout"),16,orange,true)
                        }
                        "punchin"->b.jobs.forEach { j->Action(j.name,full) { ui.save(b.punchIn(j.id),b.today) } }
                        "pro"->{
                            Txt(t("benefits"),18)
                            if(s.pro) Txt(t("forever"),18,green,true) else {
                                val price=s.product?.oneTimePurchaseOfferDetails?.formattedPrice
                                Action(t("unlock")+" · "+(price ?: t("price")),full) { s.buy() }
                            }
                            Action(t("restorebuy"),full,false) { s.connect(true) }
                            TextButton({ui.open("privacy")}) { Txt(t("privacy"),14,blue) }
                        }
                        "share"->{
                            val title=d.range(period)+(if(ui.forecast) " · "+t("forecast") else "")
                            Txt(title,17,bold=true)
                            Toggle(t("hide"),ui.hide) { ui.hide=it }
                            fun logo()=requireNotNull(BitmapFactory.decodeResource(s.host.resources,R.drawable.ic_brand,
                                BitmapFactory.Options().apply { inScaled=false }))
                            Action(t("card"),full) { s.attempt { s.share(d.card(rows.total(),title,ui.hide,logo()),"png","image/png") } }
                            HorizontalDivider(color=rule)
                            Txt(t("pro"),16,blue,true)
                            Action(t("pdf"),full,false) {
                                if(!s.pro) ui.open("pro") else s.attempt { s.share(d.pdf(rows,title,logo()),"pdf","application/pdf") }
                            }
                            Action(t("csv"),full,false) {
                                if(!s.pro) ui.open("pro") else s.attempt { s.share(b.csv().encodeToByteArray(),"csv","text/csv") }
                            }
                            Action(t("importcsv"),full,false) {
                                if(!s.pro) ui.open("pro") else launcher.launch(arrayOf("*/*"))
                            }
                        }
                        "importcsv"->{
                            val imp=ui.imported!!
                            var map by remember { mutableStateOf(imp.suggested) }
                            var dayFirst by remember { mutableStateOf(false) }
                            fields.forEachIndexed { i,k->
                                Pick(t(k),listOf("—")+imp.headers,map[i]+1) { n->map=map.toMutableList().apply { set(i,n-1) } }
                            }
                            Toggle("DD/MM/YYYY",dayFirst) { dayFirst=it }
                            val preview=remember(map,dayFirst) { runCatching { imp.merge(b,map,dayFirst) }.getOrNull() }
                            if(preview==null) Txt(t("invalid"),15,orange) else {
                                Txt(t("jobs")+" +"+(preview.jobs.size-b.jobs.size)+" · "+t("shifts")+" +"+(preview.shifts.size-b.shifts.size))
                                Action(t("save"),full) { if(s.pro) ui.save(preview,preview.shifts.lastOrNull()?.start?.local(b.zone)?.toLocalDate()) else ui.open("pro") }
                            }
                        }
                        "taxes"->{
                            var tax by remember { mutableStateOf(b.tax.toString()) }
                            var deduction by remember { mutableStateOf(b.deduction.toString()) }
                            Field(t("tax"),tax) { tax=it }
                            Field(t("deduction"),deduction) { deduction=it }
                            Action(t("save"),full) { s.attempt {
                                if(s.pro) ui.save(b.copy(tax=tax.amount(),deduction=deduction.amount())) else ui.open("pro")
                            } }
                        }
                        "job"->JobEditor(ui,d)
                        "shift"->ShiftEditor(ui,d)
                    }
                }
            }
        }
    }
}
@Composable private fun JobEditor(ui:ConsoleState,d:Display) {
    val j=ui.editJob
    val b=d.book
    val t=d.t
    val v=remember { mutableStateListOf(j.name,j.rate.toString(),j.pause.toString(),j.threshold.toString(),
        j.flat.toString(),j.night.toString(),clock(j.nightFrom),clock(j.nightTo),j.weekend.toString()) }
    var weekly by remember { mutableStateOf(j.weekly) }
    var mode by remember { mutableIntStateOf(if(j.flat>0) 2 else if(j.multiplier==2.0) 1 else 0) }
    listOf("name","rate","pause","threshold","flat","night","from","to","weekendrate").forEachIndexed { i,k->
        if(i==3) Pick(t("ot"),listOf(t("daily"),t("weekly")),if(weekly) 1 else 0) { weekly=it==1 }
        if(i==4) Pick(t("otrate"),listOf("1.5×","2×",t("flat")),mode) { mode=it }
        if(i!=4 || mode==2) Field(t(k),v[i],i !in listOf(0,6,7)) { v[i]=it }
    }
    Txt(t("recalculate"),13,muted)
    Action(t("save"),Modifier.fillMaxWidth()) { ui.s.attempt {
        val next=j.copy(name=v[0].trim(),rate=v[1].amount(),pause=v[2].toInt(),weekly=weekly,threshold=v[3].amount(),
            multiplier=if(mode==1) 2.0 else 1.5,flat=if(mode==2) v[4].amount().also { require(it>0) } else 0.0,
            night=v[5].amount(),nightFrom=parseTime(v[6]),nightTo=parseTime(v[7]),weekend=v[8].amount(),demo=false)
        val exists=j in b.jobs
        if(!exists && !b.canAdd(ui.s.pro)) ui.open("pro")
        else ui.save(b.copy(jobs=if(exists) b.jobs.map { if(it.id==j.id) next else it } else b.jobs+next))
    } }
    if(j in b.jobs && b.punchJob!=j.id && b.shifts.none { it.job==j.id })
        Action(t("delete"),Modifier.fillMaxWidth(),false) { ui.save(b.copy(jobs=b.jobs-j)) }
}
@Composable private fun ShiftEditor(ui:ConsoleState,d:Display) {
    val b=d.book
    val t=d.t
    val x=ui.editShift
    val a=x?.start?.local(b.zone)
    val end=x?.end?.local(b.zone)
    var job by remember { mutableIntStateOf(b.jobs.indexOfFirst { it.id==x?.job }.coerceAtLeast(0)) }
    var date by remember { mutableStateOf((a?.toLocalDate() ?: ui.focus).toString()) }
    var start by remember { mutableStateOf(clock(a?.minuteOfDay() ?: 1140)) }
    var stop by remember { mutableStateOf(clock(end?.minuteOfDay() ?: 210)) }
    var pause by remember { mutableStateOf((x?.pause ?: b.jobs[job].pause).toString()) }
    var tips by remember { mutableStateOf((x?.tips ?: 0.0).toString()) }
    var planned by remember { mutableStateOf(x?.planned ?: ui.forecast) }
    Pick(t("job"),b.jobs.map { it.name },job) { job=it;pause=b.jobs[it].pause.toString() }
    Field(t("date")+" · YYYY-MM-DD",date,false) { date=it }
    Field(t("start")+" · HH:mm",start,false) { start=it }
    Field(t("end")+" · HH:mm",stop,false) { stop=it }
    if(runCatching { parseTime(stop)<=parseTime(start) }.getOrDefault(false)) Txt(t("nextday"),15,orange,true)
    Field(t("pause"),pause) { pause=it }
    Field(t("tips"),tips) { tips=it }
    Toggle(t("planned"),planned) { planned=it }
    Action(t("save"),Modifier.fillMaxWidth()) { ui.s.attempt {
        val day=LocalDate.parse(date)
        val f=parseTime(start)
        val l=parseTime(stop)
        val first=if(a!=null && day==a.toLocalDate() && f==a.minuteOfDay()) a.toEpochSecond() else day.at(f,b.zone)
        val last=if(end!=null && first==x?.start && l==end.minuteOfDay()) end.toEpochSecond()
            else day.plusDays(if(l<=f) 1L else 0L).at(l,b.zone)
        val next=Shift(b.jobs[job].id,first,last,pause.toInt(),tips.amount(),planned,id=x?.id ?: uid())
        ui.save(b.copy(shifts=b.shifts.filterNot { it.id==x?.id }+next),day,planned)
    } }
    if(x!=null) {
        var confirm by remember { mutableStateOf(false) }
        Action(t(if(confirm) "confirm" else "delete"),Modifier.fillMaxWidth(),false) {
            if(confirm) ui.save(b.copy(shifts=b.shifts-x)) else confirm=true
        }
    }
}
