package com.lauraco.roofseam

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

import android.hardware.*
import kotlin.math.*

@Composable fun Inputs(s:Store,close:()->Unit) {
    val p=s.job.plane
    val f=if(s.metric) 0.0254 else 1.0/12
    val u=if(s.metric) " · m" else " · ft"
    Pick(s.t("type"),kinds.map(s::t),kinds.indexOf(p.kind)) { s.update(p.copy(kind=kinds[it])) }
    NumberField(s,s.t("eave")+u,p.width*f,f..(6000*f)) { s.update(p.copy(width=it/f)) }
    NumberField(s,s.t("run")+u,p.run*f,(0.1*f)..(6000*f)) { s.update(p.copy(run=it/f)) }
    NumberField(s,s.t("rafter")+u,p.height*f,(0.1*f*p.pitch.slope)..(6000*f*p.pitch.slope)) {
        s.update(p.copy(run=it/f/p.pitch.slope))
    }
    if(p.kind=="hip") {
        val mode=when(p.inset) { null -> 0; 0.0 -> 1; else -> 2 }
        Pick(s.t("setback"),listOf("45\u00B0",s.t("equalpitch"),s.t("measured")),mode) {
            s.update(p.copy(inset=when(it) { 0 -> null; 1 -> 0.0; else -> p.span }))
        }
        if(mode==2) NumberField(s,s.t("setback")+u,p.span*f,(0.1*f)..(p.width*f/2)) { s.update(p.copy(inset=it/f)) }
        else PairRow(s.t("setback"),dim(p.span,s.metric))
    }
    NumberField(s,s.t("pitch")+" / 12",p.rise,1.0..24.0) { s.update(p.copy(rise=it)) }
    Pick(s.t("coverage"),widths.map(s::inches),widths.indexOf(p.coverage)) { s.update(p.copy(coverage=widths[it])) }
    Pick(s.t("gauge"),gauges.map(s::t),gauges.indexOf(p.gauge)) { s.update(p.copy(gauge=gauges[it])) }
    Pick(s.t("spacing"),spacings.map(s::inches),spacings.indexOf(p.spacing)) { s.update(p.copy(spacing=spacings[it])) }
    Across {
        Text(s.t("hem")+" +"+s.inches(2),Modifier.weight(1f))
        Switch(checked=p.hem,onCheckedChange={ s.update(p.copy(hem=it)) })
    }
    NumberField(s,s.t("building"),p.building.toDouble(),1.0..9999.0) {
        if(s.pro) s.update(p.copy(building=it.roundToInt())) else { close(); s.page=3 }
    }
    Label(s.t("check"),13,steel)
}

