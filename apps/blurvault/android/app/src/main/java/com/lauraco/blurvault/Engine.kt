package com.lauraco.blurvault

import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.os.Build
import java.io.DataInputStream
import androidx.exifinterface.media.ExifInterface
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.*

data class Source(val files:List<File>, val pdf:Boolean, val demo:Boolean, val count:Int)
data class Frame(val bitmap:Bitmap,val tags:Map<String,String>)
object Engine {
    private val fields=listOf("Make","Model","DateTime","DateTimeOriginal","DateTimeDigitized",
        "GPSLatitudeRef","GPSLatitude","GPSLongitudeRef","GPSLongitude","GPSAltitude","GPSTimeStamp",
        "GPSDateStamp","GPSProcessingMethod","GPSImgDirection","GPSMapDatum","GPSAreaInformation",
        "CameraOwnerName","BodySerialNumber","LensMake","LensModel","LensSerialNumber","Artist",
        "Copyright","ImageDescription","Software","UserComment","ExposureTime","FNumber","FocalLength",
        "PhotographicSensitivity","Flash","WhiteBalance","Xmp","SubSecTimeOriginal","OffsetTimeOriginal")
    fun metadata(exif:ExifInterface)=fields.mapNotNull { key ->
        exif.getAttribute(key)?.let { key to it.take(240) }
    }.toMap()

    // ExifInterface does not expose Photoshop APP13 IPTC datasets.
    private fun inspect(file:File):Map<String,String> {
        val tags=metadata(ExifInterface(file)).toMutableMap()
        DataInputStream(file.inputStream().buffered()).use { input ->
            if(input.readUnsignedShort()!=0xffd8) return tags
            while(input.readUnsignedByte()==255) {
                val marker=input.readUnsignedByte()
                if(marker==0xda || marker==0xd9) break
                val bytes=ByteArray(input.readUnsignedShort()-2)
                input.readFully(bytes)
                if(marker!=0xed) continue
                var offset=0
                while(offset+5<=bytes.size) {
                    if(bytes[offset].toInt()!=28 || bytes[offset+1].toInt()!=2) {
                        offset++
                        continue
                    }
                    val id=bytes[offset+2].toInt() and 255
                    val size=(bytes[offset+3].toInt() and 255)*256+(bytes[offset+4].toInt() and 255)
                    offset+=5
                    if(size>bytes.size-offset) break
                    if(size>0) tags["IPTC 2:$id"]=String(bytes,offset,min(size,240),Charsets.UTF_8)
                    offset+=size
                }
            }
        }
        return tags
    }

    private fun photo(file:File,limit:Int):Bitmap {
        val info=BitmapFactory.Options().apply { inJustDecodeBounds=true }
        BitmapFactory.decodeFile(file.path,info)
        require(info.outWidth>0 && info.outHeight>0)
        val edge=max(info.outWidth,info.outHeight)
        var sample=1
        while(limit>0 && edge/sample>=limit*2) sample*=2
        require(info.outWidth.toLong()*info.outHeight/sample/sample<=32000000)
        val src=requireNotNull(BitmapFactory.decodeFile(file.path,BitmapFactory.Options().apply { inSampleSize=sample }))
        val exif=ExifInterface(file)
        val scale=if(limit==0) 1f else min(1f,limit.toFloat()/max(src.width,src.height))
        val mat=Matrix().apply {
            postScale(if(exif.isFlipped) -scale else scale,scale)
            postRotate(exif.rotationDegrees.toFloat())
        }
        val bounds=RectF(0f,0f,src.width.toFloat(),src.height.toFloat())
        mat.mapRect(bounds)
        mat.postTranslate(-bounds.left,-bounds.top)
        val dst=Bitmap.createBitmap(max(1,bounds.width().roundToInt()),max(1,bounds.height().roundToInt()),Bitmap.Config.ARGB_8888)
        Canvas(dst).apply {
            drawColor(Color.WHITE)
            drawBitmap(src,mat,Paint(Paint.FILTER_BITMAP_FLAG))
        }
        src.recycle()
        return dst
    }

