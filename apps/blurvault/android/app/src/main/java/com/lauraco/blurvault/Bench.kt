package com.lauraco.blurvault

import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val ink=Color(0xff0f172a)
private val signal=Color(0xffe11d48)
private val teal=Color(0xff0d9488)
private val slate=Color(0xff1e293b)
private val paper=Color(0xfff8fafc)
private val border=Color(0xffcbd5e1)
private val rounded=RoundedCornerShape(10.dp)
private val inter=FontFamily(Font(R.font.inter500),Font(R.font.inter700,FontWeight.Bold))
private fun Modifier.card(bg:Color=Color.White,line:Color=border)=clip(rounded).background(bg)
    .border(1.5.dp,line,rounded)

@Composable private fun Tool(icon:ImageVector,title:String,enabled:Boolean=true,action:()->Unit) {
    IconButton(onClick=action,enabled=enabled,modifier=Modifier.size(37.dp)) {
        Icon(icon,title,Modifier.size(21.dp))
    }
}
@Composable private fun Crown(action:()->Unit) {
    IconButton(onClick=action,modifier=Modifier.size(37.dp)) {
        Canvas(Modifier.size(22.dp)) {
            val u=size.width/24f
            val p=Path().apply {
                moveTo(2*u,6*u); lineTo(7*u,10*u); lineTo(12*u,3*u); lineTo(17*u,10*u)
                lineTo(22*u,6*u); lineTo(20*u,18*u); lineTo(4*u,18*u); close()
                moveTo(5*u,21*u); lineTo(19*u,21*u)
            }
            drawPath(p,ink,style=Stroke(1.8f*u))
        }
    }
}
@Composable fun Bench(a:MainActivity) {
    val t=a.store::t
    MaterialTheme(colorScheme=lightColorScheme(primary=signal,onSurface=ink,surface=Color.White,background=paper)) {
        ProvideTextStyle(MaterialTheme.typography.bodyMedium.copy(fontFamily=inter,color=ink)) {
            Box(Modifier.fillMaxSize().background(paper).safeDrawingPadding()) {
                Column(Modifier.fillMaxSize()) {
                    Row(Modifier.fillMaxWidth().padding(14.dp,6.dp),verticalAlignment=Alignment.CenterVertically) {
                        Text("BlurVault",fontSize=24.sp,letterSpacing=(-1).sp,fontWeight=FontWeight.Bold)
                        Spacer(Modifier.width(7.dp))
                        Row(Modifier.weight(1f),verticalAlignment=Alignment.CenterVertically) {
                            Row(Modifier.background(Color(0xffdff5ef),RoundedCornerShape(18.dp)).padding(7.dp,3.dp),
                                verticalAlignment=Alignment.CenterVertically) {
                                Icon(Icons.Outlined.VerifiedUser,null,Modifier.size(15.dp),tint=teal)
                                Text(" "+t("offline"),fontSize=11.sp,fontWeight=FontWeight.Bold,color=teal,maxLines=1)
                            }
                        }
                        Tool(Icons.Outlined.IosShare,t("proof")) { a.share() }
                        Crown { a.sheet="pro" }
                        Tool(Icons.Outlined.Settings,t("settings")) { a.sheet="settings" }
                    }
                    Row(Modifier.padding(horizontal=15.dp).background(Color(0xffe8edf3),rounded).padding(3.dp)) {
                        modes.forEachIndexed { i,key ->
                            val on=a.mode==i
                            Row(Modifier.weight(if(on) 1.18f else 1f).clip(rounded)
                                .background(if(on) Color.White else Color.Transparent)
                                .clickable { if(!on) a.switch(i) }.heightIn(min=36.dp),
                                horizontalArrangement=Arrangement.Center,verticalAlignment=Alignment.CenterVertically) {
                                if(on) Icon(listOf(Icons.Outlined.Photo,Icons.Outlined.Description,Icons.Outlined.Shield)[i],
                                    null,Modifier.size(16.dp),tint=signal)
                                Text(t(key),color=if(on) signal else slate,fontWeight=FontWeight.Bold,
                                    fontSize=13.sp,textAlign=TextAlign.Center,lineHeight=15.sp)
                            }
                        }
                    }
                    Column(Modifier.verticalScroll(rememberScrollState())) {
                        Actions(a)
                        Desk(a)
                        Column(Modifier.padding(16.dp,12.dp),verticalArrangement=Arrangement.spacedBy(11.dp)) {
                            if(a.mode==2) Inspector(a) else Controls(a)
                            Row(Modifier.fillMaxWidth().card(Color(0xffe4f7f3),Color(0xff99dcd2)).padding(8.dp),
                                verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.Center) {
                                Icon(if(a.verified) Icons.Outlined.VerifiedUser else Icons.Outlined.Shield,null,Modifier.size(18.dp),tint=teal)
                                Text(" "+t(if(a.verified) "verified" else "target")+" · "+t(if(a.mode==1) "flat" else "clean"),
                                    fontWeight=FontWeight.Bold,fontSize=12.sp,color=Color(0xff086b64))
                            }
                            Button(onClick={ a.requestSave() },shape=rounded,colors=ButtonDefaults.buttonColors(containerColor=slate),
                                modifier=Modifier.fillMaxWidth().heightIn(min=50.dp)) {
                                Icon(Icons.Outlined.IosShare,null)
                                Text("  "+t(if(a.mode==2) "save" else "export"),fontSize=16.sp,fontWeight=FontWeight.Bold)
                            }
                            if(a.mode!=1) Options(listOf("JPEG","PNG"),if(a.png) 1 else 0) { a.png=it==1; a.verified=false }
                            if(a.mode!=2) Text(t("hint"),fontSize=12.sp,color=slate)
                        }
                    }
                }
                if(a.busy) {
                    Box(Modifier.fillMaxSize().background(paper.copy(alpha=.44f)).pointerInput(Unit) {
                        awaitEachGesture { awaitFirstDown().consume() }
                    },contentAlignment=Alignment.Center) { CircularProgressIndicator() }
                }
            }
            if(a.sheet.isNotEmpty()) Dialogs(a)
        }
    }
}

