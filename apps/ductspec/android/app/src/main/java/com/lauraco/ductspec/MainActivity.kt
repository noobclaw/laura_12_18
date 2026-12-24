package com.lauraco.ductspec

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
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.runtime.saveable.rememberSaveable

val slate = Color(0xFF0B1220)
val panel = Color(0xFF131E31)
val rule = Color(0xFF1E2D45)
val ice = Color(0xFF06B6D4)
val light = Color(0xFF57E6FF)
val copper = Color(0xFFF97316)
val mint = Color(0xFF10B981)
val soft = Color(0xFFA2B4CC)
private val inter = FontFamily(Font(R.font.inter500,FontWeight.Medium),Font(R.font.inter700,FontWeight.Bold))
private val ductColorScheme = darkColorScheme(primary=light,background=slate,surface=panel,onSurface=Color.White)

class MainActivity:ComponentActivity() {
    private lateinit var store:Store
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        store = Store(this)
        savedInstanceState?.let { b ->
            defaults.keys.forEach { key -> if(b.containsKey(key)) store.v[key]=b.getDouble(key) }
            with(store) {
                name=b.getString("job","")
                address=b.getString("address","")
                model=b.getString("model","")
                notes=b.getString("notes","")
                verdict=b.getString("verdict","pass")
                mode=b.getString("mode","size")
                fixed=b.getBoolean("fixed")
                flex=b.getBoolean("flex")
                branch=b.getBoolean("branch")
                fluid=b.getString("fluid",fluids.first()).takeIf { pro || it in listOf("R-454B","R-410A") } ?: fluids.first()
            }
        }
        setContent {
            MaterialTheme(colorScheme=ductColorScheme) {
                ProvideTextStyle(TextStyle(fontFamily=inter,fontSize=15.sp,fontWeight=FontWeight.Medium,color=Color.White)) {
                    store.Dashboard()
                }
            }
        }
    }
    override fun onSaveInstanceState(outState:Bundle) {
        with(store) {
            v.forEach { (key,value) -> outState.putDouble(key,value) }
            outState.putString("job",name)
            outState.putString("address",address)
            outState.putString("model",model)
            outState.putString("notes",notes)
            outState.putString("verdict",verdict)
            outState.putString("fluid",fluid)
            outState.putString("mode",mode)
            outState.putBoolean("fixed",fixed)
            outState.putBoolean("branch",branch)
            outState.putBoolean("flex",flex)
        }
        super.onSaveInstanceState(outState)
    }
    override fun onResume() { super.onResume(); store.connect() }
    override fun onDestroy() { store.close(); super.onDestroy() }
}

@Composable fun Panel(content:@Composable ColumnScope.()->Unit) {
    val shape = RoundedCornerShape(19.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(panel).border(1.dp,rule,shape).padding(14.dp),
        verticalArrangement=Arrangement.spacedBy(11.dp),content=content)
}
@Composable fun Line(content:@Composable RowScope.()->Unit) {
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(8.dp),
        verticalAlignment=Alignment.CenterVertically,content=content)
}
@Composable fun Chip(label:String,on:Boolean=false,action:()->Unit) {
    val shape = RoundedCornerShape(10.dp)
    Text(label,Modifier.clip(shape).background(if(on) Color(0xFF083142) else rule)
        .border(1.dp,if(on) ice else Color(0xFF30415A),shape).clickable(onClick=action)
        .padding(horizontal=11.dp,vertical=10.dp),color=if(on) light else Color.White,fontSize=13.sp)
}
@Composable fun Pill(label:String,good:Boolean) {
    Text(label,Modifier.background((if(good) mint else copper).copy(alpha=0.15f),RoundedCornerShape(32.dp))
        .padding(horizontal=9.dp,vertical=4.dp),color=if(good) Color(0xFF46E5AE) else copper,
        fontSize=12.sp,fontWeight=FontWeight.Bold)
}
@Composable fun Digits(text:String,size:Int=22,color:Color=Color.White) {
    Text(text,color=color,fontFamily=FontFamily.Monospace,fontWeight=FontWeight.Bold,fontSize=size.sp)
}
@Composable fun Options(title:String,items:List<String>,select:(Int)->Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Chip("$title  ﹀") { open=true }
        DropdownMenu(expanded=open,onDismissRequest={ open=false }) {
            items.forEachIndexed { i,label ->
                DropdownMenuItem(text={ Text(label) },onClick={ open=false; select(i) })
            }
        }
    }
}
@Composable fun Store.Units() = Options(systems[system],systems) { settings(units=it) }

