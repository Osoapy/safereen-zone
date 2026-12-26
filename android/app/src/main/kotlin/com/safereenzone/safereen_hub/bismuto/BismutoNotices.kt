package com.safereenzone.safereen_hub.bismuto

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.util.Base64
import com.safereenzone.safereen_hub.R

/** Os avisos do Bismuto como notificações do celular. */
object BismutoNotices {
    const val CALL = "bismuto_call"
    const val ONLINE = "bismuto_online"
    private const val NEWS = "bismuto_news"
    private const val NEWS_SILENT = "bismuto_news_silent"
    private const val ID = 4792

    /** O endereço aberto por último, para a notificação reabrir a tela. */
    var home: String = ""

    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)

    fun builder(context: Context, channel: String): Notification.Builder {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            return Notification.Builder(context)
                .setPriority(if (channel == NEWS) Notification.PRIORITY_HIGH else Notification.PRIORITY_LOW)
        }
        val (label, importance) = when (channel) {
            CALL -> R.string.bismuto_call_channel to NotificationManager.IMPORTANCE_LOW
            ONLINE -> R.string.bismuto_online_channel to NotificationManager.IMPORTANCE_MIN
            NEWS -> R.string.bismuto_news_channel to NotificationManager.IMPORTANCE_HIGH
            else -> R.string.bismuto_news_silent_channel to NotificationManager.IMPORTANCE_LOW
        }
        manager(context).createNotificationChannel(NotificationChannel(channel, context.getString(label), importance))
        return Notification.Builder(context, channel)
    }

    /** Volta à tela que já está aberta, na página [path]. */
    fun open(context: Context, path: String): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, BismutoActivity::class.java)
            .setData(Uri.fromParts("bismuto", path, null)) // um pedido por página
            .putExtra(BismutoActivity.EXTRA_HOME, home)
            .putExtra(BismutoActivity.EXTRA_PATH, path)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun show(context: Context, tag: String, title: String, text: String, icon: String, path: String, silent: Boolean) {
        val picture = runCatching {
            Base64.decode(icon, Base64.DEFAULT).let { BitmapFactory.decodeByteArray(it, 0, it.size) }
        }.getOrNull()
        val notice = builder(context, if (silent) NEWS_SILENT else NEWS)
            .setSmallIcon(R.drawable.ic_stat_bismuto)
            .setColor(context.getColor(R.color.bismuto_background))
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setCategory(Notification.CATEGORY_MESSAGE)
            // Bloqueado, só aparece que chegou algo: as conversas são cifradas.
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .setContentIntent(open(context, path))
        if (picture != null) notice.setLargeIcon(picture)
        manager(context).notify(PREFIX + tag, ID, notice.build())
    }

    fun close(context: Context, tag: String) = manager(context).cancel(PREFIX + tag, ID)

    /** Abriu o Bismuto: o que chegou já está na tela. */
    fun clear(context: Context) = manager(context).activeNotifications
        .filter { it.id == ID && it.tag?.startsWith(PREFIX) == true }
        .forEach { manager(context).cancel(it.tag, it.id) }

    /** Como o navegador responde: "granted", "denied" ou "default". */
    fun permission(activity: Activity): String = when {
        manager(activity).areNotificationsEnabled() -> "granted"
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU -> "denied"
        activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED -> "denied"
        else -> "default"
    }

    private const val PREFIX = "bismuto:"
}
