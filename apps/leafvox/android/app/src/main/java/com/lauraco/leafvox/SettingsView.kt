package com.lauraco.leafvox

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource as tr
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

import android.content.Intent
import android.net.Uri
import java.util.Locale

@Composable fun LanguagePicker(label: String,tag: String,items: List<String>,select: (String)->Unit) {
    var expanded by remember { mutableStateOf(false) }
    fun name(id: String): String = Locale.forLanguageTag(id).let { it.getDisplayName(it) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label,Modifier.weight(1f))
        Box {
            TextButton(onClick = { expanded = true }) { Text(name(tag)+" ▾") }
            DropdownMenu(expanded = expanded,onDismissRequest = { expanded = false }) {
                items.forEach { id ->
                    DropdownMenuItem(text = { Text(name(id)) },onClick = { expanded = false; select(id) })
                }
            }
        }
    }
}
@Composable fun Privacy(activity: MainActivity) {
    TextButton(onClick = {
        runCatching { activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://256btc.com/privacy/"))) }
    }) { Text(tr(R.string.privacy)) }
}
@Composable fun SettingsView(p: SpeechController,activity: MainActivity,dark: Boolean,toggleDark: (Boolean)->Unit,
                            go: (Screen)->Unit,back: ()->Unit) {
    Column(Modifier.verticalScroll(rememberScrollState()).padding(18.dp),verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Glyph(Icons.Default.ChevronLeft,tr(R.string.back),back)
        Heading(tr(R.string.settings))
        Column(Modifier.fillMaxWidth().background(Forest,Round).clickable { go(Screen.Voices) }.padding(20.dp)) {
            CompositionLocalProvider(LocalContentColor provides Color.White) {
                Heading(tr(if (p.store.pro) R.string.active_pro else R.string.pro),25)
                Text(tr(R.string.voices)+"  ›")
            }
        }
        Panel {
            LanguagePicker(tr(R.string.language),p.shelf.language,languages) { p.update(p.shelf.copy(language = it)) }
            HorizontalDivider()
            Privacy(activity)
        }
        Heading(tr(R.string.defaults),19)
        Panel {
            FilterRows(p.shelf.defaults,emptyList()) { p.update(p.shelf.copy(defaults = it)) }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(tr(R.string.dark_mode),Modifier.weight(1f))
                Switch(checked = dark,onCheckedChange = toggleDark)
            }
        }
        Panel {
            TextButton(onClick = activity::review) { Text(tr(R.string.rate)) }
            TextButton(onClick = p.store::restore) { Text(tr(R.string.restore)) }
            Text(tr(R.string.about)+" · LeafVox 1.0")
        }
    }
}
@Composable fun VoicesAndPaywallView(p: SpeechController,activity: MainActivity,back: ()->Unit) {
    val store = p.store
    Column(Modifier.verticalScroll(rememberScrollState()).padding(18.dp),verticalArrangement = Arrangement.spacedBy(14.dp)) {
        TextButton(onClick = back) { Text("‹ "+tr(R.string.back)) }
        Heading(tr(R.string.voices))
        Text(tr(R.string.airplane),fontSize = 14.sp)
        Panel {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.VolumeUp,null,Modifier.padding(10.dp),tint = pine)
                Column(Modifier.weight(1f)) {
                    Text(tr(R.string.local_voice),fontWeight = FontWeight.Bold)
                    Text(tr(R.string.included),fontSize = 13.sp)
                }
                Icon(Icons.Default.CheckCircle,null,tint = pine)
            }
            HorizontalDivider()
            LanguagePicker(tr(R.string.speech),p.doc.lockedLanguage,speechTags) {
                p.edit(p.doc.copy(lockedLanguage = it,voiceName = null))
            }
            var expanded by remember { mutableStateOf(false) }
            val voices = remember(p.ready,p.doc.lockedLanguage) { p.availableVoices() }
            if (p.ready && voices.isEmpty()) Text(tr(R.string.voice_error))
            else if (voices.isNotEmpty()) {
                Box {
                    TextButton(onClick = { expanded = true }) { Text((p.doc.voiceName ?: voices.first().name)+" ▾") }
                    DropdownMenu(expanded = expanded,onDismissRequest = { expanded = false }) {
                        voices.forEach { voice ->
                            DropdownMenuItem(text = { Text(voice.name) },onClick = {
                                expanded = false
                                p.edit(p.doc.copy(voiceName = voice.name))
                            })
                        }
                    }
                }
            }
        }
        Box(Modifier.fillMaxWidth().background(Forest,Round)) {
            Etching(Modifier.align(Alignment.TopEnd).size(120.dp,186.dp))
            CompositionLocalProvider(LocalContentColor provides Color.White) {
                Column(Modifier.fillMaxWidth().padding(22.dp),verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Text("LeafVox",fontFamily = Serif,fontWeight = FontWeight.Bold,color = Color(0xFFFFCD83))
                    Heading(tr(if (store.pro) R.string.active_pro else R.string.pro),29)
                    if (!store.pro) {
                        Text(store.price ?: tr(R.string.not_available),fontSize = if (store.price == null) 17.sp else 34.sp,
                            fontWeight = FontWeight.Bold,lineHeight = 40.sp)
                        Text(tr(R.string.once),color = Color(0xFFFFCD83))
                        Text(tr(R.string.compare),fontSize = 13.sp)
                    }
                    HorizontalDivider(color = Color.White.copy(alpha = .24f))
                    listOf(R.string.unlimited,R.string.layout,R.string.clean).forEach { Text("✓   "+tr(it)) }
                    if (!store.pro) {
                        Button(onClick = { store.buy(activity) },enabled = store.price != null,modifier = Modifier.fillMaxWidth(),
                            colors = ButtonDefaults.buttonColors(containerColor = Paper,contentColor = Emerald)) { Text(tr(R.string.unlock)) }
                        Text(tr(R.string.preview),fontSize = 12.sp)
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth(),horizontalArrangement = Arrangement.SpaceEvenly) {
            TextButton(onClick = store::restore) { Text(tr(R.string.restore)) }
            Privacy(activity)
        }
    }
}
