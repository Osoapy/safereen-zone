package com.safereenzone.safereen_hub.launcher

import android.app.Activity
import android.app.ActivityOptions
import android.app.AlarmManager
import android.app.SearchManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.BatteryManager
import android.provider.AlarmClock
import android.provider.Settings
import com.safereenzone.safereen_hub.MainActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Ponte Dart <-> launcher (canal "safereen/launcher"), usada pelo app e pelo launcher. */
class LauncherChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL)
    private val listener: () -> Unit = { emit("configChanged") }

    init {
        channel.setMethodCallHandler(this)
        LauncherBus.add(listener)
    }

    fun emit(method: String) {
        activity.runOnUiThread { channel.invokeMethod(method, null) }
    }

    fun dispose() {
        LauncherBus.remove(listener)
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getConfig" -> result.success(LauncherStore.get(activity))
                "setConfig" -> {
                    LauncherStore.set(activity, call.argument<String>("json")!!)
                    LauncherBus.changed(except = listener)
                    result.success(null)
                }
                "getApps" -> background(result) { AppList.load(activity) }
                "getIcon" -> background(result) {
                    IconLoader.load(
                        activity,
                        IconRequest(
                            pkg = call.argument<String>("package")!!,
                            cls = call.argument<String>("activity")!!,
                            size = call.argument<Int>("size") ?: 144,
                            pack = call.argument<String>("pack"),
                            shape = call.argument<String>("shape") ?: "system",
                            mono = call.argument<Boolean>("mono") ?: false,
                            monoColor = (call.argument<Number>("monoColor") ?: 0xFFFFFFFF).toInt(),
                            monoBackground = (call.argument<Number>("monoBackground") ?: 0xFF31313D).toInt(),
                        ),
                    )
                }
                "getIconPacks" -> background(result) { IconPacks.list(activity) }
                "launch" -> result.success(
                    AppList.launch(
                        activity,
                        call.argument<String>("package")!!,
                        call.argument<String>("activity")!!,
                        call.argument<List<Int>>("rect"),
                    ),
                )
                "appInfo" -> result.success(
                    start(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:${call.argument<String>("package")}"),
                        ),
                    ),
                )
                "uninstall" -> result.success(
                    start(Intent(Intent.ACTION_DELETE, Uri.parse("package:${call.argument<String>("package")}"))),
                )
                "openAlarms" -> result.success(start(Intent(AlarmClock.ACTION_SHOW_ALARMS)))
                "openCalendar" -> result.success(
                    start(Intent(Intent.ACTION_VIEW, Uri.parse("content://com.android.calendar/time"))),
                )
                "webSearch" -> {
                    val query = call.argument<String>("query") ?: ""
                    result.success(
                        start(Intent(Intent.ACTION_WEB_SEARCH).putExtra(SearchManager.QUERY, query)) ||
                            start(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=${Uri.encode(query)}"))),
                    )
                }
                "storeSearch" -> {
                    val query = Uri.encode(call.argument<String>("query") ?: "")
                    result.success(
                        start(Intent(Intent.ACTION_VIEW, Uri.parse("market://search?q=$query"))) ||
                            start(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/search?q=$query&c=apps"))),
                    )
                }
                "expandNotifications" -> result.success(SystemActions.expandNotifications(activity))
                "lockScreen" -> result.success(LockService.lock(activity))
                "openAccessibilitySettings" -> result.success(start(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)))
                "nextAlarm" -> result.success(
                    (activity.getSystemService(Context.ALARM_SERVICE) as AlarmManager).nextAlarmClock?.triggerTime,
                )
                "battery" -> {
                    val manager = activity.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                    result.success(
                        mapOf(
                            "level" to manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY),
                            "charging" to manager.isCharging,
                        ),
                    )
                }
                "status" -> result.success(
                    mapOf(
                        "enabled" to LauncherState.isEnabled(activity),
                        "isDefault" to LauncherState.isDefault(activity),
                        "lockService" to LockService.isRunning(activity),
                        "suPresent" to Root.suPresent(),
                        "ownGestures" to NavGestures.isOn(activity),
                        "bankMode" to BankMode.isOn(activity),
                        "bankNotification" to BankMode.showsNotification(activity),
                        "ownGesturesPill" to NavGestures.showPill(activity),
                        "buttonsHidden" to NavGestures.buttonsHidden(activity),
                    ) + Xiaomi.info(activity),
                )
                "setEnabled" -> {
                    LauncherState.setEnabled(activity, call.argument<Boolean>("enabled") ?: false)
                    result.success(null)
                }
                "setOwnGestures" -> {
                    NavGestures.set(
                        activity,
                        call.argument<Boolean>("enabled") ?: false,
                        call.argument<Boolean>("pill"),
                    )
                    result.success(null)
                }
                "setBankMode" -> result.success(
                    BankMode.set(activity, call.argument<Boolean>("enabled") ?: false),
                )
                "setBankNotification" -> {
                    BankMode.setNotification(activity, call.argument<Boolean>("enabled") ?: true)
                    result.success(null)
                }
                "requestDefault" -> result.success(LauncherState.requestDefault(activity))
                "openHomeSettings" -> result.success(LauncherState.openHomeSettings(activity))
                "openLauncher" -> result.success(
                    start(Intent(activity, LauncherActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)),
                )
                "openSafereen" -> result.success(
                    start(
                        Intent(activity, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED),
                    ),
                )
                "setForceGestures" -> result.success(
                    Xiaomi.setForced(activity, call.argument<Boolean>("enabled") ?: true),
                )
                "openSettings" -> result.success(start(Intent(Settings.ACTION_SETTINGS)))
                "openUrl" -> result.success(
                    start(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url")))),
                )
                "rootCheck" -> background(result) { Root.check() }
                "rootApplyGestures" -> background(result) { Root.applyGestures(activity) }
                "setWallpaper" -> background(result) {
                    Wallpapers.set(
                        activity,
                        call.argument<String>("path")!!,
                        call.argument<String>("target") ?: "both",
                    )
                    null
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("launcher_error", error.message, null)
        }
    }

    private fun start(intent: Intent): Boolean = try {
        // Da tela inicial, tudo abre na própria tarefa (não empilha no launcher).
        if (activity is LauncherActivity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            val outcome = runCatching(work)
            activity.runOnUiThread {
                outcome.fold(
                    { result.success(it) },
                    { result.error("launcher_error", it.message, null) },
                )
            }
        }
    }

    companion object {
        const val CHANNEL = "safereen/launcher"
        private val executor = Executors.newFixedThreadPool(3)
    }
}

