package com.lauraco.leafvox

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource as tr
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin
import java.util.Locale

fun time(s: Float) = String.format(Locale.ROOT,"%d:%02d",s.toInt()/60,s.toInt()%60)
@Composable fun Wave(progress: Float,mod: Modifier,mini: Boolean = false) {
    val color = pine
    Canvas(mod) {
        val count = if (mini) 10 else 76
        val dx = size.width/count
        for (i in 0 until count) {
            val h = size.height*(.17f+.8f*abs(sin(i*1.73f)*cos(i*.21f)))
            val x = dx*(i+.5f)
            drawLine(if (mini) Color(0xFFFFBE61) else if (x <= size.width*progress) color else Color.LightGray,
                Offset(x,(size.height-h)/2),Offset(x,(size.height+h)/2),dx*.61f,StrokeCap.Round)
        }
        if (!mini) drawLine(Amber,Offset(size.width*progress,0f),Offset(size.width*progress,size.height),2.dp.toPx())
    }
}
@Composable fun PageRow(title: String,page: Int,pages: Int,set: (Int)->Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(title,Modifier.weight(1f),fontSize = 12.sp,fontWeight = FontWeight.Bold)
        Glyph(Icons.Default.ChevronLeft,"−") { if (page > 1) set(page-1) }
        Text(tr(R.string.page)+" "+page+" / "+pages,color = pine,fontSize = 13.sp)
        Glyph(Icons.Default.ChevronRight,"+") { if (page < pages) set(page+1) }
    }
}
@Composable fun ReaderPlayerView(p: SpeechController,go: (Screen)->Unit,back: ()->Unit,share: ()->Unit) {
    val d = p.doc
    var page by remember(d.position.blockIndex) { mutableIntStateOf(d.current.page) }
    val paper = d.sample && d.format == "PDF"
    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Glyph(Icons.Default.ChevronLeft,tr(R.string.back),back)
            Text(bookTitle(d),Modifier.weight(1f),fontFamily = Serif,fontWeight = FontWeight.Bold,maxLines = 1,overflow = TextOverflow.Ellipsis)
            Glyph(Icons.Default.Share,tr(R.string.share),share)
        }
        Column(Modifier.weight(1f).padding(horizontal = 18.dp)) {
            val h = d.blocks.count { it.skipReason == SkipReason.header || it.skipReason == SkipReason.footer }
            val c = d.blocks.count { it.skipReason == SkipReason.citation }
            FilledTonalButton(onClick = { go(if (d.canPreview || p.store.pro) Screen.Layout else Screen.Voices) },
                colors = ButtonDefaults.filledTonalButtonColors(containerColor = pine.copy(alpha = .09f),contentColor = pine),
                modifier = Modifier.fillMaxWidth(),contentPadding = PaddingValues(6.dp)) {
                Icon(Icons.Default.Tune,null,Modifier.size(17.dp))
                Text(" "+tr(R.string.clean)+" · "+h+" "+tr(R.string.headers)+" · "+c+" "+tr(R.string.citations),fontSize = 11.sp)
                Icon(Icons.Default.ChevronRight,null,Modifier.size(16.dp))
            }
            PageRow(if (paper) tr(R.string.model).uppercase() else d.format,page,d.pages) { target ->
                page = target
                val first = d.blocks.indexOfFirst { it.page == target && !it.isSkipped }
                if (first >= 0) p.edit(d.copy(position = Position(first)))
            }
            key(page) {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    if (paper) Heading(tr(R.string.attention),26)
                    Blocks(p,page,false)
                }
            }
        }
        Console(p) { go(Screen.Voices) }
    }
}