@Composable private fun Actions(a:MainActivity) {
    val t=a.store::t
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(15.dp,6.dp),verticalAlignment=Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            Row(Modifier.clickable { if(a.mode==1) menu=true else a.pick() }.heightIn(min=38.dp),
                verticalAlignment=Alignment.CenterVertically) {
                Icon(if(a.mode==1) Icons.Outlined.Folder else Icons.Outlined.Photo,null,Modifier.size(21.dp))
                Text(" "+(if(a.mode==1) a.name.ifEmpty { t("importpdf") } else t("pick")),
                    Modifier.weight(1f,fill=false),maxLines=1,overflow=TextOverflow.Ellipsis,fontWeight=FontWeight.Bold)
                if(a.mode==1) Icon(Icons.Outlined.ExpandMore,null,Modifier.size(18.dp))
            }
            DropdownMenu(expanded=menu,onDismissRequest={menu=false}) {
                DropdownMenuItem(text={ Text(t("importpdf")) },onClick={ menu=false; a.pick() })
                DropdownMenuItem(text={ Text(t("sample")) },onClick={ menu=false; a.load(1) })
            }
        }
        if(a.mode!=1) Text(t("sample"),Modifier.clickable { a.load(a.mode) }.padding(5.dp),color=teal)
        if(a.mode!=2) {
            Tool(Icons.AutoMirrored.Outlined.Undo,t("undo"),a.history.isNotEmpty()) { a.undo(false) }
            Tool(Icons.AutoMirrored.Outlined.Redo,t("redo"),a.future.isNotEmpty()) { a.undo(true) }
            Tool(Icons.Outlined.DocumentScanner,t("scan")) { a.scan() }
        }
    }
}

