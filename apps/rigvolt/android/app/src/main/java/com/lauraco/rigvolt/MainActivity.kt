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
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.text.style.TextAlign
import java.util.Locale

val pine = Color(0xFF0B1510)
val panel = Color(0xFF12231A)
val rule = Color(0xFF213D2F)
val gold = Color(0xFFEAB308)
val green = Color(0xFF22C55E)
val orange = Color(0xFFF97316)
val dim = Color(0xFFB7CBBF)
val inter = FontFamily(Font(R.font.inter500), Font(R.font.inter700, FontWeight.Bold))
fun num(n: Double, digits: Int = 2) =
    String.format(Locale.US,"%.${digits}f",n).trimEnd('0').trimEnd('.')

class MainActivity : ComponentActivity() {
    private lateinit var store: Store
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge()
        store = Store(this)
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(
                primary=gold, onPrimary=pine, background=pine, surface=panel,
                onSurface=Color.White, onBackground=Color.White, outline=rule
            )) {
                ProvideTextStyle(LocalTextStyle.current.copy(fontFamily=inter,fontSize=15.sp,color=Color.White)) {
                    Bench(store)
                }
            }
        }
    }
    override fun onResume() { super.onResume(); store.connect() }
    override fun onDestroy() { store.close(); super.onDestroy() }
}

