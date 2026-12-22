package com.safereenzone.safereen_hub.keyboard

import android.content.Context
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.drawable.Animatable
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

class Gif(val id: String, val title: String, val preview: String, val full: String, val ratio: Float)

/** Busca de GIFs no GIPHY. Só o texto da busca sai do celular. */
object Giphy {
    private const val META = "com.safereenzone.safereen_hub.GIPHY_API_KEY"
    private const val CACHE_LIMIT = 40L * 1024 * 1024

    /** Chave digitada nas configurações ou, sem ela, a que veio no build. */
    fun key(context: Context): String {
        val own = KeyboardPrefs.prefs(context).getString(KeyboardPrefs.GIPHY_KEY, null).orEmpty().trim()
        if (own.isNotEmpty()) return own
        return runCatching {
            context.packageManager.getApplicationInfo(context.packageName, PackageManager.GET_META_DATA)
                .metaData?.getString(META).orEmpty()
        }.getOrDefault("")
    }

    fun search(context: Context, query: String, language: String): List<Gif> {
        val base = "https://api.giphy.com/v1/gifs/"
        val common = "api_key=${Uri.encode(key(context))}&limit=30&rating=pg-13&bundle=messaging_non_clips"
        val url = if (query.isBlank()) {
            "${base}trending?$common"
        } else {
            "${base}search?$common&lang=$language&q=${Uri.encode(query.take(50))}"
        }
        val data = JSONObject(String(read(url))).getJSONArray("data")
        return (0 until data.length()).mapNotNull { i ->
            val item = data.getJSONObject(i)
            val images = item.optJSONObject("images") ?: return@mapNotNull null
            val small = images.optJSONObject("fixed_width_small") ?: images.optJSONObject("fixed_width")
            val full = images.optJSONObject("downsized") ?: images.optJSONObject("fixed_width")
            val preview = small?.optString("url").orEmpty()
            val target = full?.optString("url").orEmpty()
            if (small == null || preview.isEmpty() || target.isEmpty()) return@mapNotNull null
            val width = small.optString("width").toFloatOrNull() ?: 1f
            val height = small.optString("height").toFloatOrNull() ?: 1f
            Gif(item.optString("id"), item.optString("title", "GIF"), preview, target, (width / height).coerceIn(.5f, 2.2f))
        }
    }

    /** Baixa para o cache (ou devolve o que já está lá). */
    fun file(context: Context, url: String): File {
        val dir = File(context.cacheDir, "gifs").apply { mkdirs() }
        val name = MessageDigest.getInstance("SHA-1").digest(url.substringBefore('?').toByteArray())
            .joinToString("") { "%02x".format(it) }
        val file = File(dir, "$name.gif")
        if (file.exists() && file.length() > 0) {
            file.setLastModified(System.currentTimeMillis())
            return file
        }
        val temp = File.createTempFile(name, ".part", dir)
        temp.writeBytes(read(url))
        if (!temp.renameTo(file)) throw IOException("cache")
        return file
    }

    fun trimCache(context: Context) {
        val files = File(context.cacheDir, "gifs").listFiles()?.sortedByDescending { it.lastModified() } ?: return
        var total = 0L
        for (file in files) {
            total += file.length()
            if (total > CACHE_LIMIT) file.delete()
        }
    }

    fun drawable(context: Context, file: File): Drawable =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            ImageDecoder.decodeDrawable(ImageDecoder.createSource(file))
        } else {
            BitmapDrawable(context.resources, BitmapFactory.decodeFile(file.path))
        }

    fun play(drawable: Drawable?) = (drawable as? Animatable)?.start()

    private fun read(url: String): ByteArray {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = 8_000
        connection.readTimeout = 12_000
        try {
            val code = connection.responseCode
            if (code == 401 || code == 403) throw InvalidKey()
            if (code != 200) throw IOException("HTTP $code")
            return connection.inputStream.use { it.readBytes() }
        } finally {
            connection.disconnect()
        }
    }

    class InvalidKey : IOException()
}
