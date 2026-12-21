package com.lauraco.shiftstub

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.*

private fun DrawScope.hatch(left:Float,top:Float,w:Float,h:Float) {
    clipRect(left,top,left+w,top+h) {
        drawRect(Color.White,Offset(left,top),Size(w,h))
        var x=left-h
        while(x<left+w) {
            drawLine(Color(0xFF91A1BB),Offset(x,top+h),Offset(x+h,top),1.5.dp.toPx())
            x+=5.dp.toPx()
        }
    }
}
@Composable fun Feature(d:Display,e:Entry,edit:()->Unit) {
    val s=e.shift
    val z=d.book.zone
    val a=s.start.local(z)
    val b=s.end.local(z)
    val overnight=a.toLocalDate()!=b.toLocalDate()
    val p=e.pay
    val startHour=if(overnight) minOf(a.hour,maxOf(12,(b.minuteOfDay()+59)/60)) else 0
    val origin=a.toLocalDate().at(startHour*60,z)
    val seam=a.toLocalDate().plusDays(1).atStartOfDay(z).toEpochSecond()
    val finish=a.toLocalDate().plusDays(1).at(startHour*60,z)
    Column(Modifier.panel().clickable(onClick=edit).padding(15.dp),verticalArrangement=Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Box(Modifier.size(36.dp).background(Color(0xFFFFEFE5),RoundedCornerShape(11.dp)),contentAlignment=Alignment.Center) {
                Icon(if(overnight) Icons.Outlined.DarkMode else Icons.Outlined.LightMode,null,tint=orange)
            }
            Column(Modifier.weight(1f).padding(horizontal=9.dp)) {
                Txt(e.job.name,16,bold=true)
                Txt(d.date(a.toLocalDate())+if(s.planned) " · "+d.t("planned") else "",12,muted)
            }
            Txt(d.duration(p.hours),14,blue,true,Modifier.background(pale,RoundedCornerShape(10.dp)).padding(9.dp,6.dp))
        }
        Row(verticalAlignment=Alignment.CenterVertically) {
            Txt(clock(a.minuteOfDay()),24,bold=true)
            Txt("  →  ",20,muted)
            Txt(clock(b.minuteOfDay()),24,bold=true)
            if(overnight) Txt(d.t("nextday"),12,orange,true,Modifier.padding(start=6.dp)
                .background(Color(0xFFFFEEE3),RoundedCornerShape(6.dp)).padding(5.dp,3.dp))
            Spacer(Modifier.weight(1f))
            Txt(d.cash(p.gross),if(d.cash(p.gross).length>8) 12 else 16,green,true)
        }
        Canvas(Modifier.fillMaxWidth().height(50.dp)) {
            val w=size.width
            fun x(t:Long)=w*(t-origin).toFloat()/(finish-origin)
            val top=14.dp.toPx()
            val h=24.dp.toPx()
            drawRoundRect(Color(0xFFEAEFF6),Offset(0f,top),Size(w,h),CornerRadius(5.dp.toPx()))
            for(i in 0..24) {
                val pos=w*i/24
                drawLine(muted.copy(alpha=.6f),Offset(pos,if(i%3==0) 6.dp.toPx() else 9.dp.toPx()),Offset(pos,top-2.dp.toPx()),.8.dp.toPx())
            }
            clipRect {
                e.blocks.forEach {
                    val left=x(it.start)
                    val width=x(it.end)-left
                    if(it.kind==2) hatch(left,top,width,h)
                    else drawRect(if(it.kind==0) blue else orange,Offset(left,top),Size(width,h))
                    if(it.night) drawRect(teal,Offset(left,top+h+3.dp.toPx()),Size(width,5.dp.toPx()))
                }
            }
            if(overnight) {
                val m=x(seam)
                drawLine(Color.White,Offset(m,0f),Offset(m,size.height),3.dp.toPx())
                drawLine(orange,Offset(m,0f),Offset(m,size.height),1.5.dp.toPx())
                val r=4.dp.toPx()
                drawPath(androidx.compose.ui.graphics.Path().apply { moveTo(m-r,0f);lineTo(m+r,0f);lineTo(m,1.6f*r);close() },orange)
            }
        }
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
            (0..4).forEach { i->
                val h=(startHour+6*i)%24
                Txt(clock(h*60),11,if(h==0 && overnight) orange else muted,h==0)
            }
        }
        HorizontalDivider(color=rule)
        Row {
            val values=listOf(p.regular,p.overtime,p.night,s.pause/60.0)
            listOf("regular","ot","night","breaktime").forEachIndexed { i,k->
                Row(Modifier.weight(if(i==3) .84f else 1.1f)) {
                    Canvas(Modifier.padding(top=4.dp,end=5.dp).size(8.dp)) {
                        if(i==3) hatch(0f,0f,size.width,size.height)
                        else drawRoundRect(listOf(blue,orange,teal)[i],cornerRadius=CornerRadius(2.dp.toPx()))
                    }
                    Column {
                        Txt(d.t(k),11,muted)
                        Txt(d.duration(values[i],true),13,bold=true)
                    }
                }
            }
        }
    }
}
@Composable fun Recent(d:Display,e:Entry,edit:()->Unit) {
    val s=e.shift
    val a=s.start.local(d.book.zone)
    val b=s.end.local(d.book.zone)
    Row(Modifier.fillMaxWidth().clickable(onClick=edit).padding(13.dp,11.dp),verticalAlignment=Alignment.CenterVertically) {
        Column(Modifier.background(pale,RoundedCornerShape(10.dp)).padding(9.dp,5.dp),horizontalAlignment=Alignment.CenterHorizontally) {
            Txt(d.date(a.toLocalDate(),"EEE").uppercase(d.locale),10,muted,true)
            Txt(a.dayOfMonth.toString(),17,bold=true)
        }
        Column(Modifier.weight(1f).padding(horizontal=10.dp)) {
            Txt(e.job.name,15,bold=true)
            val next=a.toLocalDate()!=b.toLocalDate()
            Txt(clock(a.minuteOfDay())+" – "+clock(b.minuteOfDay())+(if(next) " "+d.t("nextday") else "")+
                (if(s.planned) " · "+d.t("planned") else ""),12,muted)
        }
        Column(horizontalAlignment=Alignment.End) {
            Txt(d.cash(e.pay.gross),15,bold=true)
            Txt(d.duration(e.pay.hours),12,muted)
        }
        Icon(Icons.Outlined.ChevronRight,null,Modifier.size(18.dp),tint=muted)
    }
}
