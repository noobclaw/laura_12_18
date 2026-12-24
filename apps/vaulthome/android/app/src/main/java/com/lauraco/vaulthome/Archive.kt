package com.lauraco.vaulthome

import java.io.ByteArrayOutputStream
import java.util.zip.*

object PortableZIP {
    private const val name="VaultHome.vhbackup"
    fun export(home:Home):ByteArray {
        val body=Backup.export(home)
        val out=ByteArrayOutputStream()
        ZipOutputStream(out).use { zip ->
            val entry=ZipEntry(name).apply {
                method=ZipEntry.STORED
                size=body.size.toLong()
                compressedSize=size
                crc=CRC32().apply { update(body) }.value
            }
            zip.putNextEntry(entry)
            zip.write(body)
            zip.closeEntry()
        }
        return out.toByteArray()
    }
    fun restore(data:ByteArray):Home {
        if(data.firstOrNull()!=80.toByte()) return Backup.restore(data)
        require(data.size>=22 && data.copyOfRange(data.size-22,data.size-18).contentEquals(byteArrayOf(80,75,5,6)))
        return ZipInputStream(data.inputStream()).use { zip ->
            val entry=requireNotNull(zip.nextEntry)
            require(entry.name==name && entry.method==ZipEntry.STORED && entry.size<=data.size)
            val body=zip.readBytes()
            require(zip.nextEntry==null)
            Backup.restore(body)
        }
    }
}
