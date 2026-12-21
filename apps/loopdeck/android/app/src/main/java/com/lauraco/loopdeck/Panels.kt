package com.lauraco.loopdeck

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun Panels(d:Deck) {
    val s=d.s
    val files=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()){ if(it!=null) d.load(null,it) }
    val photos=rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()){ if(it!=null) d.load(null,it) }
    val pack=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()){ if(it!=null) d.merge(it) }
    if(s.modal.isEmpty()) return
    val title=if(s.modal=="pro") "LoopDeck Pro" else s.t(s.modal)
    ModalBottomSheet(onDismissRequest={ d.dismiss() },sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true),
        containerColor=DeckColor) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal=20.dp).imePadding(),
            verticalArrangement=Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Label(title,22,mod=Modifier.weight(1f),lines=2)
                Key(Icons.Rounded.Close,s.t("done")) { d.dismiss() }
            }
            if(d.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
            when(s.modal) {
                "library" -> {
                    Label(s.t("guardrail"),15,Amber,Modifier.panel(true).padding(14.dp),lines=6)
                    Label(s.t("demos"),13,Muted)
                    demos.forEach { song ->
                        Action(song.title+"    ·    "+lengths[demos.indexOf(song)]+" s") {
                            if(!d.busy) { d.dismiss(); d.load(song) }
                        }
                    }
                    Label(s.t("local")+"   "+d.tracks.size+if(s.pro) "" else " / 3",16)
                    if(!s.pro) Label(s.t("slots"),13,Muted,lines=4)
                    d.tracks.forEach { song ->
                        Row(verticalAlignment=Alignment.CenterVertically) {
                            Label(song.title,15,mod=Modifier.weight(1f).clickable { d.load(song) }.padding(10.dp))
                            Key(Icons.Rounded.DeleteOutline,s.t("delete"),Amber){ d.remove(song) }
                        }
                    }
                    Action("＋ "+s.t("files")) {
                        if(allowed(d.tracks.size,s.pro)) files.launch(arrayOf("audio/*","video/*","application/octet-stream"))
                        else s.modal="pro"
                    }
                    Action("＋ "+s.t("photos")) {
                        if(allowed(d.tracks.size,s.pro)) photos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.VideoOnly))
                        else s.modal="pro"
                    }
                }
                "settings" -> {
                    Action(s.t("language")+"   ·   "+languageNames[languages.indexOf(s.lang)]){ s.modal="language" }
                    Action(s.t("privacy")) { s.modal="privacy" }
                    Action(s.t("rate")) { s.modal="review" }
                    Action("LoopDeck Pro") { s.modal="pro" }
                }
                "language" -> languageNames.forEachIndexed { i,name ->
                    Action(name+if(s.lang==languages[i]) "   ✓" else "") { s.settings(languages[i]); s.modal="settings" }
                }
                "privacy" -> {
                    Label(s.t("notice"),15,Muted,lines=8)
                    Action("https://256btc.com/privacy/"){ s.link() }
                }
                "review" -> {
                    Action(s.t("rate")) { d.dismiss(); s.review() }
                    Action(s.t("cancel")) { d.dismiss() }
                }
                "pro" -> {
                    Image(painterResource(R.drawable.ic_brand),null,Modifier.size(74.dp))
                    Label(s.t("forever")+if(s.pro) "  ✓" else "",19,Amber)
                    Label(s.t("benefits"),15,lines=9)
                    if(!s.pro) {
                        val price=s.product?.oneTimePurchaseOfferDetails?.formattedPrice
                        Action(s.t("unlock")+if(price==null) "" else "  ·  $price") { s.buy() }
                        Action(s.t("restore")) { s.connect(true) }
                    }
                    Action(s.t("privacy")) { s.modal="privacy" }
                }
                "share" -> {
                    Action(s.t("card")){ d.share("png") }
                    Action(s.t("packout")+"  ·  .loopdeck"){ d.share("loopdeck") }
                    Action(s.t("packin")+"  ·  .loopdeck"){ d.gate { pack.launch(arrayOf("*/*")) } }
                    if(d.prepared?.pcm!=null) Action(s.t("wav")+"  ·  WAV  "+if(d.loop)"A–B" else stamp(d.length)){ d.share("wav") }
                }
                "save" -> {
                    var name by remember { mutableStateOf(s.t("loop")+" "+(d.marks.size+1)) }
                    OutlinedTextField(name,{ name=it.take(100) },singleLine=true,modifier=Modifier.fillMaxWidth())
                    Action(s.t("save")) {
                        if(!allowed(d.marks.size,s.pro)) s.modal="pro"
                        else if(name.isNotBlank()) { d.write((d.marks+d.snapshot(name.trim())).distinct()); d.dismiss() }
                    }
                }
                "eq" -> listOf("bass","mid","treble").forEachIndexed { i,key ->
                    Stepper("${d.gains[i]} dB",title=s.t(key)) { delta ->
                        d.gate {
                            d.gains=d.gains.mapIndexed { j,v -> if(i==j) (v+delta).coerceIn(-12,12) else v }
                            d.tune()
                        }
                    }
                }
                "trainer" -> {
                    val r=d.ramp
                    if(!d.training) {
                        Stepper("${r.start}%",title=s.t("start")){ d.ramp=r.copy(start=(r.start+it).coerceIn(25,r.target-1)) }
                        Stepper("${r.target}%",title=s.t("target")){ d.ramp=r.copy(target=(r.target+it).coerceIn(r.start+1,200)) }
                        Stepper("+${r.step}%",title=s.t("step")){ d.ramp=r.copy(step=(r.step+it).coerceIn(1,50)) }
                        Stepper(r.every.toString(),title=s.t("loop")){ d.ramp=r.copy(every=(r.every+it).coerceIn(1,32)) }
                    } else Label("${d.tempo}%   ·   ${s.t("loop")} × ${d.wraps}",18,Cyan)
                    Action(s.t(if(d.training)"stop" else "start")) {
                        d.gate {
                            d.training=!d.training
                            if(d.training) {
                                d.wraps=0; d.tempo=r.start; d.loop=true; d.position=d.region.a; d.play()
                            }
                            d.dismiss()
                        }
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}
@Composable fun Action(text:String,action:()->Unit) {
    Label(text,15,Ink,Modifier.fillMaxWidth().panel(color=Well).clickable(onClick=action).padding(14.dp),lines=3)
}
