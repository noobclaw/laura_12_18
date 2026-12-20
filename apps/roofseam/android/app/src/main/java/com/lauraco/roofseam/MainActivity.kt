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
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.compose.BackHandler
import androidx.activity.SystemBarStyle
import java.util.Locale

val cream = Color(0xffFAF6F0)
val ink = Color(0xff1C1917)
val rule = Color(0xffE6DDD0)
val oxide = Color(0xffC2410C)
val steel = Color(0xff1E40AF)
val moss = Color(0xff15803D)
val inter = FontFamily(Font(R.font.inter500,FontWeight.Medium),Font(R.font.inter700,FontWeight.Bold))
val tabs = listOf("pitch","metal","takeoff","pro")
val symbols = listOf(Icons.Outlined.SignalCellularAlt,Icons.Outlined.Roofing,Icons.Outlined.Assignment,Icons.Outlined.WorkspacePremium)

fun num(n:Double,d:Int=2) = String.format(Locale.US,"%."+d+"f",n).trimEnd('0').trimEnd('.')
fun usd(cents:Long) = "$"+String.format(Locale.US,"%.2f",cents/100.0)
fun dim(inches:Double,metric:Boolean):String {
    if(metric) return num(inches*25.4)+" mm"
    val v = kotlin.math.floor(inches*1000+0.5)/1000
    return (v/12).toInt().toString()+"′ "+num(v%12,3)+"″"
}
fun unitFactor(k:String,m:Boolean) = when {
    !m -> 1.0
    k in linear -> 0.3048
    k in bySquare -> 9.290304
    k=="area" -> 0.09290304
    else -> 1.0
}
fun unit(k:String,m:Boolean) = when(k) {
    in linear -> if(m) "m" else "ft"
    in bySquare -> if(m) "m²" else "sq"
    "area" -> if(m) "m²" else "ft²"
    else -> ""
}
fun quantity(k:String,v:Double,m:Boolean) = num(v*unitFactor(k,m))+" "+unit(k,m)
fun Store.inches(n:Int) = if(metric) num(n*25.4)+" mm" else "$n″"
fun Store.label(i:Int) = t("building")+" "+job.planes[i].building+" · "+(i+1)+"  "+t(job.planes[i].kind)
fun Store.update(p:Plane) { if(p.valid) change(job.replace(p)) }

class MainActivity:ComponentActivity() {
    private lateinit var s:Store
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(SystemBarStyle.light(0,0),SystemBarStyle.light(0,0))
        s = Store(this)
        s.page = savedInstanceState?.getInt("page") ?: 0
        setContent {
            MaterialTheme(colorScheme=lightColorScheme(primary=oxide,secondary=steel,background=cream,surface=Color.White,onSurface=ink)) {
                Bench(s)
            }
        }
    }
    override fun onSaveInstanceState(outState:Bundle) {
        outState.putInt("page",s.page)
        super.onSaveInstanceState(outState)
    }
    override fun onResume() { super.onResume(); s.connect() }
    override fun onDestroy() { s.close(); super.onDestroy() }
}

