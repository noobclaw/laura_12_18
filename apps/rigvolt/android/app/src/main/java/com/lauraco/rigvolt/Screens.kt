package com.lauraco.rigvolt

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType

@Composable fun Entry(label: String, value: String, modifier: Modifier = Modifier,
                      numeric: Boolean = true, edit: (String)->Unit) {
    OutlinedTextField(value,{ edit(it.take(40)) },modifier,singleLine=true,label={Text(label,fontSize=12.sp)},
        keyboardOptions=KeyboardOptions(keyboardType=if(numeric) KeyboardType.Decimal else KeyboardType.Text))
}
fun parse(value: String, max: Double = 100000.0) =
    value.replace(',','.').toDoubleOrNull()?.takeIf { it > 0 && it <= max } ?: 0.0

@Composable fun Step(label: String, value: String, change: (Int)->Unit) {
    Row(verticalAlignment=Alignment.CenterVertically) {
        Text(label,Modifier.weight(1f),color=dim)
        IconButton(onClick={change(-1)}) { Icon(Icons.Default.Remove,"−",tint=gold) }
        Text(value,fontWeight=FontWeight.Bold)
        IconButton(onClick={change(1)}) { Icon(Icons.Default.Add,"+",tint=gold) }
    }
}
@Composable fun Loads(s: Store) {
    val r=s.rig
    var editing by remember { mutableIntStateOf(-1) }
    Panel {
        Text(s.t("daily"),color=dim)
        Text(num(r.wh)+" Wh · "+num(r.ah)+" Ah",color=gold,fontSize=22.sp,fontWeight=FontWeight.Bold)
        Line(s.t("bank"),num(r.bank)+" Ah · "+num(r.bank*r.voltage/1000)+" kWh")
        Line(s.t("solar"),num(r.solar)+" W")
        Line("MPPT",num(r.mppt)+" A · ≥ "+num(r.pvMin)+" V")
        Line(s.t("inverter"),num(r.inverter)+" W")
    }
    Panel {
        Text(s.t("loads"),fontWeight=FontWeight.Bold)
        r.loads.forEachIndexed { i,load ->
            Row(verticalAlignment=Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(if(load.custom) load.name else s.t(load.name),fontWeight=FontWeight.Bold)
                    Text(num(load.watts)+" W × "+num(load.hours)+" h · "+if(load.ac) "AC" else "DC",fontSize=12.sp,color=dim)
                }
                Text(num(load.wh)+" Wh",fontSize=13.sp)
                IconButton(onClick={editing=if(editing==i) -1 else i}) {
                    Icon(Icons.Default.Edit,s.t("hours"),tint=gold)
                }
                IconButton(onClick={editing=-1; s.update(r.copy(loads=r.loads.toMutableList().apply { removeAt(i) }))}) {
                    Icon(Icons.Default.RemoveCircleOutline,s.t("remove"),tint=orange)
                }
            }
            if(editing==i) key(i) {
                LoadEditor(s,load) { changed ->
                    s.update(r.copy(loads=r.loads.toMutableList().apply { set(i,changed) }))
                    editing=-1
                }
            }
        }
        Picker("+ "+s.t("add")+" · "+s.t("loads"),presets.map { s.t(it.name)+" · "+num(it.watts)+" W" }) {
            s.update(r.copy(loads=r.loads + presets[it]))
        }
        HorizontalDivider(color=rule)
        LoadEditor(s,null) { s.update(s.rig.copy(loads=s.rig.loads+it)) }
    }
    Panel {
        Step(s.t("days"),r.days.toString()) { s.update(r.copy(days=(r.days+it).coerceIn(1,5))) }
        Pill(listOf("LiFePO₄ · 85% DoD","AGM · 50% DoD"),if(r.lithium) 0 else 1) { s.update(r.copy(lithium=it==0)) }
        val temps=listOf(20,0,-10,-20)
        Text(s.t("temp"))
        Pill(temps.map(s::temperature),temps.indexOf(r.temp)) { s.update(r.copy(temp=temps[it])) }
        Line(s.t("capacity"),num(r.capacity*100)+"%")
        Freeze(s)
        Step(s.t("sun"),num(r.sun)) { s.update(r.copy(sun=(r.sun+it*0.5).coerceIn(2.5,6.5))) }
        Line(s.t("charger"),"−"+num(r.offset)+" Wh")
        val amps=listOf(0,30,50)
        Pill(amps.map { "$it A" },amps.indexOf(r.charger)) { s.update(r.copy(charger=amps[it])) }
        if(r.charger>0) Step(s.t("drive"),num(r.drive)) { s.update(r.copy(drive=(r.drive+it*0.5).coerceIn(0.0,24.0))) }
        Text("PV η 80% · Vmp ≈ 2 × V · MPPT ≥ 1.5 × Vmp\nMPPT A × 1.25 · AC W × 1.25",fontSize=13.sp,color=dim)
        Text(s.t("verify"),fontSize=13.sp,color=dim)
    }
}
@Composable fun LoadEditor(s: Store, original: Load?, save: (Load)->Unit) {
    var name by remember { mutableStateOf("") }
    var watts by remember { mutableStateOf(original?.let { num(it.watts,5) } ?: "") }
    var hours by remember { mutableStateOf(original?.let { num(it.hours,5) } ?: "") }
    var ac by remember { mutableStateOf(original?.ac ?: false) }
    if(original==null) Entry(s.t("custom")+" · "+s.t("name_label"),name,Modifier.fillMaxWidth(),false) { name=it }
    Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Entry("W",watts,Modifier.weight(1f)) { watts=it }
        Entry(s.t("hours"),hours,Modifier.weight(1f)) { hours=it }
    }
    Row(verticalAlignment=Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { Pill(listOf("DC","AC · 88%"),if(ac) 1 else 0) { ac=it==1 } }
        val w=parse(watts)
        val h=parse(hours,24.0)
        Button(enabled=(original!=null || name.isNotBlank()) && w>0 && h>0,onClick={
            save(Load(original?.name ?: name,w,h,ac,original?.custom ?: true))
            name=""; watts=""; hours=""
        }) { Text(s.t(if(original==null) "add" else "done")) }
    }
}
@Composable fun Results(s: Store, run: Run) {
    val x=run.solution
    if(x==null) {
        Text(if(run.amps==0.0) "0 A · —" else s.t("unsafe_run"),color=orange)
        return
    }
    Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
        Panel(Modifier.weight(1f)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Icon(Icons.Default.Cable,null,tint=green); Text(" "+s.t("gauge"),color=dim,fontSize=13.sp)
            }
            Text(x.cable.awg+" AWG",fontSize=23.sp,fontWeight=FontWeight.Bold)
            Text(num(x.cable.area)+" mm² · "+num(x.percent)+"%",fontSize=12.sp,color=green)
        }
        Panel(Modifier.weight(1f)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Icon(Icons.Default.Bolt,null,tint=gold); Text(" "+s.t("fuse"),color=dim,fontSize=13.sp)
            }
            Text(x.fuse.toString()+" A",fontSize=23.sp,fontWeight=FontWeight.Bold)
            Text(x.type+" · "+num(run.amps)+" A",fontSize=12.sp,color=gold)
        }
    }
}
@Composable fun Caution(s: Store) {
    Text(s.t("protect"),color=gold,fontWeight=FontWeight.Bold)
    Text(s.t("verify"),color=dim,fontSize=13.sp)
}
@Composable fun Wire(s: Store, pro: ()->Unit) {
    val r=s.rig
    val d=r.draft
    var amps by remember { mutableStateOf(num(d.amps,5)) }
    var length by remember(s.metric) { mutableStateOf(num(d.feet*s.scale,5)) }
    val run=d.copy(voltage=r.voltage)
    fun change(next: Run) { s.update(s.rig.copy(draft=next)) }
    Panel {
        Picker(s.t(branches[d.branch]),branches.map(s::t)) { change(d.copy(branch=it,name="")) }
        Entry(s.t("name_label"),d.name,Modifier.fillMaxWidth(),false) { change(d.copy(name=it)) }
        Row(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
            Entry(s.t("current")+" (A)",amps,Modifier.weight(1f)) { amps=it; change(d.copy(amps=parse(it))) }
            Entry(s.t("one_way")+" ("+s.unit+")",length,Modifier.weight(1f)) {
                length=it; change(d.copy(feet=parse(it)/s.scale))
            }
        }
        Line(s.t("round_trip")+" = 2×",s.distance(d.feet*2))
        Pill(listOf(s.t("critical"),s.t("normal_run")),if(d.critical) 0 else 1) { change(d.copy(critical=it==0)) }
        Pill(listOf(s.t("marine"),s.t("auto_wire")),if(d.marine) 0 else 1) { change(d.copy(marine=it==0)) }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(s.t("bundle"),Modifier.weight(1f))
            Switch(d.bundled,{change(d.copy(bundled=it))})
        }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(s.t("extra"),Modifier.weight(1f))
            Switch(d.extra,{change(d.copy(extra=it))})
        }
    }
    Results(s,run)
    Panel {
        run.solution?.let { x ->
            Line(s.t("drop"),num(x.drop,4)+" V · "+num(x.percent,3)+"%")
            Line(s.t("loss"),num(x.loss,3)+" W")
            val base=if(d.marine) x.cable.marine else x.cable.auto
            Line(s.t("limit"),"$base × "+num(d.factor,3)+" = "+num(x.limit,3)+" A")
        }
        Text("ABYC · Cu · ΔV = I × 2L × ρ / mm²\n1.25 × A ≤ "+s.t("fuse")+" ≤ "+s.t("limit"),fontSize=13.sp)
        Caution(s)
        Button(enabled=run.solution!=null,onClick={
            if(r.canSave(s.pro)) s.update(r.copy(schedule=r.schedule+run)) else pro()
        }) { Text(s.t("save")) }
    }
    Panel {
        Line(s.t("schedule"),r.schedule.size.toString()+if(s.pro) "" else " / 3")
        r.schedule.forEachIndexed { i,item ->
            Row(verticalAlignment=Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(s.title(item),fontWeight=FontWeight.Bold)
                    Text(s.summary(item),fontSize=12.sp,color=dim)
                }
                IconButton(onClick={s.update(r.copy(schedule=r.schedule.toMutableList().apply { removeAt(i) }))}) {
                    Icon(Icons.Default.Delete,s.t("remove"),tint=orange)
                }
            }
        }
    }
}