@Composable private fun Desk(a:MainActivity) {
    val image=a.preview
    var draft by remember(image) { mutableStateOf<Area?>(null) }
    Column(Modifier.fillMaxWidth().height(if(a.mode==2) 200.dp else 345.dp).background(Color(0xffe5ebf2))
        .drawBehindDots().padding(12.dp,9.dp),horizontalAlignment=Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().weight(1f),contentAlignment=Alignment.Center) {
            if(image!=null) {
                Box(Modifier.aspectRatio(image.width.toFloat()/image.height).shadow(6.dp)) {
                    Image(image.asImageBitmap(),null,Modifier.fillMaxSize(),contentScale=ContentScale.FillBounds)
                    if(a.mode!=2) Canvas(Modifier.fillMaxSize().pointerInput(image) {
                        awaitEachGesture {
                            val first=awaitFirstDown(requireUnconsumed=false)
                            first.consume()
                            val start=first.position
                            var end=start
                            do {
                                val change=awaitPointerEvent().changes.first()
                                end=change.position
                                change.consume()
                                draft=Area.drag(start.x/size.width,start.y/size.height,end.x/size.width,end.y/size.height)
                            } while(change.pressed)
                            draft?.let(a::draw)
                            draft=null
                        }
                    }) {
                        val all=a.areas+listOfNotNull(draft)
                        all.forEachIndexed { i,area ->
                            val left=area.x*size.width
                            val top=area.y*size.height
                            val right=area.r*size.width
                            val bottom=area.b*size.height
                            drawRect(if(area.active) signal else teal,Offset(left,top),Size(right-left,bottom-top),style=Stroke(1.5.dp.toPx()))
                            if(i==all.lastIndex) for(x in listOf(left,right)) for(y in listOf(top,bottom)) {
                                drawCircle(signal,4.dp.toPx(),Offset(x,y))
                                drawCircle(Color.White,2.4.dp.toPx(),Offset(x,y))
                            }
                        }
                    }
                }
            }
        }
        val count=a.source?.count ?: 0
        if(count>1) Row(Modifier.padding(top=7.dp).background(Color.White,RoundedCornerShape(25.dp)),
            verticalAlignment=Alignment.CenterVertically) {
            Tool(Icons.Outlined.ChevronLeft,"−",a.index>0) { a.page(a.index-1) }
            Text("  "+(a.index+1)+"  /  "+count+"  ",fontWeight=FontWeight.Bold)
            Tool(Icons.Outlined.ChevronRight,"+",a.index+1<count) { a.page(a.index+1) }
        }
    }
}

private fun Modifier.drawBehindDots()=this.then(Modifier.drawBehind {
    val step=11.dp.toPx()
    for(x in 0..(size.width/step).toInt()) for(y in 0..(size.height/step).toInt())
        drawCircle(border,.8.dp.toPx(),Offset(x*step,y*step))
})

@Composable private fun Inspector(a:MainActivity) {
    val t=a.store::t
    val tags=a.frame?.tags.orEmpty()
    Column(Modifier.fillMaxWidth().card().padding(14.dp),verticalArrangement=Arrangement.spacedBy(5.dp)) {
        val groups=listOf("GPS","Model","DateTime").count { group -> tags.keys.any { it.startsWith(group) } }
        Text(t("before")+" · "+if(tags.isEmpty()) t("none") else t("risk")+" ("+tags.size+") · "+groups+"/3",
            color=if(tags.isEmpty()) teal else signal,fontWeight=FontWeight.Bold)
        tags.forEach { (key,value) ->
            Row { Text(key,Modifier.weight(1f),fontSize=12.sp); Text(value,Modifier.weight(1f),fontSize=12.sp,textAlign=TextAlign.End) }
        }
    }
}

@Composable private fun Controls(a:MainActivity) {
    val t=a.store::t
    Row(verticalAlignment=Alignment.CenterVertically) {
        Text(t("style"),Modifier.weight(1f),fontWeight=FontWeight.Bold)
        Text(a.areas.count { it.active }.toString()+" "+t("areas"),fontSize=12.sp)
        Text("  "+t("clear"),Modifier.clickable { a.edit(emptyList()) },color=signal,fontSize=13.sp)
    }
    val choices=styles.take(if(a.mode==1) 2 else 4)+"add"
    val icons=listOf(Icons.Outlined.Rectangle,Icons.Outlined.GridOn,Icons.Outlined.BlurOn,Icons.Outlined.AcUnit)
    Row(horizontalArrangement=Arrangement.spacedBy(7.dp)) {
        choices.forEachIndexed { i,key ->
            val on=i==a.style
            Column(Modifier.weight(1f).card(if(on) Color(0xfffff1f3) else Color.White,if(on) signal else border)
                .clickable { if(key=="add") a.draw(Area(.26f,.46f,.74f,.54f)) else { a.style=i; a.redraw() } }
                .heightIn(min=50.dp).padding(3.dp),horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.Center) {
                Icon(if(key=="add") Icons.Outlined.Add else icons[i],null,Modifier.size(18.dp))
                Text(t(key),fontSize=12.sp,fontWeight=FontWeight.Bold,color=if(on) signal else ink,textAlign=TextAlign.Center,lineHeight=14.sp)
            }
        }
    }
    if(a.style!=0) Slider(a.power,{ a.power=it; a.redraw() })
}

