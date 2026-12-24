package com.safereenzone.safereen_hub.widget

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * O que os widgets mostram (última cópia enviada pelo app) e a fila do que foi
 * tocado neles, que o app passa para a conta quando abre.
 */
object WidgetStore {
    private const val DATA = "data"
    private const val QUEUE = "queue"

    private fun prefs(context: Context) = context.getSharedPreferences("safereen_widgets", Context.MODE_PRIVATE)

    fun items(context: Context, kind: String): List<JSONObject> = runCatching {
        val list = JSONObject(prefs(context).getString(DATA, null) ?: "{}").optJSONArray(kind) ?: JSONArray()
        (0 until list.length()).map { list.getJSONObject(it) }
    }.getOrDefault(emptyList())

    @Synchronized
    fun setData(context: Context, data: String) {
        // Algo tocado enquanto o app lia a conta: a próxima cópia já vem certa.
        if (queue(context).isEmpty()) prefs(context).edit().putString(DATA, data).commit()
        ListWidget.refresh(context)
    }

    @Synchronized
    fun queue(context: Context): List<String> = runCatching {
        val list = JSONArray(prefs(context).getString(QUEUE, null) ?: "[]")
        (0 until list.length()).map { list.getString(it) }
    }.getOrDefault(emptyList())

    @Synchronized
    fun dropQueue(context: Context, count: Int) = saveQueue(context, queue(context).drop(count))

    @Synchronized
    fun clear(context: Context) {
        prefs(context).edit().clear().commit()
        ListWidget.refresh(context)
    }

    @Synchronized
    fun completeTask(context: Context, id: String) {
        val tasks = items(context, "tasks")
        if (tasks.none { it.optString("id") == id }) return
        enqueue(context, JSONObject().put("type", "task").put("id", id))
        replace(context, "tasks", tasks.filter { it.optString("id") != id })
    }

    @Synchronized
    fun changeCounter(context: Context, id: String, direction: Int) {
        val counters = items(context, "counters")
        val counter = counters.firstOrNull { it.optString("id") == id } ?: return
        val value = counter.optInt("value")
        val step = counter.optInt("step", 1)
        // O contador não passa de zero para baixo.
        val amount = if (direction > 0) step else -minOf(step, value)
        if (amount == 0) return
        enqueue(context, JSONObject().put("type", "counter").put("id", id).put("amount", amount))
        counter.put("value", value + amount)
        replace(context, "counters", counters)
    }

    private fun enqueue(context: Context, item: JSONObject) =
        saveQueue(context, queue(context) + item.put("at", System.currentTimeMillis()).toString())

    private fun saveQueue(context: Context, queue: List<String>) {
        prefs(context).edit().putString(QUEUE, JSONArray(queue).toString()).commit()
    }

    private fun replace(context: Context, kind: String, items: List<JSONObject>) {
        val data = JSONObject(prefs(context).getString(DATA, null) ?: "{}").put(kind, JSONArray(items))
        prefs(context).edit().putString(DATA, data.toString()).commit()
    }
}
