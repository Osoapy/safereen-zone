package com.safereenzone.safereen_hub.keyboard

import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/**
 * Histórico do que foi copiado. Fica só neste aparelho, fora do backup, e sem
 * o que os apps marcam como sensível (senhas).
 */
object ClipHistory {
    // Mesmo valor de ClipDescription.EXTRA_IS_SENSITIVE (Android 13), que os
    // gerenciadores de senha usam também em versões antigas.
    private const val SENSITIVE = "android.content.extra.IS_SENSITIVE"

    private fun file(context: Context) = File(context.noBackupFilesDir, "keyboard_clips.json")

    @Synchronized
    fun all(context: Context): List<Clip> = ClipRules.prune(read(context), System.currentTimeMillis())

    /** Guarda o que está na área de transferência agora. */
    @Synchronized
    fun capture(context: Context) {
        val manager = context.getSystemService(ClipboardManager::class.java) ?: return
        val description = manager.primaryClipDescription ?: return
        if (description.extras?.getBoolean(SENSITIVE) == true) return
        val isText = description.hasMimeType(ClipDescription.MIMETYPE_TEXT_PLAIN) ||
            description.hasMimeType(ClipDescription.MIMETYPE_TEXT_HTML)
        if (!isText) return
        val text = manager.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.text?.toString() ?: return
        val list = read(context)
        if (list.firstOrNull()?.text == text) return
        // Reabrir o teclado não traz de volta o que foi apagado do histórico.
        if (text.hashCode() == removed) return
        write(context, ClipRules.add(list, text, System.currentTimeMillis()))
    }

    private var removed: Int? = null

    @Synchronized
    fun remove(context: Context, clip: Clip) {
        removed = clip.text.hashCode()
        write(context, read(context).filter { it.text != clip.text })
    }

    @Synchronized
    fun togglePin(context: Context, clip: Clip) = write(
        context,
        read(context).map { if (it.text == clip.text) it.copy(pinned = !it.pinned) else it },
    )

    @Synchronized
    fun clear(context: Context) {
        file(context).delete()
    }

    private fun read(context: Context): List<Clip> = runCatching {
        val json = JSONArray(file(context).readText())
        (0 until json.length()).map {
            val item = json.getJSONObject(it)
            Clip(item.getString("text"), item.getLong("at"), item.optBoolean("pinned"))
        }
    }.getOrDefault(emptyList())

    private fun write(context: Context, list: List<Clip>) {
        val json = JSONArray()
        for (clip in list) {
            json.put(JSONObject().put("text", clip.text).put("at", clip.at).put("pinned", clip.pinned))
        }
        runCatching { file(context).writeText(json.toString()) }
    }
}
