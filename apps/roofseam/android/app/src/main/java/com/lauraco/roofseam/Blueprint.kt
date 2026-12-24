package com.lauraco.roofseam

import android.graphics.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.dp
import kotlin.math.*

@Composable fun Blueprint(p:Plane,metric:Boolean,pitch:Pitch?=null) {
    BoxWithConstraints(Modifier.fillMaxWidth().height(228.dp)) {
        val width=if(pitch==null) maxOf(maxWidth,(p.count*20+34).dp) else maxWidth
        Box(Modifier.horizontalScroll(rememberScrollState())) {
            Canvas(Modifier.width(width).height(228.dp)) {
                val canvas=drawContext.canvas.nativeCanvas
                val w=size.width/density
                val h=size.height/density
                val base=h-48
                val blue=steel.toArgb()
                val red=oxide.toArgb()
                val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    typeface=Typeface.create(Typeface.MONOSPACE,Typeface.BOLD)
                    textAlign=Paint.Align.CENTER
                }
                fun line(x:Float,y:Float,u:Float,v:Float,color:Int=blue,weight:Float=1f) {
                    paint.color=color
                    paint.strokeWidth=weight
                    canvas.drawLine(x,y,u,v,paint)
                }
                fun note(text:String,x:Float,y:Float,small:Boolean=false) {
                    paint.textSize=if(small) 10f else 12f
                    paint.color=blue
                    canvas.drawText(text,x,y+4,paint)
                }
                canvas.save()
                canvas.scale(density,density)
                canvas.drawColor(0xfffbfcff.toInt())
                for(x in 0..w.toInt() step 16) line(x.toFloat(),0f,x.toFloat(),h,0x121e40af)
                for(y in 0..h.toInt() step 16) line(0f,y.toFloat(),w,y.toFloat(),0x121e40af)
                if(pitch!=null) {
                    val r=pitch.ratio.toFloat()
                    val run=min(w-108,(base-20)/r)
                    val x=(w-run)/2
                    val end=x+run
                    val top=base-run*r
                    paint.color=0x20c2410c
                    canvas.drawPath(Path().apply {
                        moveTo(x,base); lineTo(end,top); lineTo(end,base); close()
                    },paint)
                    line(x,base,end,base); line(end,base,end,top)
                    line(x-13,base+13*r,end,top,red,4f)
                    line(end,top,end+22,top,red,4f)
                    line(x,base,end,base-run*r/sqrt(2f),blue,1.6f)
                    line(end-10,base,end-10,base-10); line(end-10,base-10,end,base-10)
                    note("12",w/2,base+14)
                    note(num(pitch.rise),end+26,(base+top)/2)
                    note("↗ "+num(pitch.hipAngle)+"°",w/2,base+36)
                    note(num(pitch.angle)+"°",42f,22f)
                } else {
                    val scale=min((w-34)/p.width,(base-38)/p.height)
                    val left=((w-scale*p.width)/2).toFloat()
                    fun x(a:Double)=left+(a*scale).toFloat()
                    fun y(a:Double)=base-(p.profile(a)*scale).toFloat()
                    for(c in p.cuts) {
                        val points=listOf(c.left,p.span,p.width-p.span,c.right).filter { it in c.left..c.right }
                        val path=Path()
                        path.moveTo(x(c.left),base)
                        for(a in points) path.lineTo(x(a),y(a))
                        path.lineTo(x(c.right),base)
                        path.close()
                        paint.shader=LinearGradient(x(c.left),base,x(c.right),base,
                            intArrayOf(0xffad330c.toInt(),0xffe47843.toInt(),red),null,Shader.TileMode.CLAMP)
                        canvas.drawPath(path,paint)
                        paint.shader=null
                        paint.style=Paint.Style.STROKE
                        paint.strokeWidth=1.3f
                        paint.color=0xffffceaa.toInt()
                        canvas.drawPath(path,paint)
                        paint.style=Paint.Style.FILL
                        points.zipWithNext { a,b -> line(x(a),y(a),x(b),y(b),red,2f) }
                        note(c.number.toString(),x((c.left+c.right)/2),base+10,true)
                    }
                    line(left,base,x(p.width),base,red,2f)
                    line(left,base+22,x(p.width),base+22)
                    for(edge in listOf(left,x(p.width))) line(edge-4,base+26,edge+4,base+18)
                    note(dim(p.width,metric),w/2,base+36)
                    note("↕ "+dim(p.height,metric),w-72,18f)
                    val dx=min(28f,18f/p.pitch.ratio.toFloat())
                    val top=26-dx*p.pitch.ratio.toFloat()
                    line(10f,26f,10+dx,26f); line(10+dx,26f,10+dx,top); line(10f,26f,10+dx,top)
                    note(num(p.rise)+":12",72f,19f)
                }
                canvas.restore()
            }
        }
    }
}