@Composable fun Label(text:String,size:Int=15,color:Color=ink,bold:Boolean=true,modifier:Modifier=Modifier) {
    Text(text,modifier,fontFamily=inter,fontSize=size.sp,lineHeight=(size+4).sp,color=color,
        fontWeight=if(bold) FontWeight.Bold else FontWeight.Medium)
}
@Composable fun Across(content:@Composable RowScope.()->Unit) {
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically,
        horizontalArrangement=Arrangement.spacedBy(8.dp),content=content)
}
@Composable fun SheetCard(content:@Composable ColumnScope.()->Unit) {
    val shape = RoundedCornerShape(16.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(Color.White).border(1.dp,rule,shape).padding(14.dp),
        verticalArrangement=Arrangement.spacedBy(12.dp),content=content)
}
@Composable fun PairRow(title:String,value:String,color:Color=ink) {
    Across {
        Label(title,14,ink,false,Modifier.weight(1f))
        Label(value,14,color)
    }
}
@Composable fun RowScope.Stat(title:String,value:String,color:Color=ink) {
    Column(Modifier.weight(1f)) {
        Label(title,12,Color(0xff695f56),false)
        Label(value,18,color)
    }
}
@Composable fun Pick(title:String,options:List<String>,index:Int,select:(Int)->Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Across {
            if(title.isNotEmpty()) Label(title,14,ink,false,Modifier.weight(1f))
            TextButton(onClick={ open=true },modifier=Modifier.weight(1.45f)) {
                Text(options[index])
                Icon(Icons.Outlined.ExpandMore,null)
            }
        }
        DropdownMenu(expanded=open,onDismissRequest={ open=false }) {
            options.forEachIndexed { i,label ->
                DropdownMenuItem(text={ Text(label) },onClick={ open=false; select(i) })
            }
        }
    }
}
@Composable fun NumberField(s:Store,title:String,value:Double,range:ClosedFloatingPointRange<Double>,update:(Double)->Unit) {
    var raw by remember { mutableStateOf<String?>(null) }
    Box(Modifier.fillMaxWidth().clickable { raw=num(value,6) }.padding(vertical=6.dp)) {
        PairRow(title,num(value,4),oxide)
    }
    raw?.let { text ->
        val parsed = text.replace(',','.').toDoubleOrNull()?.takeIf { it in range }
        AlertDialog(onDismissRequest={ raw=null },title={ Text(title) },text={
            OutlinedTextField(text,{ raw=it },singleLine=true,keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Decimal),
                supportingText={ Text(num(range.start,5)+" – "+num(range.endInclusive,4)) })
        },confirmButton={ TextButton(enabled=parsed!=null,onClick={
            if(parsed!=null && text!=num(value,6)) update(parsed)
            raw=null
        }) { Text(s.t("save")) } },dismissButton={ TextButton(onClick={ raw=null }) { Text(s.t("cancel")) } })
    }
}
@OptIn(ExperimentalMaterial3Api::class)
@Composable fun Bench(s:Store) {
    var sheet by remember { mutableStateOf("") }
    BackHandler(s.page!=0 && sheet.isEmpty()) { s.page=0 }
    Column(Modifier.fillMaxSize().background(cream).safeDrawingPadding().imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically) {
            Image(painterResource(R.drawable.brand),null,Modifier.size(46.dp).clip(RoundedCornerShape(10.dp)))
            Label("RoofSeam",24,ink,true,Modifier.padding(start=8.dp).weight(1f))
            IconButton(onClick={ s.shareCard() }) { Icon(Icons.Outlined.IosShare,s.t("share"),tint=ink) }
            IconButton(onClick={ sheet="settings" }) { Icon(Icons.Outlined.Settings,s.t("settings"),tint=ink) }
        }
        HorizontalDivider(color=rule)
        key(s.page) {
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement=Arrangement.spacedBy(15.dp)) {
                Across {
                    Label(s.t(tabs[s.page]),30,ink,true,Modifier.weight(1f))
                    if(s.page<2) Button(onClick={ sheet="edit" },shape=RoundedCornerShape(10.dp)) {
                        Icon(Icons.Outlined.Edit,null,Modifier.size(18.dp))
                        Text(" "+s.t("edit"))
                    }
                }
                when(s.page) {
                    0 -> PitchScreen(s)
                    1 -> MetalScreen(s)
                    2 -> Takeoff(s)
                    else -> ProScreen(s)
                }
            }
        }
        HorizontalDivider(color=rule)
        NavigationBar(containerColor=Color.White,windowInsets=WindowInsets(0)) {
            tabs.forEachIndexed { i,k ->
                NavigationBarItem(selected=s.page==i,onClick={ s.page=i },
                    icon={ Icon(symbols[i],null,tint=if(s.page==i) oxide else Color.DarkGray) },
                    label={ Label(s.t(k),12,if(s.page==i) oxide else Color.DarkGray) },
                    colors=NavigationBarItemDefaults.colors(indicatorColor=Color.White))
            }
        }
    }
    if(sheet.isNotEmpty()) {
        ModalBottomSheet(onDismissRequest={ sheet="" },sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true),containerColor=Color.White) {
            Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
                Label(s.t(sheet),22)
                if(sheet=="edit") Inputs(s) { sheet="" } else Settings(s)
                Button(onClick={ sheet="" }) { Text(s.t("save")) }
            }
        }
    }
}