@Composable fun Panel(modifier: Modifier = Modifier, body: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(17.dp)
    Column(modifier.fillMaxWidth().background(panel,shape).border(1.dp,rule,shape).padding(14.dp),
        verticalArrangement=Arrangement.spacedBy(12.dp),content=body)
}
@Composable fun Line(label: String, value: String) {
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
        Text(label,Modifier.weight(1f),color=dim)
        Text(value,fontWeight=FontWeight.Bold,textAlign=TextAlign.End)
    }
}
@Composable fun Pill(labels: List<String>, index: Int, action: (Int)->Unit) {
    Row(Modifier.clip(CircleShape).background(panel).border(1.dp,rule,CircleShape).padding(3.dp),
        verticalAlignment=Alignment.CenterVertically) {
        labels.forEachIndexed { i,label ->
            Text(label, Modifier.weight(1f,fill=false).clip(CircleShape)
                .background(if(i==index) gold else Color.Transparent)
                .clickable { action(i) }.padding(horizontal=9.dp,vertical=8.dp),
                fontSize=13.sp,lineHeight=16.sp,fontWeight=FontWeight.Bold,
                color=if(i==index) pine else dim,textAlign=TextAlign.Center)
        }
    }
}
@Composable fun Picker(label: String, options: List<String>, choose: (Int)->Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        TextButton(onClick={open=true}) { Text(label+"  ⌄",color=dim,fontSize=14.sp) }
        DropdownMenu(expanded=open,onDismissRequest={open=false}) {
            options.forEachIndexed { i,o ->
                DropdownMenuItem(text={Text(o)},onClick={open=false; choose(i)})
            }
        }
    }
}
@Composable fun Voltage(s: Store) {
    val volts = listOf(12.0,24.0,48.0)
    Box(Modifier.width(154.dp)) {
        Pill(listOf("12V","24V","48V"),volts.indexOf(s.rig.voltage)) {
            s.update(s.rig.copy(voltage=volts[it]))
        }
    }
}
@Composable fun Freeze(s: Store) {
    if(!s.rig.blocked) return
    val shape=RoundedCornerShape(15.dp)
    Row(Modifier.fillMaxWidth().background(Color(0xFF2B2016),shape)
        .border(1.dp,orange.copy(alpha=.4f),shape).padding(12.dp),
        verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(9.dp)) {
        Icon(Icons.Default.AcUnit,null,tint=orange)
        Column(Modifier.weight(1f)) {
            Text(s.t("blocked"),fontWeight=FontWeight.Bold,color=Color(0xFFFF994E))
            Text(s.t("cold"),fontSize=13.sp,lineHeight=17.sp)
        }
        Text(s.temperature(s.rig.temp),fontWeight=FontWeight.Bold,color=orange)
    }
}
enum class Sheet { SETTINGS, PRO, ZOOM }

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun Bench(s: Store) {
    val tabs=listOf("load_tab","wire_tab","flow_tab")
    val icons=listOf(Icons.Default.WbSunny,Icons.Default.Cable,Icons.Default.AccountTree)
    var page by androidx.compose.runtime.saveable.rememberSaveable { mutableIntStateOf(2) }
    var sheet by remember { mutableStateOf<Sheet?>(null) }
    var selected by androidx.compose.runtime.saveable.rememberSaveable { mutableIntStateOf(1) }
    val pro = { sheet=Sheet.PRO }
    Column(Modifier.fillMaxSize().background(pine).safeDrawingPadding().imePadding()) {
        Row(Modifier.padding(horizontal=12.dp,vertical=6.dp),verticalAlignment=Alignment.CenterVertically) {
            Image(painterResource(R.drawable.brand),null,Modifier.size(40.dp).clip(RoundedCornerShape(10.dp)).scale(1.7f))
            Text("RigVolt",Modifier.weight(1f).padding(start=6.dp),fontWeight=FontWeight.Bold,fontSize=24.sp)
            IconButton(onClick=pro,modifier=Modifier.background(gold.copy(alpha=.1f),CircleShape)) {
                Text("♛",color=gold,fontSize=25.sp)
            }
            IconButton(onClick={s.share(false)}) { Icon(Icons.Default.Share,s.t("share")) }
            IconButton(onClick={sheet=Sheet.SETTINGS}) { Icon(Icons.Default.Settings,s.t("settings")) }
        }
        Row(Modifier.padding(horizontal=16.dp,vertical=10.dp),verticalAlignment=Alignment.CenterVertically) {
            Text(s.t(if(page==2) "system" else tabs[page]),Modifier.weight(1f),fontWeight=FontWeight.Bold,fontSize=21.sp)
            Voltage(s)
        }
        key(page) {
            Column(Modifier.weight(1f).align(Alignment.CenterHorizontally).widthIn(max=650.dp)
                .verticalScroll(rememberScrollState()).padding(horizontal=16.dp),
                verticalArrangement=Arrangement.spacedBy(14.dp)) {
                if(page!=2) Freeze(s)
                when(page) {
                    0 -> Loads(s)
                    1 -> Wire(s,pro)
                    else -> {
                        Diagram(s,selected,{selected=it},{sheet=Sheet.ZOOM})
                        val run = s.rig.runs[selected]
                        Row(verticalAlignment=Alignment.CenterVertically) {
                            Text(s.t("wire_tab"),Modifier.weight(1f),fontWeight=FontWeight.Bold)
                            Box(Modifier.widthIn(max=215.dp)) {
                                Picker(s.title(run),branches.take(5).map(s::t)) { selected=it }
                            }
                        }
                        Results(s,run)
                        Freeze(s)
                        Panel {
                            Step(s.t("one_way"),s.distance(run.feet)) { d ->
                                val feet=(run.feet + d * (if(s.metric) 0.25 else 1.0) / s.scale).coerceIn(0.25,500.0)
                                s.update(s.rig.copy(lengths=s.rig.lengths.toMutableList().apply { set(selected,feet) }))
                            }
                            Line(s.t("round_trip")+" 2×",s.distance(run.feet*2))
                            Line(s.t("current"),num(run.amps)+" A · "+num(run.voltage)+" V")
                            run.solution?.let { x ->
                                Line(s.t("drop"),num(x.drop,4)+" V · "+num(x.loss,3)+" W")
                                Line(s.t(if(run.marine) "marine" else "auto_wire"),num(x.limit,3)+" A · ≤ 3%")
                            }
                            Button(enabled=run.solution!=null,onClick={
                                if(s.rig.canSave(s.pro)) { s.update(s.rig.copy(schedule=s.rig.schedule+run)); page=1 }
                                else pro()
                            }) { Text(s.t("save")) }
                            Caution(s)
                        }
                    }
                }
                if(page!=0) Button(modifier=Modifier.fillMaxWidth(),onClick={if(s.pro) s.share(true) else pro()}) {
                    Text(s.t("schedule")+" · PDF / Pro")
                }
                Spacer(Modifier.height(8.dp))
            }
        }
        Row(Modifier.fillMaxWidth().background(panel).padding(vertical=5.dp)) {
            tabs.forEachIndexed { i,key ->
                val color=if(page==i) gold else dim
                Column(Modifier.weight(1f).clickable { page=i }.padding(vertical=5.dp),
                    horizontalAlignment=Alignment.CenterHorizontally) {
                    Icon(icons[i],null,tint=color)
                    Text(s.t(key),fontSize=12.sp,lineHeight=15.sp,color=color,textAlign=TextAlign.Center)
                }
            }
        }
    }
    sheet?.let { mode ->
        ModalBottomSheet(onDismissRequest={sheet=null},containerColor=pine,
            sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true)) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement=Arrangement.spacedBy(14.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically) {
                    Text(when(mode) {
                        Sheet.PRO -> "♛ RigVolt Pro"
                        Sheet.ZOOM -> s.t("system")
                        else -> s.t("settings")
                    },Modifier.weight(1f),fontSize=22.sp,fontWeight=FontWeight.Bold)
                    TextButton(onClick={sheet=null}) { Text(s.t("done")) }
                }
                when(mode) {
                    Sheet.SETTINGS -> Settings(s)
                    Sheet.PRO -> Panel {
                        Text(s.t("benefits"))
                        if(s.pro) Text(s.t("forever"),color=green)
                        else Button(onClick=s::buy,enabled=!s.busy) {
                            Text(s.t("unlock") + (s.product?.oneTimePurchaseOfferDetails?.formattedPrice?.let { " · " + it } ?: ""))
                        }
                    }
                    Sheet.ZOOM -> {
                        Box(Modifier.horizontalScroll(rememberScrollState())) {
                            Diagram(s,selected,{selected=it},{sheet=null},Modifier.width(700.dp))
                        }
                        Results(s,s.rig.runs[selected])
                        Freeze(s)
                    }
                }
                if(mode!=Sheet.ZOOM) TextButton(onClick={s.connect(true)}) { Text(s.t("restore")) }
                if(mode==Sheet.SETTINGS) TextButton(onClick={
                    s.openLink("https://play.google.com/store/apps/details?id="+s.host.packageName)
                }) { Text(s.t("rate")) }
            }
        }
    }
}
@Composable fun Settings(s: Store) {
    Panel {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(s.t("language"),Modifier.weight(1f))
            Picker(languageNames[languages.indexOf(s.lang).coerceAtLeast(0)],languageNames) { s.settings(languages[it]) }
        }
        TextButton(onClick=s::privacy) { Text(s.t("privacy")) }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(s.t("length"),Modifier.weight(1f))
            Box(Modifier.width(115.dp)) { Pill(listOf("ft","m"),if(s.metric) 1 else 0) { s.settings(metricUnits=it==1) } }
        }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(s.t("temperature"),Modifier.weight(1f))
            Box(Modifier.width(115.dp)) { Pill(listOf("°C","°F"),if(s.rig.fahrenheit) 1 else 0) { s.update(s.rig.copy(fahrenheit=it==1)) } }
        }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Text(s.t("voltage"),Modifier.weight(1f)); Voltage(s)
        }
    }
}
