package com.safereenzone.safereen_hub.alarm

import android.content.Context
import org.json.JSONObject

/** Um alarme agendado no AlarmManager. `weekly` reagenda +7 dias ao tocar. */
data class StoredAlarm(
    val id: Int,
    val title: String,
    val triggerAt: Long,
    val weekly: Boolean,
) {
    fun toJson(): String = JSONObject()
        .put("id", id)
        .put("title", title)
        .put("triggerAt", triggerAt)
        .put("weekly", weekly)
        .toString()

    companion object {
        fun fromJson(raw: String): StoredAlarm? = try {
            val json = JSONObject(raw)
            StoredAlarm(
                json.getInt("id"),
                json.optString("title", "Alarme"),
                json.getLong("triggerAt"),
                json.optBoolean("weekly", false),
            )
        } catch (_: Exception) {
            null
        }
    }
}

/**
 * Persistência local dos alarmes, para reagendar depois de reiniciar o
 * celular, atualizar o app ou mudar o fuso horário.
 */
object AlarmStore {
    private const val PREFS = "safereen_alarms"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun save(context: Context, alarm: StoredAlarm) {
        prefs(context).edit().putString(alarm.id.toString(), alarm.toJson()).apply()
    }

    fun get(context: Context, id: Int): StoredAlarm? =
        prefs(context).getString(id.toString(), null)?.let(StoredAlarm::fromJson)

    fun remove(context: Context, id: Int) {
        prefs(context).edit().remove(id.toString()).apply()
    }

    fun all(context: Context): List<StoredAlarm> =
        prefs(context).all.values.mapNotNull { (it as? String)?.let(StoredAlarm::fromJson) }
}
