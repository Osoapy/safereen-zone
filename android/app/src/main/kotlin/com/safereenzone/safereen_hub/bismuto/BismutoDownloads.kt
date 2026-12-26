package com.safereenzone.safereen_hub.bismuto

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Base64
import java.io.File
import java.io.OutputStream

/** Guarda em Downloads um arquivo que a página manda em pedaços. */
class BismutoDownloads(private val context: Context) {
    private var out: OutputStream? = null
    private var uri: Uri? = null
    private var file: File? = null

    fun start(name: String, type: String): Boolean {
        end(false)
        val safe = safeName(name)
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, safe)
                    if (type.isNotBlank()) put(MediaStore.Downloads.MIME_TYPE, type.substringBefore(';'))
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                uri = context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                out = uri?.let { context.contentResolver.openOutputStream(it) }
            } else {
                // Antes do Android 10, Downloads pediria acesso a todos os arquivos.
                val dir = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
                file = File(dir, safe)
                out = file!!.outputStream()
            }
            out != null
        } catch (_: Exception) {
            end(false)
            false
        }
    }

    fun part(base64: String): Boolean = try {
        out!!.write(Base64.decode(base64, Base64.DEFAULT))
        true
    } catch (_: Exception) {
        false
    }

    /** Devolve se o arquivo ficou guardado. Incompleto, é apagado. */
    fun end(done: Boolean): Boolean {
        val open = out ?: return false.also { uri?.let(::delete); uri = null; file = null }
        out = null
        var ok = done
        try {
            open.close()
            val saved = uri
            if (ok && saved != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val ready = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
                context.contentResolver.update(saved, ready, null, null)
            }
        } catch (_: Exception) {
            ok = false
        }
        if (!ok) {
            uri?.let(::delete)
            file?.delete()
        }
        uri = null
        file = null
        return ok
    }

    private fun delete(uri: Uri) {
        runCatching { context.contentResolver.delete(uri, null, null) }
    }

    companion object {
        /** O nome vem de outra pessoa: sem pastas nem caracteres proibidos. */
        fun safeName(name: String): String = name
            .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_")
            .trim().trimStart('.')
            .let { if (it.length > 120) it.take(100) + it.takeLast(20) else it }
            .ifBlank { "arquivo" }
    }
}
