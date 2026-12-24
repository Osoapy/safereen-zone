package com.safereenzone.safereen_hub.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.safereenzone.safereen_hub.MainActivity
import com.safereenzone.safereen_hub.R
import com.safereenzone.safereen_hub.system.SystemChannel
import org.json.JSONObject

/** Widget com título e lista. [kind] é a lista de WidgetStore. */
abstract class ListWidget(private val kind: String, private val title: Int, private val empty: Int) :
    AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_list)
            views.setTextViewText(R.id.widget_title, context.getString(title))
            views.setTextViewText(R.id.widget_empty, context.getString(empty))
            views.setOnClickPendingIntent(R.id.widget_title, open(context, kind, kind))
            views.setViewVisibility(R.id.widget_add, if (kind == NOTES) View.VISIBLE else View.GONE)
            views.setOnClickPendingIntent(R.id.widget_add, open(context, "new_note", "new_note"))
            views.setRemoteAdapter(
                R.id.widget_items,
                Intent(context, WidgetListService::class.java)
                    // O sistema guarda uma lista por "data"; extras não contam.
                    .setData(Uri.parse("safereen://widget/$kind")),
            )
            views.setEmptyView(R.id.widget_items, R.id.widget_empty)
            views.setPendingIntentTemplate(
                R.id.widget_items,
                if (kind == NOTES) open(context, "note", "note_item", mutable = true) else action(context),
            )
            manager.updateAppWidget(id, views)
        }
    }

    companion object {
        const val TASKS = "tasks"
        const val COUNTERS = "counters"
        const val NOTES = "notes"

        private val providers =
            listOf(TasksWidget::class.java, CountersWidget::class.java, NotesWidget::class.java)

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for (provider in providers) {
                val ids = manager.getAppWidgetIds(ComponentName(context, provider))
                @Suppress("DEPRECATION")
                if (ids.isNotEmpty()) manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_items)
            }
        }

        /** Itens da lista completam o intent, por isso ele precisa ser mutável. */
        private fun mutability(mutable: Boolean) = when {
            !mutable -> PendingIntent.FLAG_IMMUTABLE
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> PendingIntent.FLAG_MUTABLE
            else -> 0
        }

        private fun open(context: Context, target: String, request: String, mutable: Boolean = false) =
            PendingIntent.getActivity(
                context,
                request.hashCode(),
                Intent(context, MainActivity::class.java)
                    .putExtra(SystemChannel.EXTRA_TARGET, target)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or mutability(mutable),
            )

        private fun action(context: Context) = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetActionReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or mutability(true),
        )
    }
}

class TasksWidget : ListWidget(TASKS, R.string.widget_tasks, R.string.widget_tasks_empty)

class CountersWidget : ListWidget(COUNTERS, R.string.widget_counters, R.string.widget_counters_empty)

class NotesWidget : ListWidget(NOTES, R.string.widget_notes, R.string.widget_notes_empty)

/** Toques nos itens: concluir tarefa e mudar contador. */
class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        when (intent.getStringExtra(EXTRA_ACTION)) {
            DONE -> WidgetStore.completeTask(context, id)
            PLUS -> WidgetStore.changeCounter(context, id, 1)
            MINUS -> WidgetStore.changeCounter(context, id, -1)
        }
        ListWidget.refresh(context)
    }

    companion object {
        const val EXTRA_ID = "id"
        const val EXTRA_ACTION = "action"
        const val DONE = "done"
        const val PLUS = "plus"
        const val MINUS = "minus"
    }
}

class WidgetListService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        Factory(applicationContext, intent.data?.lastPathSegment.orEmpty())

    private class Factory(private val context: Context, private val kind: String) : RemoteViewsFactory {
        private var items: List<JSONObject> = emptyList()

        override fun onCreate() = Unit
        override fun onDestroy() = Unit
        override fun onDataSetChanged() {
            items = WidgetStore.items(context, kind)
        }

        override fun getCount() = items.size
        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) =
            items.getOrNull(position)?.optString("id").hashCode().toLong()

        override fun hasStableIds() = true

        override fun getViewAt(position: Int): RemoteViews? {
            val item = items.getOrNull(position) ?: return null
            val id = item.optString("id")
            val title = item.optString("title")
            return when (kind) {
                ListWidget.TASKS -> row(R.layout.widget_task).apply {
                    setTextViewText(R.id.widget_item_title, title)
                    setOnClickFillInIntent(R.id.widget_item_done, act(id, WidgetActionReceiver.DONE))
                    setContentDescription(R.id.widget_item_done, "Concluir $title")
                }
                ListWidget.COUNTERS -> row(R.layout.widget_counter).apply {
                    setTextViewText(R.id.widget_item_title, title)
                    setTextViewText(R.id.widget_item_value, item.optInt("value").toString())
                    val buttons = if (item.optBoolean("locked")) View.INVISIBLE else View.VISIBLE
                    setViewVisibility(R.id.widget_item_minus, buttons)
                    setViewVisibility(R.id.widget_item_plus, buttons)
                    setOnClickFillInIntent(R.id.widget_item_minus, act(id, WidgetActionReceiver.MINUS))
                    setOnClickFillInIntent(R.id.widget_item_plus, act(id, WidgetActionReceiver.PLUS))
                    setContentDescription(R.id.widget_item_minus, "Diminuir $title")
                    setContentDescription(R.id.widget_item_plus, "Aumentar $title")
                }
                else -> row(R.layout.widget_note).apply {
                    val text = item.optString("text")
                    setTextViewText(R.id.widget_item_title, title)
                    setTextViewText(R.id.widget_item_text, text)
                    setViewVisibility(R.id.widget_item_text, if (text.isEmpty()) View.GONE else View.VISIBLE)
                    setOnClickFillInIntent(R.id.widget_item, Intent().putExtra(SystemChannel.EXTRA_ID, id))
                }
            }
        }

        private fun row(layout: Int) = RemoteViews(context.packageName, layout)

        private fun act(id: String, action: String) = Intent()
            .putExtra(WidgetActionReceiver.EXTRA_ID, id)
            .putExtra(WidgetActionReceiver.EXTRA_ACTION, action)
    }
}