@Composable fun PitchScreen(s:Store) {
    val job=s.job
    val p=job.plane
    var live by remember(job.selected) { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var preview by remember(job.selected) { mutableStateOf<Double?>(null) }
    val q=Pitch(preview ?: p.rise)
    if(live) DisposableEffect(s) {
        val manager=s.host.getSystemService(SensorManager::class.java)
        val sensor=manager?.getDefaultSensor(Sensor.TYPE_GRAVITY) ?: manager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        val listener=object:SensorEventListener {
            override fun onAccuracyChanged(sensor:Sensor?,accuracy:Int) {}
            override fun onSensorChanged(event:SensorEvent) {
                val a=event.values
                val norm=sqrt(a[0]*a[0]+a[1]*a[1]+a[2]*a[2])
                if(norm>1f && live) {
                    val v=Pitch.sensor(a[2].toDouble()/norm)
                    preview=(preview ?: v)*0.8+v*0.2
                }
            }
        }
        if(sensor==null || manager==null || !manager.registerListener(listener,sensor,SensorManager.SENSOR_DELAY_UI)) {
            failed=true
            live=false
        }
        onDispose { manager?.unregisterListener(listener) }
    }
    SheetCard {
        Across {
            Label(num(q.rise)+":12",30,oxide)
            TextButton(onClick={
                if(live) { s.update(p.copy(rise=q.rise)); preview=null }
                live=!live
            }) { Text(s.t(if(live) "hold" else "live")) }
        }
        Blueprint(p,s.metric,q)
        Across {
            Stat(s.t("angle"),num(q.angle)+"°",steel)
            Stat(s.t("slope"),num(q.slope,5))
            Stat(s.t("diagonal"),num(q.hip,5))
        }
        Slider(value=q.rise.toFloat(),onValueChange={ live=false; preview=(it*20).roundToInt()/20.0 },
            valueRange=1f..24f,onValueChangeFinished={
                preview?.let { s.update(p.copy(rise=it)) }
                preview=null
            })
        if(failed) Text(s.t("manual"))
    }
    SheetCard {
        Label(s.t("planes"),20)
        job.planes.forEachIndexed { i,plane ->
            Box(Modifier.fillMaxWidth().clickable { s.change(job.copy(selected=i)) }.padding(vertical=8.dp)) {
                PairRow((if(i==job.selected) "● " else "○ ")+s.label(i),quantity("area",plane.area,s.metric),
                    if(i==job.selected) oxide else ink)
            }
        }
        var add by remember { mutableStateOf(false) }
        var remove by remember { mutableStateOf(false) }
        Across {
            Box(Modifier.weight(1f)) {
                TextButton(onClick={ add=true }) { Text("+ "+s.t("addplane")) }
                DropdownMenu(expanded=add,onDismissRequest={ add=false }) {
                    kinds.forEach { kind ->
                        DropdownMenuItem(text={ Text(s.t(kind)) },onClick={
                            add=false
                            if(s.pro || job.planes.size<2) s.change(job.copy(planes=job.planes+p.copy(kind=kind),selected=job.planes.size))
                            else s.page=3
                        })
                    }
                }
            }
            if(job.planes.size>1) TextButton(onClick={ remove=true }) { Text(s.t("remove")) }
        }
        if(remove) AlertDialog(onDismissRequest={ remove=false },title={ Text(s.t("remove")) },
            confirmButton={ TextButton(onClick={
                remove=false; live=false; preview=null
                s.change(job.copy(planes=job.planes.filterIndexed { i,_ -> i!=job.selected },selected=0))
            }) { Text(s.t("remove")) } },
            dismissButton={ TextButton(onClick={ remove=false }) { Text(s.t("cancel")) } })
    }
}
@Composable fun MetalScreen(s:Store) {
    val job=s.job
    val p=job.plane
    if(job.planes.size>1) Pick("",job.planes.indices.map(s::label),job.selected) { s.change(job.copy(selected=it)) }
    SheetCard {
        Across {
            Label(s.t("elevation"),19,ink,true,Modifier.weight(1f))
            Label(s.t(p.kind),13,oxide,true,Modifier.background(Color(0xfffff0e6),RoundedCornerShape(7.dp)).padding(7.dp))
        }
        Blueprint(p,s.metric)
        Across {
            Stat(s.t("panels"),p.count.toString(),oxide)
            Stat(s.t("coil"),if(s.metric) quantity(p.gauge,p.coil,true) else dim(p.coil*12,false))
            Stat(s.t("coverage"),s.inches(p.coverage))
        }
    }
    SheetCard {
        Across {
            Label(s.t("cuts"),19,ink,true,Modifier.weight(1f))
            TextButton(onClick={ s.shareCuts() }) {
                Icon(Icons.Outlined.FileDownload,null,tint=steel)
                Label(s.t("export"),14,steel)
            }
        }
        Across {
            listOf("pair","length","qty","cuttype").forEachIndexed { i,k ->
                Label(s.t(k),12,Color.DarkGray,true,Modifier.weight(if(i==2) 0.55f else 1f))
            }
        }
        repeat((p.count+1)/2) { i ->
            val c=p.cut(i)
            val n=p.count-i
            HorizontalDivider(color=rule)
            Across {
                Label(if(c.number==n) "$n" else "${c.number} & $n",14,oxide,true,Modifier.weight(1f))
                Label(dim(c.length,s.metric),14,ink,true,Modifier.weight(1f))
                Label(if(c.number==n) "1" else "2",14,ink,true,Modifier.weight(0.55f))
                Label(s.t(if(c.tapered) "tapered" else "square"),13,Color.DarkGray,false,Modifier.weight(1f))
            }
        }
    }
    SheetCard {
        Label(s.t("trim"),20)
        PairRow(s.t("gauge"),s.t(p.gauge))
        PairRow(s.t("clips"),p.clips.toString())
        PairRow(s.t("screws"),(p.clips*2).toString())
        trims.forEach { PairRow(s.t(it),quantity(it,p.trim.getValue(it),s.metric)) }
        Label(s.t("check"),13,steel)
    }
}
@Composable fun Waste(s:Store) {
    NumberField(s,s.t("waste")+" %",s.job.waste,0.0..100.0) { s.change(s.job.copy(customWaste=it)) }
    TextButton(enabled=s.job.customWaste!=null,onClick={ s.change(s.job.copy(customWaste=null)) }) { Text(s.t("auto_waste")) }
}
@Composable fun Takeoff(s:Store) {
    val job=s.job
    val q=remember(job) { job.quote() }
    var baseline by remember { mutableIntStateOf(max(0,job.revisions.lastIndex)) }
    SheetCard {
        OutlinedTextField(job.name,{ s.change(job.copy(name=it.take(44))) },label={ Text(s.t("job")) },singleLine=true)
        Pick(s.t("material"),listOf(s.t("metal"),s.t("shingles")),if(q.metal) 0 else 1) { s.change(job.copy(metal=it==0)) }
        Waste(s)
        HorizontalDivider(color=rule)
        Label(s.t("total")+"   "+usd(q.total),23,moss)
        TextButton(onClick={ s.shareCard() }) { Text(s.t("share")) }
    }
    SheetCard {
        if(!s.metric) PairRow(s.t("roofsq"),num(q.squares,4)+" sq")
        q.keys.forEach { k ->
            Across {
                Label(s.t(k),14,ink,false,Modifier.weight(1f))
                Label(quantity(k,q.quantities.getValue(k),s.metric),14,steel)
                if(k in catalog) Label(usd(q.cents(k)),14)
            }
        }
        HorizontalDivider(color=rule)
        var expanded by remember { mutableStateOf(false) }
        TextButton(onClick={ expanded=!expanded }) { Text(s.t("prices")+" · USD"); Icon(Icons.Outlined.ExpandMore,null) }
        if(expanded) catalog.forEach { k ->
            val f=unitFactor(k,s.metric)
            NumberField(s,s.t(k)+" $/"+unit(k,s.metric).ifEmpty { "1" },q.rates.getValue(k)/f,0.0..(100000/f)) {
                s.change(job.copy(rates=job.rates+(k to it*f)))
            }
        }
    }
    SheetCard {
        Label(s.t("diff"),19)
        if(job.revisions.isNotEmpty()) {
            val old=job.revisions[baseline]
            Pick("",job.revisions.map { "Rev ${it.number} · "+usd(it.total) },baseline) { baseline=it }
            PairRow("Rev ${old.number} → Rev ${q.number}",usd(q.total-old.total),steel)
            (listOf("area","panels","bundles")+catalog).forEach { k ->
                val d=q.delta(old,k)
                val price=q.cents(k)-old.cents(k)
                if(abs(d)>1e-8 || price!=0L) PairRow(s.t(k),(if(d>0) "+" else "")+quantity(k,d,s.metric)+"  "+usd(price))
            }
            TextButton(onClick={ if(s.pro) s.sharePdf(old) else s.page=3 }) {
                Icon(Icons.Outlined.Lock,null)
                Text(s.t("pdf")+" · Rev ${old.number}")
            }
        }
        Button(onClick={ s.change(job.copy(revisions=job.revisions+q)); baseline=job.revisions.size }) {
            Text(s.t("snapshot")+" · Rev ${q.number}")
        }
    }
}
@Composable fun Settings(s:Store) {
    Pick(s.t("language"),languageNames,languages.indexOf(s.lang).coerceAtLeast(0)) { s.settings(language=languages[it]) }
    TextButton(onClick={ s.privacy() }) { Text(s.t("privacy")) }
    Pick(s.t("units"),listOf("ft / in / sq","m / mm / m²"),if(s.metric) 1 else 0) { s.settings(metricUnits=it==1) }
    Waste(s)
    TextButton(onClick={ s.connect(true) }) { Text(s.t("restore")) }
    TextButton(onClick={ s.openLink("https://play.google.com/store/apps/details?id=com.lauraco.roofseam") }) { Text(s.t("rate")) }
}
@Composable fun ProScreen(s:Store) {
    SheetCard {
        Label(s.t("free"),22)
        Text(s.t("basic"))
    }
    SheetCard {
        Label(if(s.pro) s.t("forever") else "RoofSeam Pro",22,oxide)
        Text(s.t("unlimited"))
        Text(s.t("pdf"))
        if(!s.pro) Button(onClick={ s.buy() },enabled=!s.busy) {
            Text(s.t("buy") + (s.product?.oneTimePurchaseOfferDetails?.formattedPrice?.let { " · " + it } ?: ""))
        }
        TextButton(onClick={ s.connect(true) }) { Text(s.t("restore")) }
        Label(s.t("terms"),13,ink,false)
        TextButton(onClick={ s.privacy() }) { Text(s.t("privacy")) }
    }
}
