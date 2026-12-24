package com.safereenzone.safereen_hub.alarm

import android.app.Activity
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Ponte Dart <-> alarmes nativos (canal "safereen/alarm"). */
class AlarmChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL)

    init {
        channel.setMethodCallHandler(this)
        AlarmUpcoming.listener = {
            activity.runOnUiThread { channel.invokeMethod("skipsChanged", null) }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "schedule" -> {
                    if (!AlarmScheduler.canScheduleExact(activity)) {
                        return result.error("exact_alarm_denied", "Permissão de alarme exato negada", null)
                    }
                    AlarmScheduler.schedule(
                        activity,
                        StoredAlarm(
                            id = call.argument<Int>("id")!!,
                            title = call.argument<String>("title") ?: "Alarme",
                            triggerAt = call.argument<Number>("triggerAt")!!.toLong(),
                            weekly = call.argument<Boolean>("weekly") ?: false,
                            gradual = call.argument<Boolean>("gradual") ?: false,
                            snoozeMinutes = call.argument<Int>("snoozeMinutes")
                                ?: StoredAlarm.DEFAULT_SNOOZE_MINUTES,
                            challenge = call.argument<Boolean>("challenge") ?: false,
                        ),
                    )
                    result.success(null)
                }
                "cancel" -> {
                    val id = call.argument<Int>("id")!!
                    AlarmScheduler.cancel(activity, id)
                    AlarmScheduler.cancel(activity, AlarmRingingService.snoozeId(id))
                    result.success(null)
                }
                "cancelAll" -> {
                    AlarmScheduler.cancelAll(activity)
                    result.success(null)
                }
                // Adiamentos (ids negativos) existem só neste aparelho.
                "scheduledIds" -> result.success(
                    AlarmStore.all(activity).map { it.id }.filter { it > 0 },
                )
                "canScheduleExactAlarms" -> result.success(AlarmScheduler.canScheduleExact(activity))
                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        activity.startActivity(
                            Intent(
                                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                Uri.parse("package:${activity.packageName}"),
                            ),
                        )
                    }
                    result.success(null)
                }
                "canUseFullScreenIntent" -> result.success(canUseFullScreenIntent())
                "canDrawOverlays" -> result.success(AlarmRingingService.canOverlay(activity))
                "openOverlaySettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        activity.startActivity(
                            Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:${activity.packageName}"),
                            ),
                        )
                    }
                    result.success(null)
                }
                "openFullScreenIntentSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        activity.startActivity(
                            Intent(
                                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                Uri.parse("package:${activity.packageName}"),
                            ),
                        )
                    }
                    result.success(null)
                }
                "setMasterSound" -> {
                    AlarmSound.setMaster(activity, call.argument<Boolean>("master") ?: false)
                    result.success(null)
                }
                "getCustomSound" -> result.success(AlarmSound.customName(activity))
                "setCustomSound" -> {
                    val bytes = call.argument<ByteArray>("bytes")!!
                    val name = call.argument<String>("name") ?: "Arquivo"
                    // Copiar e validar fora da thread principal.
                    Thread {
                        val error = runCatching { AlarmSound.setCustom(activity, bytes, name) }
                            .exceptionOrNull()
                        activity.runOnUiThread {
                            if (error == null) {
                                result.success(null)
                            } else {
                                result.error("invalid_sound", error.message, null)
                            }
                        }
                    }.start()
                }
                "clearCustomSound" -> {
                    AlarmSound.clearCustom(activity)
                    result.success(null)
                }
                "upcoming" -> result.success(
                    AlarmUpcoming.next(activity)?.let {
                        mapOf("id" to it.id, "title" to it.title, "triggerAt" to it.triggerAt)
                    },
                )
                "skipNext" -> result.success(AlarmUpcoming.skip(activity, call.argument<Int>("id")!!))
                "pendingSkips" -> result.success(AlarmUpcoming.pendingSkips(activity))
                "clearSkip" -> {
                    AlarmUpcoming.clearSkip(activity, call.argument<Int>("id")!!)
                    result.success(null)
                }
                "getRinging" -> result.success(
                    AlarmRingingService.current?.let { mapOf("id" to it.id, "title" to it.title) },
                )
                "dismiss" -> {
                    AlarmRingingService.dismiss(activity)
                    result.success(null)
                }
                "snooze" -> {
                    AlarmRingingService.snooze(activity)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("alarm_error", error.message, null)
        }
    }

    private fun canUseFullScreenIntent(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        return activity.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()
    }

    companion object {
        const val CHANNEL = "safereen/alarm"
    }
}