    private fun render(file:File):PdfRenderer {
        val fd=ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY)
        return try { PdfRenderer(fd) } catch(e:Exception){ fd.close(); throw e }
    }
    fun count(file:File)=render(file).use { it.pageCount.also { n-> require(n>0) } }
    private fun raster(page:PdfRenderer.Page,scale:Float,print:Boolean):Bitmap {
        val w=ceil(page.width*scale).toInt()
        val h=ceil(page.height*scale).toInt()
        require(w>0 && h>0 && w.toLong()*h<=25000000)
        val bmp=Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888)
        bmp.eraseColor(Color.WHITE)
        page.render(bmp,null,null,if(print) PdfRenderer.Page.RENDER_MODE_FOR_PRINT else PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        return bmp
    }
    fun preview(src:Source,index:Int):Frame {
        if(!src.pdf) return Frame(photo(src.files[index],1400),inspect(src.files[index]))
        return render(src.files.first()).use { renderer ->
            renderer.openPage(index).use { page ->
                Frame(raster(page,1400f/max(page.width,page.height),false),emptyMap())
            }
        }
    }
    fun suggest(bitmap:Bitmap):List<Area> {
        val ratio=min(1f,720f/max(bitmap.width,bitmap.height))
        val w=max(1,(bitmap.width*ratio).toInt())
        val h=max(1,(bitmap.height*ratio).toInt())
        val small=Bitmap.createScaledBitmap(bitmap,w,h,true)
        val pixels=IntArray(w*h)
        small.getPixels(pixels,0,w,0,0,w,h)
        for(i in pixels.indices) pixels[i]=Color.green(pixels[i])
        return textBands(pixels,w,h)
    }
    fun burn(bmp:Bitmap,boxes:List<Area>,style:Int,power:Float):Bitmap {
        val canvas=Canvas(bmp)
        val unit=max(2,(max(bmp.width,bmp.height)*(.01f+.06f*power)).roundToInt())
        for(box in boxes.filter { it.active }) {
            val (x,y,r,b)=box.pixels(bmp.width,bmp.height)
            val rect=Rect(x,y,r,b)
            if(rect.isEmpty) continue
            if(style==0) {
                val row=IntArray(rect.width())
                blackout(row,row.size,Area(0f,0f,1f,1f))
                for(line in y until b) bmp.setPixels(row,0,row.size,x,line,row.size,1)
                continue
            }
            val step=if(style==1) unit else max(1,unit/7)
            val w=max(1,rect.width()/step)
            val h=max(1,rect.height()/step)
            val patch=Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888)
            val paint=Paint(Paint.FILTER_BITMAP_FLAG)
            Canvas(patch).drawBitmap(bmp,rect,Rect(0,0,w,h),paint)
            if(style!=1) {
                val pixels=IntArray(w*h)
                patch.getPixels(pixels,0,w,0,0,w,h)
                patch.setPixels(gaussian(pixels,w,h,3.0),0,w,0,0,w,h)
            }
            paint.isFilterBitmap=style!=1
            canvas.drawBitmap(patch,null,rect,paint)
            if(style==3) canvas.drawRect(rect,Paint().apply { color=0x99ebf5ff.toInt() })
            patch.recycle()
        }
        return bmp
    }

    fun clean(file:File,target:File,boxes:List<Area>,style:Int,power:Float,full:Boolean,png:Boolean) {
        val bitmap=burn(photo(file,if(full) 0 else 2048),boxes,style,power)
        try {
            if(png) target.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG,100,it)) }
            else {
                val stream=ByteArrayOutputStream()
                check(bitmap.compress(Bitmap.CompressFormat.JPEG,95,stream))
                target.writeBytes(stripTags(stream.toByteArray()))
            }
        } finally { bitmap.recycle() }
        check(inspect(target).isEmpty())
    }
    fun flatten(src:Source,target:File,boxes:Map<Int,List<Area>>,style:Int,power:Float,dpi:Int) {
        require(style in 0..1 && dpi in listOf(150,200))
        render(src.files.first()).use { reader ->
            val doc=PdfDocument()
            try {
                for(i in 0 until reader.pageCount) reader.openPage(i).use { page ->
                    val bmp=burn(raster(page,dpi/72f,true),boxes[i].orEmpty(),style,power)
                    try {
                        val info=PdfDocument.PageInfo.Builder(page.width,page.height,i+1).create()
                        val result=doc.startPage(info)
                        try {
                            result.canvas.drawBitmap(bmp,null,Rect(0,0,page.width,page.height),null)
                        } finally { doc.finishPage(result) }
                    } finally { bmp.recycle() }
                }
                target.outputStream().use { doc.writeTo(it) }
            } finally { doc.close() }
        }
        render(target).use { flat ->
            check(flat.pageCount==src.count)
            if(Build.VERSION.SDK_INT>=35) {
                for(i in 0 until flat.pageCount) flat.openPage(i).use { page ->
                    check(page.textContents.all { it.text.isBlank() })
                }
            }
        }
    }
}
