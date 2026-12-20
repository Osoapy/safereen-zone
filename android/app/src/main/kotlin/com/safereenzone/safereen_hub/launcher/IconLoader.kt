package com.safereenzone.safereen_hub.launcher

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import android.util.LruCache
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import java.io.ByteArrayOutputStream

data class IconRequest(
    val pkg: String,
    val cls: String,
    val size: Int,
    val pack: String?,
    /** "system" = como o Android desenha; outro valor = quadrado cheio, o Flutter recorta. */
    val shape: String,
    val mono: Boolean,
    val monoColor: Int,
    val monoBackground: Int,
)

/** Desenha o ícone de um app em PNG, com pacote de ícones, formato e monocromia. */
object IconLoader {
    private val cache = object : LruCache<IconRequest, ByteArray>(16 * 1024 * 1024) {
        override fun sizeOf(key: IconRequest, value: ByteArray) = value.size
    }

    fun clear() = cache.evictAll()

    fun load(context: Context, request: IconRequest): ByteArray {
        cache.get(request)?.let { return it }
        val pm = context.packageManager
        val component = ComponentName(request.pkg, request.cls)
        val packed = request.pack?.let { IconPacks.drawable(context, it, component) }
        val drawable = packed
            ?: runCatching { pm.getActivityIcon(component) }.getOrNull()
            ?: runCatching { pm.getApplicationIcon(request.pkg) }.getOrNull()
            ?: pm.defaultActivityIcon

        val size = request.size
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val adaptive = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && drawable is AdaptiveIconDrawable
        val bleed = request.shape != "system"
        var tinted = false

        if (request.mono && packed == null && adaptive && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val monochrome = (drawable as AdaptiveIconDrawable).monochrome
            if (monochrome != null) {
                // Ícone temático (Android 13+): desenho do próprio app em uma cor.
                if (bleed) {
                    canvas.drawColor(request.monoBackground)
                } else {
                    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = request.monoBackground }
                    canvas.drawCircle(size / 2f, size / 2f, size / 2f, paint)
                }
                monochrome.mutate().colorFilter = PorterDuffColorFilter(request.monoColor, PorterDuff.Mode.SRC_IN)
                drawLayer(canvas, monochrome, size)
                tinted = true
            }
        }
        if (!tinted) {
            when {
                bleed && adaptive -> {
                    val icon = drawable as AdaptiveIconDrawable
                    icon.background?.let { drawLayer(canvas, it, size) }
                    icon.foreground?.let { drawLayer(canvas, it, size) }
                }
                bleed && packed == null -> {
                    // Ícone antigo (não adaptativo): centraliza sobre fundo branco.
                    canvas.drawColor(Color.WHITE)
                    val inset = (size * 0.17f).toInt()
                    drawable.setBounds(inset, inset, size - inset, size - inset)
                    drawable.draw(canvas)
                }
                else -> {
                    drawable.setBounds(0, 0, size, size)
                    drawable.draw(canvas)
                }
            }
        }

        val result = if (request.mono && !tinted) grayscale(bitmap) else bitmap
        val bytes = ByteArrayOutputStream().use {
            result.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
        cache.put(request, bytes)
        return bytes
    }

    /** Camada adaptativa: 108dp com 72dp visíveis, então sobra 1/4 de cada lado. */
    private fun drawLayer(canvas: Canvas, layer: Drawable, size: Int) {
        val extra = size / 4
        layer.setBounds(-extra, -extra, size + extra, size + extra)
        layer.draw(canvas)
    }

    private fun grayscale(source: Bitmap): Bitmap {
        val out = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
        val paint = Paint().apply { colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) }) }
        Canvas(out).drawBitmap(source, 0f, 0f, paint)
        return out
    }
}

/** Pacotes de ícones no formato ADW/Nova (appfilter.xml), o padrão da Play Store. */
object IconPacks {
    private val actions = listOf(
        "org.adw.launcher.THEMES",
        "com.novalauncher.THEME",
        "com.teslacoilsw.launcher.THEME",
        "com.gau.go.launcherex.theme",
    )
    private var loaded: String? = null
    private var resources: Resources? = null
    private var byComponent: Map<String, String> = emptyMap()
    private var byPackage: Map<String, String> = emptyMap()

    fun list(context: Context): List<Map<String, String>> {
        val pm = context.packageManager
        val found = linkedMapOf<String, String>()
        for (action in actions) {
            for (info in pm.queryIntentActivities(Intent(action), 0)) {
                found.getOrPut(info.activityInfo.packageName) { info.loadLabel(pm).toString() }
            }
        }
        return found.map { mapOf("package" to it.key, "label" to it.value) }.sortedBy { it["label"] }
    }

    @Synchronized
    fun drawable(context: Context, pack: String, component: ComponentName): Drawable? {
        if (loaded != pack) load(context, pack)
        val res = resources ?: return null
        val name = byComponent["${component.packageName}/${component.className}"]
            ?: byPackage[component.packageName]
            ?: return null
        @Suppress("DiscouragedApi")
        val id = res.getIdentifier(name, "drawable", pack)
        if (id == 0) return null
        return runCatching { res.getDrawable(id, null) }.getOrNull()
    }

    private fun load(context: Context, pack: String) {
        loaded = pack
        resources = null
        byComponent = emptyMap()
        byPackage = emptyMap()
        val res = runCatching { context.packageManager.getResourcesForApplication(pack) }.getOrNull() ?: return
        val parser: XmlPullParser = runCatching {
            @Suppress("DiscouragedApi")
            val id = res.getIdentifier("appfilter", "xml", pack)
            if (id != 0) {
                res.getXml(id)
            } else {
                XmlPullParserFactory.newInstance().newPullParser().apply {
                    setInput(res.assets.open("appfilter.xml"), "UTF-8")
                }
            }
        }.getOrNull() ?: return

        val components = HashMap<String, String>()
        val packages = HashMap<String, String>()
        runCatching {
            while (parser.eventType != XmlPullParser.END_DOCUMENT) {
                if (parser.eventType == XmlPullParser.START_TAG && parser.name == "item") {
                    val raw = parser.getAttributeValue(null, "component")
                    val drawable = parser.getAttributeValue(null, "drawable")
                    val inner = raw?.substringAfter('{', "")?.substringBefore('}')
                    if (!inner.isNullOrEmpty() && !drawable.isNullOrEmpty() && inner.contains('/')) {
                        val pkg = inner.substringBefore('/')
                        var cls = inner.substringAfter('/')
                        if (cls.startsWith('.')) cls = pkg + cls
                        components["$pkg/$cls"] = drawable
                        packages.putIfAbsent(pkg, drawable)
                    }
                }
                parser.next()
            }
        }
        resources = res
        byComponent = components
        byPackage = packages
    }
}
