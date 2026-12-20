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
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*

@Composable private fun Store.Entry(key:String,value:String,limit:Int=80,update:(String)->Unit) {
    OutlinedTextField(value,{ update(it.take(limit)) },Modifier.fillMaxWidth(),
        label={ Text(t(key)) },singleLine=key!="notes",maxLines=if(key=="notes") 5 else 1)
}

@Composable fun Store.ReportsScreen() {
    var remove by remember { mutableStateOf<Job?>(null) }
    Line { Text(t("reports"),Modifier.weight(1f),fontSize=21.sp,fontWeight=FontWeight.Bold); Units() }
    Panel {
        Entry("job",name) { name=it }
        Entry("model",model) { model=it }
        Entry("address",address) { address=it }
        Field("staticp")
        Entry("notes",notes,600) { notes=it }
        val j = snapshot()
        if(j!=null) {
            Text(j.fluid+" · SH "+show("sh",j.readings.getValue("sh"))+" · SC "+show("sc",j.readings.getValue("sc")))
            Text("ΔT "+show("air",j.readings.getValue("air"))+" · Ø "+show("diameter",j.readings.getValue("diameter")))
        } else Text(t("invalid"),color=copper)
        Line {
            Chip(t("pass"),verdict=="pass") { verdict="pass" }
            Chip(t("fail"),verdict=="fail") { verdict="fail" }
        }
        Chip(t("save"),true) {
            when {
                !pro && jobs.size>=2 -> modal="pro"
                j==null || name.isBlank() -> notifyUser("invalid")
                else -> write(listOf(j)+jobs)
            }
        }
    }
    Line { Text(t("include"),Modifier.weight(1f)); Switch(include,{ include=it }) }
    Line {
        Text(t("saved"),Modifier.weight(1f),fontWeight=FontWeight.Bold)
        Text(jobs.size.toString()+if(pro) "" else " / 2",color=soft)
    }
    for(j in jobs) key(j.id) {
        var open by remember { mutableStateOf(false) }
        Panel {
            Text(j.name+" · "+j.fluid+" ﹀",Modifier.fillMaxWidth().clickable { open=!open },fontWeight=FontWeight.Bold)
            if(open) Text(j.lines(this@ReportsScreen).joinToString("\n"))
            Row(Modifier.horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
                Chip(t("share"),true) { share(j,"png") }
                Chip("PDF") { share(j,"pdf") }
                Chip("CSV") { share(j,"csv") }
                IconButton({ remove=j }) { Icon(Icons.Outlined.Delete,t("deletejob"),tint=copper) }
            }
        }
    }
    remove?.let { j ->
        AlertDialog(onDismissRequest={ remove=null },title={ Text(t("deletejob")) },text={ Text(j.name) },
            confirmButton={ TextButton({ write(jobs.filterNot { it.id==j.id }); remove=null }) { Text(t("deletejob")) } },
            dismissButton={ TextButton({ remove=null }) { Text(t("cancel")) } })
    }
}
