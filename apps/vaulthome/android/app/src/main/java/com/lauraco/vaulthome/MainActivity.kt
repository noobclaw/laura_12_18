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

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.ui.text.TextStyle
import java.util.Base64

val linen=Color(0xFFFAF7F2)
val ink=Color(0xFF231F1B)
val muted=Color(0xFF6B6258)
val bronze=Color(0xFFB87D2B)
val edge=Color(0xFFE6DFD5)
val palette=listOf(bronze,Color(0xFF557865),Color(0xFF89634C),Color(0xFF57718A),Color(0xFFA15947))
val inter=FontFamily(Font(R.font.inter500,FontWeight.Medium),Font(R.font.inter700,FontWeight.Bold))
val serif=FontFamily.Serif
val tabs=listOf("inventory","boxes","claim")
val tabIcons=listOf(Icons.Outlined.Home,Icons.Outlined.QrCode,Icons.Outlined.Description)
val between=Arrangement.SpaceBetween
val center=Alignment.CenterVertically

class MainActivity:ComponentActivity() {
    private lateinit var vault:Vault
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        vault=Vault(Store(this))
        setContent {
            MaterialTheme(colorScheme=lightColorScheme(primary=bronze,background=linen,
                onBackground=ink,onSurface=ink,surface=Color.White,surfaceContainerHigh=linen)) {
                ProvideTextStyle(TextStyle(fontFamily=inter,fontSize=14.sp,color=ink)) {
                    Catalog(vault)
                }
            }
        }
    }
    override fun onResume() { super.onResume(); vault.store.connect() }
    override fun onDestroy() { vault.store.close(); super.onDestroy() }
}

@Composable fun Heading(text:String,size:Int=26,modifier:Modifier=Modifier) {
    Text(text,modifier,fontFamily=serif,fontWeight=FontWeight.Bold,fontSize=size.sp,lineHeight=(size+5).sp)
}
@Composable fun Action(icon:ImageVector,title:String,tint:Color=ink,click:()->Unit) {
    IconButton(onClick=click,modifier=Modifier.size(39.dp)) { Icon(icon,title,tint=tint) }
}
@Composable fun MenuButton(label:String,choices:List<String>,icon:ImageVector?=null,select:(Int)->Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        if(icon!=null) Action(icon,label) { open=true }
        else TextButton(onClick={open=true}) { Text(label); Icon(Icons.Outlined.ExpandMore,null) }
        DropdownMenu(expanded=open,onDismissRequest={open=false}) {
            choices.forEachIndexed { i,choice ->
                DropdownMenuItem(text={Text(choice)},onClick={open=false; select(i)})
            }
        }
    }
}