/** Avisa as outras telas abertas (app e launcher) que a configuração mudou. */
object LauncherBus {
    private val listeners = mutableSetOf<() -> Unit>()

    @Synchronized fun add(listener: () -> Unit) {
        listeners += listener
    }

    @Synchronized fun remove(listener: () -> Unit) {
        listeners -= listener
    }

    @Synchronized fun changed(except: () -> Unit) {
        listeners.filter { it !== except }.forEach { it() }
    }
}

/** Configuração do launcher (JSON), compartilhada entre o app e o launcher. */
object LauncherStore {
    private const val PREFS = "safereen_launcher"

    fun get(context: Context): String? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("config", null)

    fun set(context: Context, json: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("config", json).apply()
    }
}

object AppList {
    fun load(context: Context): List<Map<String, Any>> {
        val pm = context.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0).map { info ->
            val app = info.activityInfo.applicationInfo
            mapOf(
                "package" to info.activityInfo.packageName,
                "activity" to info.activityInfo.name,
                "label" to info.loadLabel(pm).toString(),
                "system" to ((app.flags and ApplicationInfo.FLAG_SYSTEM) != 0),
            )
        }
    }

    fun launch(activity: Activity, pkg: String, cls: String, rect: List<Int>?): Boolean {
        val options = rect?.takeIf { it.size == 4 }?.let {
            ActivityOptions.makeClipRevealAnimation(activity.window.decorView, it[0], it[1], it[2], it[3]).toBundle()
        }
        val intent = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setComponent(ComponentName(pkg, cls))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        return try {
            activity.startActivity(intent, options)
            true
        } catch (_: Exception) {
            val fallback = activity.packageManager.getLaunchIntentForPackage(pkg) ?: return false
            try {
                activity.startActivity(fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), options)
                true
            } catch (_: Exception) {
                false
            }
        }
    }
}

object SystemActions {
    /** Abre a cortina de notificações (API oculta, usada pelos launchers). */
    fun expandNotifications(context: Context): Boolean = try {
        val service = context.getSystemService("statusbar")
        Class.forName("android.app.StatusBarManager").getMethod("expandNotificationsPanel").invoke(service)
        true
    } catch (_: Exception) {
        false
    }
}