@Composable private fun Options(items:List<String>,selected:Int,change:(Int)->Unit) {
    Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.spacedBy(6.dp)) {
        items.forEachIndexed { i,label ->
            Text(label,Modifier.weight(1f).card(line=if(i==selected) signal else border).clickable { change(i) }
                .padding(6.dp),textAlign=TextAlign.Center,color=if(i==selected) signal else ink)
        }
    }
}
@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun Dialogs(a:MainActivity) {
    val s=a.store
    val t=s::t
    val close={ a.sheet="" }
    if(a.sheet=="confirm") {
        AlertDialog(onDismissRequest=close,title={Text(t("strip"))},confirmButton={
            TextButton(onClick={close();a.requestSave(true)}) {Text(t("save"))}
        },dismissButton={TextButton(onClick=close){Text(t("cancel"))}})
        return
    }
    ModalBottomSheet(onDismissRequest=close,sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true),containerColor=Color.White) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp),
            verticalArrangement=Arrangement.spacedBy(14.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            if(a.sheet=="settings") {
                Text(t("settings"),fontSize=22.sp,fontWeight=FontWeight.Bold)
                Choice(t("language"),languageNames,languages.indexOf(s.lang)) { s.setting("lang",languages[it]) }
                TextButton(onClick={s.privacy()}) { Text(t("privacy")) }
                Choice(t("defaultstyle"),styles.map(t),a.preferred) { a.preferred=it; s.setting("style",it.toString()) }
                Row(verticalAlignment=Alignment.CenterVertically) {
                    Text(t("strip"),Modifier.weight(1f))
                    Switch(a.strip,{a.strip=it;s.setting("strip",it.toString())})
                }
                Choice("PDF · DPI",listOf("150","200"),if(a.dpi==150) 0 else 1) {
                    a.dpi=if(it==0) 150 else 200
                    s.setting("dpi",a.dpi.toString())
                }
                TextButton(onClick={s.connect(true)}) { Text(t("restore")) }
                TextButton(onClick={s.openLink("https://play.google.com/store/apps/details?id=com.lauraco.blurvault")}) { Text(t("rate")) }
            } else {
                Image(painterResource(R.mipmap.ic_launcher),null,Modifier.size(82.dp).clip(rounded))
                Text("BlurVault Pro",fontSize=24.sp,fontWeight=FontWeight.Bold)
                Text(t("benefits"),textAlign=TextAlign.Center)
                Button(onClick={s.buy()},enabled=!s.busy && !s.pro) {
                    Text(if(s.pro) t("forever") else t("unlock") + (s.product?.oneTimePurchaseOfferDetails?.formattedPrice?.let { " · " + it } ?: ""))
                }
                TextButton(onClick={s.connect(true)}) { Text(t("restore")) }
            }
            TextButton(onClick=close) { Text(t("done")) }
        }
    }
}
@Composable private fun Choice(label:String,items:List<String>,index:Int,onSelect:(Int)->Unit) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().card().clickable {open=true}.padding(14.dp)) {
        Text(label,Modifier.weight(1f))
        Text(items.getOrElse(index){items.first()},color=teal)
        Icon(Icons.Outlined.ExpandMore,null)
        DropdownMenu(expanded=open,onDismissRequest={open=false}) {
            items.forEachIndexed { i,text ->
                DropdownMenuItem(text={Text(text)},onClick={open=false;onSelect(i)})
            }
        }
    }
}