@Composable fun Store.Field(key:String) {
    val u = scale(key,system)
    val x = v.getValue(key)
    val current = u.number(x,4).trimEnd('0').trimEnd('.')
    var draft by remember(key,system) { mutableStateOf(current) }
    var editing by remember(key,system) { mutableStateOf(false) }
    Line {
        Text(t(key),Modifier.weight(1f),color=soft)
        OutlinedTextField(if(editing) draft else current,{ value ->
            draft=value.take(14)
            set(key,u.base(draft.replace(',','.').toDoubleOrNull() ?: Double.NaN))
        },Modifier.width(132.dp).onFocusChanged {
            if(it.isFocused && !editing) draft=current
            editing=it.isFocused
        },isError=!x.isFinite(),singleLine=true,keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Text),
            textStyle=TextStyle(fontFamily=FontFamily.Monospace,fontSize=16.sp,textAlign=TextAlign.End))
        Text(u.unit,color=soft,fontSize=12.sp)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun Store.Dashboard() {
    var page by rememberSaveable { mutableIntStateOf(0) }
    val tabs = listOf("charge","duct","reports")
    val icons = listOf(Icons.Outlined.Speed,Icons.Outlined.ViewInAr,Icons.Outlined.Description)
    Column(Modifier.fillMaxSize().background(slate).safeDrawingPadding().imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal=12.dp,vertical=6.dp),verticalAlignment=Alignment.CenterVertically) {
            Image(painterResource(R.mipmap.ic_launcher),null,Modifier.size(36.dp).clip(RoundedCornerShape(9.dp)))
            Spacer(Modifier.width(7.dp))
            Text("Duct",fontSize=22.sp,fontWeight=FontWeight.Bold)
            Text("Spec",color=light,fontSize=22.sp,fontWeight=FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            IconButton({ modal="pro" }) { Crown() }
            IconButton({ share(snapshot(),"png") }) { Icon(Icons.Outlined.IosShare,t("share"),tint=Color.White) }
            IconButton({ modal="settings" }) { Icon(Icons.Outlined.Settings,t("settings"),tint=Color.White) }
        }
        if(page==0) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal=14.dp),
            horizontalArrangement=Arrangement.spacedBy(7.dp)) {
            fluids.forEachIndexed { i,f ->
                val open = pro || i==0 || i==2
                val shape = RoundedCornerShape(11.dp)
                Row(Modifier.clip(shape).background(if(f==fluid) Color(0xFF083142) else panel)
                    .border(1.dp,if(f==fluid) ice else rule,shape)
                    .clickable { if(open) fluid=f else modal="pro" }.padding(11.dp),
                    horizontalArrangement=Arrangement.spacedBy(6.dp),verticalAlignment=Alignment.CenterVertically) {
                    Text(f,color=if(f==fluid) light else soft)
                    if(i<2) Text("A2L",color=copper,fontSize=11.sp,fontWeight=FontWeight.Bold)
                    if(!open) Icon(Icons.Outlined.Lock,null,Modifier.size(12.dp),tint=soft)
                }
            }
        }
        key(page) {
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(14.dp),
                verticalArrangement=Arrangement.spacedBy(14.dp)) {
                when(page) {
                    0 -> ChargeScreen()
                    1 -> DuctScreen()
                    else -> ReportsScreen()
                }
            }
        }
        NavigationBar(containerColor=panel,windowInsets=WindowInsets(0)) {
            tabs.forEachIndexed { i,k ->
                NavigationBarItem(page==i,{ page=i },icon={ Icon(icons[i],null) },label={
                    Text(t(k),fontSize=11.sp,maxLines=1)
                },colors=NavigationBarItemDefaults.colors(selectedIconColor=light,selectedTextColor=light,
                    indicatorColor=rule,unselectedIconColor=soft,unselectedTextColor=soft))
            }
        }
    }
    if(modal.isNotEmpty()) ModalBottomSheet(onDismissRequest={ modal="" },containerColor=slate,
        sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true)) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(18.dp).imePadding(),
            verticalArrangement=Arrangement.spacedBy(16.dp)) {
            Line {
                Text(if(modal=="pro") "DuctSpec Pro" else t(modal),Modifier.weight(1f),fontWeight=FontWeight.Bold,fontSize=21.sp)
                Chip(t("done"),true) { modal="" }
            }
            when(modal) {
                "settings" -> Panel {
                    Line {
                        Text(t("language"),Modifier.weight(1f))
                        Options(languageNames[languages.indexOf(lang)],languageNames) { settings(languages[it]) }
                    }
                    TextButton({ link() }) { Text(t("privacy")) }
                    Line { Text(t("units"),Modifier.weight(1f)); Units() }
                    if(pro) Field("elevation") else Chip(t("elevation")+" · Pro") { modal="pro" }
                    TextButton({ connect(true) }) { Text(t("restore")) }
                    TextButton({ review() }) { Text(t("rate")) }
                }
                "pro" -> Panel {
                    Crown()
                    Text(t("benefits"))
                    val price = product?.oneTimePurchaseOfferDetails?.formattedPrice
                    if(pro) Pill(t("forever"),true)
                    else Chip(if(price==null) t("storeerror") else t("unlock")+" · "+price,true) {
                        if(price==null) connect() else buy()
                    }
                    TextButton({ connect(true) }) { Text(t("restore")) }
                    Line {
                        TextButton({ link() }) { Text(t("privacy")) }
                        TextButton({ link(true) }) { Text(t("terms")) }
                    }
                }
                "edit" -> ChargeFields()
                "air" -> AirFields()
            }
        }
    }
}

@Composable private fun Crown() {
    Canvas(Modifier.size(25.dp).semantics { contentDescription="Pro" }) {
        val u = size.width/24
        val path = Path().apply {
            moveTo(2*u,19*u); lineTo(u,6*u); lineTo(7*u,11*u); lineTo(12*u,3*u)
            lineTo(17*u,11*u); lineTo(23*u,6*u); lineTo(22*u,19*u); close()
            moveTo(4*u,22*u); lineTo(20*u,22*u)
        }
        drawPath(path,copper,style=Stroke(1.8f*u))
    }
}
