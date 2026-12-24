package com.safereenzone.safereen_hub.alarm

import android.content.Context
import android.content.Intent
import org.json.JSONObject

/**
 * Um alarme agendado no AlarmManager. `weekly` reagenda +7 dias ao tocar.
 *
 * `gradual`: o volume sobe aos poucos. `snoozeMinutes`: 0 = sem soneca.
 * `challenge`: só para depois de resolver contas.
 */
data class StoredAlarm(
    val id: Int,
    val title: String,
    val triggerAt: Long,
    val weekly: Boolean,
    val gradual: Boolean = false,
    val snoozeMinutes: Int = DEFAULT_SNOOZE_MINUTES,
    val challenge: Boolean = false,
) {
    fun toJson(): String = JSONObject()
        .put("id", id)
        .put("title", title)
        .put("triggerAt", triggerAt)
        .put("weekly", weekly)
        .put("gradual", gradual)
        .put("snoozeMinutes", snoozeMinutes)
        .put("challenge", challenge)
        .toString()

    /** O mesmo alarme, daqui a [snoozeMinutes], com as mesmas opções. */
    fun snoozed(now: Long = System.currentTimeMillis()): StoredAlarm = copy(
        id = AlarmRingingService.snoozeId(id),
        triggerAt = now + snoozeMinutes * 60_000L,
        weekly = false,
    )

    fun putIn(intent: Intent): Intent = intent.putExtra(EXTRA_ALARM, toJson())

    companion object {
        const val DEFAULT_SNOOZE_MINUTES = 10
        private const val EXTRA_ALARM = "alarm_json"

        fun from(intent: Intent?): StoredAlarm? = intent?.getStringExtra(EXTRA_ALARM)?.let(::fromJson)

        fun fromJson(raw: String): StoredAlarm? = try {
            val json = JSONObject(raw)
            StoredAlarm(
                json.getInt("id"),
                json.optString("title", "Alarme"),
                json.getLong("triggerAt"),
                json.optBoolean("weekly", false),
                json.optBoolean("gradual", false),
                json.optInt("snoozeMinutes", DEFAULT_SNOOZE_MINUTES),
                json.optBoolean("challenge", false),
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
        AlarmStorage.prefs(context, PREFS)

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