@Composable fun Catalog(v:Vault) {
    val h=v.home
    var tab by rememberSaveable { mutableIntStateOf(0) }
    var q by rememberSaveable { mutableStateOf("") }
    var filter by rememberSaveable { mutableStateOf("") }
    var expanded by remember { mutableStateOf(setOf("room1")) }
    var folded by remember { mutableStateOf(emptySet<String>()) }
    fun move(bin:Bin,room:Room) {
        if(v.write(h.move(bin.id,room.id))) {
            expanded=expanded+room.id
            filter=""
        }
    }
    Column(Modifier.fillMaxSize().background(linen).safeDrawingPadding().imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal=16.dp,vertical=8.dp),verticalAlignment=center) {
            Heading("VaultHome",30,Modifier.weight(1f))
            Action(Icons.Outlined.IosShare,v.t("share")) { v.open("share") }
            Action(Icons.Outlined.Settings,v.t("settings")) { v.open("settings") }
            IconButton({v.open("unlock")},Modifier.size(39.dp)) {
                Icon(painterResource(R.drawable.crown),v.t("unlock"),tint=bronze)
            }
        }
        HorizontalDivider(Modifier.padding(horizontal=18.dp),color=edge)
        key(tab) {
            LazyColumn(Modifier.weight(1f).fillMaxWidth(),contentPadding=PaddingValues(17.dp),
                verticalArrangement=Arrangement.spacedBy(13.dp)) {
                if(tab==0) {
                    item { Overview(v) }
                    item {
                        Row(Modifier.fillMaxWidth().background(Color(0xFFEFEAE3),RoundedCornerShape(14.dp))
                            .padding(start=12.dp,end=4.dp,top=3.dp,bottom=3.dp),verticalAlignment=center) {
                            Icon(Icons.Outlined.Search,null,tint=muted)
                            BasicTextField(q,{q=it},Modifier.weight(1f).padding(start=8.dp),singleLine=true,
                                textStyle=TextStyle(color=ink,fontSize=16.sp),
                                decorationBox={ inner ->
                                    if(q.isEmpty()) Text(v.t("search"),color=muted,fontSize=15.sp)
                                    inner()
                                })
                            if(q.isNotEmpty()) Action(Icons.Outlined.Close,v.t("cancel")) { q="" }
                            MenuButton(v.t("allrooms"),listOf(v.t("allrooms"))+h.rooms.map { it.name },Icons.Outlined.Tune) {
                                filter=h.rooms.getOrNull(it-1)?.id.orEmpty()
                            }
                        }
                    }
                    item {
                        Row(Modifier.fillMaxWidth(),between,center) {
                            Heading(v.t("rooms"),modifier=Modifier.weight(1f))
                            Button(onClick={v.open("add")}) { Icon(Icons.Outlined.Add,null); Text(v.t("add")) }
                        }
                    }
                    items(h.rooms.filter { r -> filter==r.id || h.rooms.none { it.id==filter } },key={it.id}) { room ->
                        val all=q.isBlank() || room.name.contains(q,true)
                        val bins=h.boxes.filter { b -> b.room==room.id && (all || b.code==q || b.name.contains(q,true) ||
                            h.items.any { it.box==b.id && it.matches(q) }) }
                        val open=room.id in expanded || q.isNotBlank()
                        if(all || bins.isNotEmpty()) {
                            Paper {
                                val index=h.rooms.indexOf(room)
                                val color=palette[index%palette.size]
                                Row(Modifier.fillMaxWidth().clickable {
                                    expanded=if(open) expanded-room.id else expanded+room.id
                                }.padding(vertical=13.dp),verticalAlignment=center) {
                                    Icon(if(index==0) Icons.Outlined.Chair else Icons.Outlined.Garage,null,
                                        Modifier.size(36.dp).background(color.copy(alpha=.12f),RoundedCornerShape(10.dp)).padding(6.dp),tint=color)
                                    Text(room.name,Modifier.weight(1f).padding(horizontal=9.dp),fontWeight=FontWeight.Bold,fontSize=18.sp)
                                    Text(h.money(h.subtotal(room.id)),fontWeight=FontWeight.Bold,fontSize=16.sp)
                                    Icon(if(open) Icons.Outlined.ExpandMore else Icons.Outlined.ChevronRight,null,tint=muted)
                                }
                                if(open) {
                                    HorizontalDivider(color=edge)
                                    for(bin in bins) key(bin.id) {
                                        val show=bin.id !in folded || q.isNotBlank()
                                        val children=h.items.filter { it.box==bin.id && (all || bin.code==q || bin.name.contains(q,true) || it.matches(q)) }
                                        Row(Modifier.fillMaxWidth().padding(start=16.dp).height(IntrinsicSize.Min),verticalAlignment=center) {
                                            Connector(true)
                                            Row(Modifier.weight(1f).clickable {
                                                folded=if(show) folded+bin.id else folded-bin.id
                                            }.padding(vertical=12.dp),verticalAlignment=center) {
                                                Icon(Icons.Outlined.Inventory2,null,Modifier.size(20.dp),tint=bronze)
                                                Text(bin.name,Modifier.weight(1f).padding(start=7.dp),color=muted)
                                                Icon(if(show) Icons.Outlined.ExpandMore else Icons.Outlined.ChevronRight,null,Modifier.size(17.dp))
                                            }
                                            BinMenu(v,bin)
                                        }
                                        if(show) {
                                            children.forEachIndexed { i,item ->
                                                Row(Modifier.fillMaxWidth().padding(start=45.dp).height(IntrinsicSize.Min)
                                                    .clickable { v.open("edit",item=item) },verticalAlignment=center) {
                                                    Connector(i==children.lastIndex)
                                                    Thumb(item)
                                                    Column(Modifier.weight(1f).padding(horizontal=8.dp,vertical=9.dp)) {
                                                        Text(item.name,fontSize=14.sp,fontWeight=FontWeight.Medium)
                                                        Text(item.notes.ifBlank { item.serial },fontSize=12.sp,color=muted,maxLines=1,overflow=TextOverflow.Ellipsis)
                                                    }
                                                    Text(h.money(item.value))
                                                    Icon(Icons.Outlined.ChevronRight,null,Modifier.size(17.dp),tint=muted)
                                                }
                                                HorizontalDivider(Modifier.padding(start=109.dp),color=edge)
                                            }
                                            Row(Modifier.fillMaxWidth(),between,center) {
                                                Box(Modifier.weight(1f)) { MoveButton(v,bin,::move) }
                                                Action(Icons.Outlined.Add,v.t("add"),bronze) { v.open("add",bin=bin) }
                                            }
                                        }
                                    }
                                    Row(Modifier.fillMaxWidth(),between,center) {
                                        MenuButton(v.t("room"),listOf(v.t("rename"),v.t("delete")),Icons.Outlined.MoreHoriz) {
                                            v.open(if(it==0) "rename" else "delete",room=room)
                                        }
                                        TextButton({v.open("addbox",room=room)}) { Text(v.t("addbox")) }
                                    }
                                }
                            }
                        }
                    }
                } else if(tab==1) {
                    item { Heading(v.t("boxes")) }
                    item { Button({v.pdf(true)},enabled=h.boxes.isNotEmpty()) { Text(v.t("labels")+if(v.store.pro) "" else " · Pro") } }
                    items(h.boxes,key={it.id}) { bin ->
                        Paper {
                            Column(Modifier.fillMaxWidth().padding(vertical=12.dp),horizontalAlignment=Alignment.CenterHorizontally) {
                                Text(bin.name,fontWeight=FontWeight.Bold,fontSize=18.sp)
                                Text(h.rooms.first { it.id==bin.room }.name,color=muted)
                                val qr=remember(bin.code) { Reports.qr(bin.code).asImageBitmap() }
                                Image(qr,bin.name,Modifier.size(206.dp),filterQuality=FilterQuality.None)
                                Row(Modifier.fillMaxWidth(),between,center) {
                                    Box(Modifier.weight(1f)) { MoveButton(v,bin,::move) }
                                    BinMenu(v,bin)
                                }
                            }
                        }
                    }
                } else {
                    item { Heading(v.t("binder")) }
                    item { Overview(v) }
                    item { Button({v.pdf(false)}) { Text(v.t("exportpdf")+if(v.store.pro) "" else " · Pro") } }
                    items(h.items,key={it.id}) { item ->
                        Row(Modifier.fillMaxWidth(),verticalAlignment=center) {
                            Thumb(item)
                            Column(Modifier.weight(1f).padding(horizontal=8.dp)) {
                                Text(item.name,fontWeight=FontWeight.Bold)
                                Text(item.serial+" · "+item.purchase,color=muted,fontSize=12.sp)
                            }
                            Text(h.money(item.value))
                        }
                    }
                }
                if(tab!=2) item {
                    Column {
                        Row(Modifier.fillMaxWidth(),between,center) {
                            TextButton({v.open("addroom")}) { Text(v.t("addroom")) }
                            MenuButton(h.currency,currencies) { v.write(h.copy(currency=currencies[it])) }
                        }
                        Row(Modifier.fillMaxWidth(),between,center) {
                            TextButton({v.open("scan")},Modifier.weight(1f)) { Text(v.t("scan")) }
                            TextButton({v.open("csv")},Modifier.weight(1f)) { Text(v.t("csv")) }
                        }
                        if(h.items.any { it.id.startsWith("demo-") })
                            TextButton({v.write(h.clearDemo())}) { Text(v.t("clear")) }
                    }
                }
            }
        }
        HorizontalDivider(color=edge)
        Row(Modifier.fillMaxWidth().background(Color.White.copy(alpha=.6f))) {
            tabs.forEachIndexed { index,key ->
                val color=if(tab==index) Color(0xFF995F16) else muted
                Column(Modifier.weight(1f).clickable { tab=index }.padding(vertical=9.dp),
                    horizontalAlignment=Alignment.CenterHorizontally) {
                    Icon(tabIcons[index],null,tint=color)
                    Text(v.t(key),fontSize=11.sp,color=color,fontWeight=FontWeight.Bold)
                }
            }
        }
    }
    v.panel?.let { key(it) { Editor(v,it) } }
    if(v.paywall) Paywall(v)
    if(v.privacy) Privacy(v)
}