@Composable fun Blocks(p: SpeechController,page: Int,inspect: Boolean) {
    val blocks = p.doc.blocks
    val ids = blocks.indices.filter { blocks[it].page == page && (inspect || !blocks[it].isSkipped) }
    val split = ids.indexOfFirst { blocks[it].column > 0 }
    val top = if (split < 0) ids else ids.take(split)
    top.forEach { Passage(p,it,inspect) }
    if (split >= 0) {
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min),horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            for (col in 1..2) {
                if (col == 2 && !inspect) VerticalDivider()
                val box = RoundedCornerShape(10.dp)
                val style = if (inspect) Modifier.background(pine.copy(alpha = .04f),box)
                    .border(1.dp,pine.copy(alpha = .38f),box).padding(8.dp) else Modifier
                Column(Modifier.weight(1f).then(style),verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (inspect) Text(tr(R.string.col).uppercase()+" "+col,Modifier.background(Emerald, RoundedCornerShape(4.dp)).padding(5.dp),
                        color = Color.White,fontSize = 11.sp,fontWeight = FontWeight.Bold)
                    ids.filter { blocks[it].column == col }.forEach { Passage(p,it,inspect) }
                }
            }
        }
        ids.drop(split).filter { blocks[it].column == 0 }.forEach { Passage(p,it,inspect) }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable fun Passage(p: SpeechController,i: Int,inspect: Boolean) {
    val d = p.doc
    val b = d.blocks[i]
    val active = !inspect && i == d.position.blockIndex
    val request = remember { BringIntoViewRequester() }
    LaunchedEffect(active,i) { if (active) request.bringIntoView() }
    val value = buildAnnotatedString {
        append(b.text)
        if (active) {
            b.sentences.getOrNull(d.position.sentenceIndex)?.let { addStyle(SpanStyle(background = Amber.copy(alpha = .22f)),it.first,it.last+1) }
            if (!p.word.isEmpty() && p.word.first >= 0 && p.word.last < length)
                addStyle(SpanStyle(background = Amber,color = Color.Black),p.word.first,p.word.last+1)
        }
    }
    Column(Modifier.bringIntoViewRequester(request).clickable {
        if (inspect) {
            val updated = d.blocks.toMutableList()
            updated[i] = b.filtered(d.filterSettings,!b.isSkipped)
            p.edit(d.copy(blocks = updated))
        } else {
            p.edit(d.copy(position = Position(i)))
            if (!p.playing) p.play()
        }
    }) {
        Text(value,fontFamily = Serif,fontSize = if (inspect) 15.sp else 18.sp,lineHeight = if (inspect) 21.sp else 24.sp,
            textDecoration = if (b.isSkipped) TextDecoration.LineThrough else null,color = ink.copy(alpha = if (b.isSkipped) .48f else 1f))
        if (inspect && b.isSkipped) {
            val key = when (b.skipReason) {
                SkipReason.header -> R.string.header
                SkipReason.footer -> R.string.footer
                SkipReason.pageNumber -> R.string.numbers
                SkipReason.citation -> R.string.citation
                else -> R.string.manual
            }
            Text(tr(key)+" · "+tr(R.string.skipped),color = pine,fontSize = 11.sp)
        }
    }
}
@OptIn(ExperimentalFoundationApi::class)
@Composable fun Console(p: SpeechController,voices: ()->Unit) {
    var speed by remember { mutableStateOf(false) }
    var sleep by remember { mutableStateOf(false) }
    var marks by remember { mutableStateOf(false) }
    val d = p.doc
    Surface(color = card,shape = RoundedCornerShape(topStart = 30.dp,topEnd = 30.dp),shadowElevation = 12.dp) {
        Column(Modifier.padding(horizontal = 19.dp,vertical = 12.dp),verticalArrangement = Arrangement.spacedBy(7.dp)) {
            Box(Modifier.align(Alignment.CenterHorizontally).size(38.dp,4.dp).background(Color.LightGray,CircleShape))
            Wave(d.progress,Modifier.fillMaxWidth().height(44.dp).pointerInput(p) {
                detectTapGestures { p.seek(it.x/size.width) }
            })
            Row {
                Text(time(p.duration*d.progress),fontSize = 12.sp)
                Spacer(Modifier.weight(1f)); Text("−"+time(p.duration*(1f-d.progress)),fontSize = 12.sp)
            }
            Row(Modifier.fillMaxWidth(),verticalAlignment = Alignment.CenterVertically,horizontalArrangement = Arrangement.SpaceBetween) {
                Box {
                    TextButton(onClick = { speed = true },contentPadding = PaddingValues(3.dp)) { Text(p.shelf.rate.toString()+"×") }
                    DropdownMenu(expanded = speed,onDismissRequest = { speed = false }) {
                        (2..12).forEach { n ->
                            DropdownMenuItem(text = { Text((n/4f).toString()+"×") },onClick = {
                                speed = false; p.update(p.shelf.copy(rate = n/4f)); p.edit(p.doc)
                            })
                        }
                    }
                }
                TextButton(onClick = { p.skip(-15) },contentPadding = PaddingValues(0.dp)) { Text("↺ 15") }
                Box(Modifier.size(70.dp).clip(CircleShape).background(Forest).clickable(onClick = p::toggle),contentAlignment = Alignment.Center) {
                    Icon(if (p.playing) Icons.Default.Pause else Icons.Default.PlayArrow,tr(R.string.play_pause),Modifier.size(40.dp),tint = Color.White)
                }
                TextButton(onClick = { p.skip(15) },contentPadding = PaddingValues(0.dp)) { Text("+15 ↻") }
                Box {
                    Icon(if (d.position in d.bookmarks) Icons.Default.Bookmark else Icons.Default.BookmarkBorder,tr(R.string.bookmark),
                        Modifier.combinedClickable(onLongClick = { marks = true },onClick = {
                            val list = if (d.position in d.bookmarks) d.bookmarks-d.position else d.bookmarks+d.position
                            p.update(p.shelf.replacing(d.copy(bookmarks = list)))
                        }).padding(12.dp),tint = pine)
                    DropdownMenu(expanded = marks,onDismissRequest = { marks = false }) {
                        d.bookmarks.forEachIndexed { i,pos ->
                            DropdownMenuItem(text = { Text((i+1).toString()+" · "+tr(R.string.page)+" "+d.blocks[pos.blockIndex].page) },
                                onClick = { marks = false; p.edit(d.copy(position = pos)) })
                        }
                    }
                }
            }
            Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.SpaceBetween) {
                TextButton(onClick = voices) { Icon(Icons.Default.GraphicEq,null); Text(tr(R.string.local_voice),fontSize = 13.sp) }
                Box {
                    TextButton(onClick = { sleep = true }) {
                        Icon(Icons.Default.Bedtime,null)
                        Text(when {
                            p.sleep > 0 -> p.sleep.toString()+" "+tr(R.string.minute)
                            p.sleep < 0 -> tr(R.string.chapter)
                            else -> tr(R.string.sleep_timer)
                        },fontSize = 13.sp)
                    }
                    DropdownMenu(expanded = sleep,onDismissRequest = { sleep = false }) {
                        listOf(5,15,30,60,-1,0).forEach { n ->
                            DropdownMenuItem(text = { Text(when(n) {
                                -1 -> tr(R.string.chapter)
                                0 -> tr(R.string.off)
                                else -> n.toString()+" "+tr(R.string.minute)
                            }) },onClick = { sleep = false; p.timer(n) })
                        }
                    }
                }
            }
        }
    }
}
@Composable fun SmartLayoutInspectorSheet(p: SpeechController,back: ()->Unit) {
    val d = p.doc
    var page by remember { mutableIntStateOf(d.current.page) }
    LaunchedEffect(d.canPreview) { if (!d.canPreview && !p.store.pro) back() }
    Column(Modifier.verticalScroll(rememberScrollState()).padding(18.dp),verticalArrangement = Arrangement.spacedBy(15.dp)) {
        Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.SpaceBetween) {
            TextButton(onClick = back) { Text("‹ "+tr(R.string.reader)) }
            TextButton(onClick = back) { Text(tr(R.string.done)) }
        }
        Heading(tr(R.string.layout))
        PageRow(tr(R.string.order),page,d.pages) { page = it }
        Panel { Blocks(p,page,true) }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Heading(tr(R.string.clean),23)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = { p.edit(d.applyFilters(Filters(),true)) }) { Text(tr(R.string.reset)) }
        }
        Panel { FilterRows(d.filterSettings,d.blocks) { p.edit(d.applyFilters(it)) } }
        Text(tr(R.string.filter_hint),fontSize = 13.sp)
    }
}
@Composable fun FilterRows(f: Filters,blocks: List<Block>,change: (Filters)->Unit) {
    val groups = listOf(listOf(SkipReason.header,SkipReason.footer),listOf(SkipReason.citation),listOf(SkipReason.pageNumber))
    listOf(R.string.headers,R.string.citations,R.string.numbers).forEachIndexed { i,key ->
        if (i > 0) HorizontalDivider()
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(tr(key),Modifier.weight(1f),fontSize = 14.sp)
            val count = blocks.count { it.isSkipped && it.detected in groups[i] }
            if (blocks.isNotEmpty()) Text(count.toString()+" "+tr(R.string.skipped)+"  ",fontSize = 11.sp)
            Switch(checked = f.skips(groups[i].first()),onCheckedChange = { on ->
                change(when(i) {
                    0 -> f.copy(margins = on)
                    1 -> f.copy(citations = on)
                    else -> f.copy(numbers = on)
                })
            })
        }
    }
}
