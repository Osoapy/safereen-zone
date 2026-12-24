package com.safereenzone.safereen_hub.calls

import android.content.Context
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/** Escolhas e histórico do filtro. O histórico fica só no aparelho. */
object CallStore {
    private const val MAX_HISTORY = 100

    private fun prefs(context: Context) = context.getSharedPreferences("safereen_calls", Context.MODE_PRIVATE)

    private fun history(context: Context) = File(context.noBackupFilesDir, "calls.json")

    fun configJson(context: Context): String? = prefs(context).getString("config", null)

    fun setConfig(context: Context, json: String) {
        JSONObject(json) // Inválido não pode derrubar o filtro depois.
        prefs(context).edit().putString("config", json).commit()
    }

    fun config(context: Context): CallConfig {
        val json = configJson(context)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return CallConfig()
        val base = CallConfig()
        fun list(name: String, fallback: List<String>) =
            json.optJSONArray(name)?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: fallback
        return CallConfig(
            enabled = json.optBoolean("enabled", base.enabled),
            unknown = json.optBoolean("unknown", base.unknown),
            hidden = json.optBoolean("hidden", base.hidden),
            unverified = json.optBoolean("unverified", base.unverified),
            international = json.optBoolean("international", base.international),
            allowRepeat = json.optBoolean("allowRepeat", base.allowRepeat),
            silence = json.optBoolean("silence", base.silence),
            prefixes = list("prefixes", base.prefixes),
            blocked = list("blocked", base.blocked),
            allowed = list("allowed", base.allowed),
        )
    }

    @Synchronized
    fun historyJson(context: Context): String =
        runCatching { JSONArray(history(context).readText()).toString() }.getOrDefault("[]")

    /** Última vez que [number] foi bloqueado só por não estar nos contatos. */
    fun lastUnknownBlock(context: Context, number: String): Long? {
        val list = JSONArray(historyJson(context))
        return (0 until list.length()).map { list.getJSONObject(it) }
            .firstOrNull {
                it.optString("reason") == CallRules.UNKNOWN && CallRules.same(it.optString("number"), number)
            }
            ?.optLong("at")
    }

    @Synchronized
    fun record(context: Context, number: String, reason: String?, now: Long) {
        val old = JSONArray(historyJson(context))
        val list = JSONArray().put(
            JSONObject().put("number", number).put("at", now).put("reason", reason ?: JSONObject.NULL),
        )
        for (i in 0 until minOf(old.length(), MAX_HISTORY - 1)) list.put(old.get(i))
        runCatching { history(context).writeText(list.toString()) }
    }

    @Synchronized
    fun clearHistory(context: Context) {
        history(context).delete()
    }

    fun clear(context: Context) {
        prefs(context).edit().clear().commit()
        clearHistory(context)
    }
}