@Composable fun Paper(content:@Composable ColumnScope.()->Unit) {
    Column(Modifier.fillMaxWidth().background(Color.White,RoundedCornerShape(18.dp))
        .border(1.dp,edge,RoundedCornerShape(18.dp)).padding(horizontal=13.dp),content=content)
}
@Composable fun Connector(last:Boolean) {
    Canvas(Modifier.fillMaxHeight().width(19.dp)) {
        val mid=size.height/2
        val p=Path().apply {
            moveTo(1f,0f)
            lineTo(1f,mid-8.dp.toPx())
            quadraticBezierTo(1f,mid,size.width-4.dp.toPx(),mid)
            if(!last) { moveTo(1f,mid-8.dp.toPx()); lineTo(1f,size.height) }
        }
        drawPath(p,Color(0xFFDAC6A9),style=androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx()))
    }
}
@Composable fun Thumb(item:Item,large:Boolean=false) {
    val image=remember(item.photo) {
        if(item.photo.isEmpty()) null else runCatching {
            val bytes=Base64.getDecoder().decode(item.photo)
            BitmapFactory.decodeByteArray(bytes,0,bytes.size)?.asImageBitmap()
        }.getOrNull()
    }
    val modifier=if(large) Modifier.fillMaxWidth().height(180.dp) else Modifier.size(40.dp).clip(RoundedCornerShape(9.dp))
    if(image!=null) Image(image,null,modifier,contentScale=if(large) ContentScale.Fit else ContentScale.Crop)
    else Icon(Icons.Outlined.Inventory2,null,modifier.background(linen).padding(7.dp),tint=bronze)
}
@Composable fun MoveButton(v:Vault,b:Bin,move:(Bin,Room)->Unit) {
    val other=v.home.rooms.filter { it.id!=b.room }
    when(other.size) {
        0 -> TextButton({v.open("addroom")}) { Text(v.t("addroom")) }
        1 -> TextButton({move(b,other[0])}) { Text(v.t("move")+" → "+other[0].name) }
        else -> MenuButton(v.t("move"),other.map { it.name }) { move(b,other[it]) }
    }
}
@Composable fun BinMenu(v:Vault,b:Bin) {
    MenuButton(b.name,listOf(v.t("rename"),v.t("delete")),Icons.Outlined.MoreHoriz) {
        v.open(if(it==0) "rename" else "delete",bin=b)
    }
}
@Composable fun Overview(v:Vault) {
    val h=v.home
    val sums=remember(h) { h.rooms.map { h.subtotal(it.id) } }
    Column(verticalArrangement=Arrangement.spacedBy(11.dp)) {
        Row(Modifier.fillMaxWidth(),verticalAlignment=center) {
            Column(Modifier.weight(.55f),verticalArrangement=Arrangement.spacedBy(4.dp)) {
                Text(v.t("replacement").uppercase(),fontSize=10.sp,letterSpacing=1.sp,fontWeight=FontWeight.Bold,color=muted)
                val amount=h.money(h.total)
                Heading(amount,when { amount.length<=7 -> 42; amount.length<=11 -> 29; else -> 20 })
                val counts=listOf(h.rooms.size to "rooms",h.boxes.size to "bins",h.items.size to "items")
                Text(counts.joinToString(" · ") { it.first.toString()+" "+v.t(it.second).lowercase() },fontSize=12.sp,color=muted)
            }
            Image(painterResource(R.drawable.crest),null,Modifier.weight(.45f))
        }
        if(h.total>0) Row(Modifier.fillMaxWidth().height(10.dp),horizontalArrangement=Arrangement.spacedBy(2.dp)) {
            sums.forEachIndexed { i,sum ->
                if(sum>0) Box(Modifier.fillMaxHeight().weight(sum.toFloat()/h.total).background(palette[i%palette.size],CircleShape))
            }
        }
        h.rooms.indices.chunked(2).forEach { pair ->
            Row(Modifier.fillMaxWidth(),between,center) {
                pair.forEach { i ->
                    Row(Modifier.weight(1f),horizontalArrangement=if(i%2==0) Arrangement.Start else Arrangement.End,verticalAlignment=center) {
                        Box(Modifier.size(9.dp).background(palette[i%palette.size],CircleShape))
                        Text(h.rooms[i].name,Modifier.weight(1f,fill=false).padding(horizontal=6.dp),color=muted,fontSize=12.sp)
                        Text(h.money(sums[i]),fontSize=13.sp,fontWeight=FontWeight.Bold)
                    }
                }
            }
        }
    }
}
