package com.safereenzone.safereen_hub.launcher

import android.Manifest
import android.accessibilityservice.AccessibilityService
import android.app.Activity
import android.app.WallpaperManager
import android.app.role.RoleManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.graphics.Rect
import android.media.ExifInterface
import android.os.Build
import android.provider.Settings
import android.util.DisplayMetrics
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent

/** Liga/desliga o launcher como opção de tela inicial e checa se é o padrão. */
object LauncherState {
    private const val ALIAS = "com.safereenzone.safereen_hub.launcher.HomeAlias"
    private const val REQUEST_HOME = 4_242

    private fun alias(context: Context) = ComponentName(context.packageName, ALIAS)

    fun isEnabled(context: Context): Boolean =
        context.packageManager.getComponentEnabledSetting(alias(context)) ==
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED

    fun setEnabled(context: Context, enabled: Boolean) {
        context.packageManager.setComponentEnabledSetting(
            alias(context),
            if (enabled) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
    }

    fun isDefault(context: Context): Boolean {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val info = context.packageManager.resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)
        return info?.activityInfo?.packageName == context.packageName
    }

    /** Pede para virar a tela inicial padrão (diálogo do Android 10+). */
    fun requestDefault(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val roles = activity.getSystemService(RoleManager::class.java)
            if (roles != null && roles.isRoleAvailable(RoleManager.ROLE_HOME) && !roles.isRoleHeld(RoleManager.ROLE_HOME)) {
                return try {
                    @Suppress("DEPRECATION")
                    activity.startActivityForResult(roles.createRequestRoleIntent(RoleManager.ROLE_HOME), REQUEST_HOME)
                    true
                } catch (_: Exception) {
                    openHomeSettings(activity)
                }
            }
        }
        return openHomeSettings(activity)
    }

    fun openHomeSettings(activity: Activity): Boolean {
        for (action in listOf(Settings.ACTION_HOME_SETTINGS, Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS, Settings.ACTION_SETTINGS)) {
            try {
                activity.startActivity(Intent(action))
                return true
            } catch (_: Exception) {
                // Tenta a próxima tela.
            }
        }
        return false
    }
}

/**
 * Xiaomi/Redmi/POCO: ao trocar o launcher, o MIUI/HyperOS desliga os gestos
 * de tela cheia e volta aos 3 botões. A chave global `force_fsg_nav_bar`
 * religa os gestos; escrever nela exige WRITE_SECURE_SETTINGS, que só pode
 * ser concedida uma vez pelo ADB (nenhum app consegue se dar essa permissão).
 */
object Xiaomi {
    private const val KEY = "force_fsg_nav_bar"
    private const val PREFS = "safereen_launcher"
    private const val WANT = "wantGestures"

    /** Quantas vezes o app religou os gestos (para não brigar sem fim com o sistema). */
    private var restores = ArrayDeque<Long>()

    fun isXiaomi(): Boolean =
        listOf(Build.MANUFACTURER, Build.BRAND).any { it.lowercase() in setOf("xiaomi", "redmi", "poco") }

    fun isForced(context: Context): Boolean =
        Settings.Global.getInt(context.contentResolver, KEY, 0) == 1

    fun canWrite(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) == PackageManager.PERMISSION_GRANTED

    /** A escolha do usuário fica salva: o sistema pode desligar a chave sozinho. */
    fun wantsGestures(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(WANT, false)

    fun info(context: Context): Map<String, Any?> = mapOf(
        "xiaomi" to isXiaomi(),
        "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
        "sdk" to Build.VERSION.SDK_INT,
        "osVersion" to (property("ro.mi.os.version.name") ?: property("ro.miui.ui.version.name")),
        "gesturesForced" to isForced(context),
        "wantGestures" to wantsGestures(context),
        "canWriteSecure" to canWrite(context),
        "package" to context.packageName,
    )

    fun setForced(context: Context, enabled: Boolean): Boolean {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(WANT, enabled).apply()
        return write(context, enabled)
    }

    /**
     * Religa os gestos se o usuário quer e o sistema desligou. Chamado ao
     * abrir a tela inicial e quando a chave muda. Para de insistir se o
     * sistema desligar mais de 5 vezes em 1 minuto.
     */
    fun enforce(context: Context) {
        if (!isXiaomi() || !wantsGestures(context) || !canWrite(context) || isForced(context)) return
        // HyperOS sem o módulo: a barra de gestos ficaria morta. Não liga.
        if (isHyperOs() && !Root.moduleInstalled(context)) return
        val now = System.currentTimeMillis()
        while (restores.isNotEmpty() && now - restores.first() > 60_000) restores.removeFirst()
        if (restores.size >= 5) return
        restores.addLast(now)
        write(context, true)
    }

    private fun write(context: Context, enabled: Boolean): Boolean = try {
        Settings.Global.putInt(context.contentResolver, KEY, if (enabled) 1 else 0)
    } catch (_: SecurityException) {
        false
    }

    fun isHyperOs(): Boolean = property("ro.mi.os.version.name")?.uppercase()?.startsWith("OS") == true

    fun uri(): android.net.Uri = Settings.Global.getUriFor(KEY)

    private fun property(name: String): String? = try {
        Class.forName("android.os.SystemProperties")
            .getMethod("get", String::class.java)
            .invoke(null, name) as? String
    } catch (_: Exception) {
        null
    }?.takeIf { it.isNotBlank() }
}

/** Troca o papel de parede da tela inicial, da tela de bloqueio ou das duas. */
object Wallpapers {
    fun set(context: Context, path: String, target: String) {
        val (width, height) = screenSize(context)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= width && bounds.outHeight / (sample * 2) >= height) sample *= 2
        var bitmap = BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: throw IllegalArgumentException("Imagem inválida")

        val rotation = when (ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
        if (rotation != 0f) {
            bitmap = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, Matrix().apply { postRotate(rotation) }, true)
        }

        // Corta no centro com a proporção da tela.
        val screen = width.toFloat() / height
        val source = bitmap.width.toFloat() / bitmap.height
        val crop = if (source > screen) {
            val w = (bitmap.height * screen).toInt()
            Rect((bitmap.width - w) / 2, 0, (bitmap.width + w) / 2, bitmap.height)
        } else {
            val h = (bitmap.width / screen).toInt()
            Rect(0, (bitmap.height - h) / 2, bitmap.width, (bitmap.height + h) / 2)
        }
        val cropped = Bitmap.createBitmap(bitmap, crop.left, crop.top, crop.width(), crop.height())
        val scaled = if (cropped.width > width) Bitmap.createScaledBitmap(cropped, width, height, true) else cropped

        val flags = when (target) {
            "home" -> WallpaperManager.FLAG_SYSTEM
            "lock" -> WallpaperManager.FLAG_LOCK
            else -> WallpaperManager.FLAG_SYSTEM or WallpaperManager.FLAG_LOCK
        }
        WallpaperManager.getInstance(context).setBitmap(scaled, null, true, flags)
    }

    private fun screenSize(context: Context): Pair<Int, Int> {
        val manager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bounds = manager.maximumWindowMetrics.bounds
            bounds.width() to bounds.height()
        } else {
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION")
            manager.defaultDisplay.getRealMetrics(metrics)
            metrics.widthPixels to metrics.heightPixels
        }
    }
}

/**
 * Serviço de acessibilidade mínimo: só serve para bloquear a tela com o toque
 * duplo (GLOBAL_ACTION_LOCK_SCREEN, Android 9+). Não lê nada da tela.
 */
/**
 * Serviço de acessibilidade do launcher: bloqueia a tela (toque duplo) e
 * desenha os gestos próprios de navegação ([NavGestures]).
 *
 * Roda no processo separado ":gestos", para que fechar o Safereen nos
 * recentes não derrube os gestos. O app fala com ele por broadcast.
 */
class LockService : AccessibilityService() {
    private lateinit var gestures: GestureOverlay

    private val commands = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.getStringExtra("command")) {
                "lock" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN)
                }
                "refresh" -> gestures.refresh()
                "disable" -> disableSelf()
            }
        }
    }

    override fun onServiceConnected() {
        gestures = GestureOverlay(this)
        gestures.refresh()
        androidx.core.content.ContextCompat.registerReceiver(
            this,
            commands,
            android.content.IntentFilter(ACTION),
            androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        BankMode.onServiceConnected(this)
    }

    override fun onUnbind(intent: Intent?): Boolean {
        shutdown()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        shutdown()
        super.onDestroy()
    }

    private fun shutdown() {
        if (!::gestures.isInitialized) return
        gestures.detach()
        runCatching { unregisterReceiver(commands) }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onInterrupt() = Unit

    companion object {
        private const val ACTION = "com.safereenzone.safereen_hub.LAUNCHER_SERVICE"

        fun component(context: Context) = ComponentName(context, LockService::class.java)

        /** Serviço ligado e conectado agora (consulta o sistema, vale entre processos). */
        fun isRunning(context: Context): Boolean {
            val manager = context.getSystemService(Context.ACCESSIBILITY_SERVICE)
                as android.view.accessibility.AccessibilityManager
            val id = component(context).flattenToShortString()
            val full = component(context).flattenToString()
            return manager.getEnabledAccessibilityServiceList(
                android.accessibilityservice.AccessibilityServiceInfo.FEEDBACK_ALL_MASK,
            ).any { it.id == id || it.id == full }
        }

        fun send(context: Context, command: String): Boolean {
            if (!isRunning(context)) return false
            context.sendBroadcast(
                Intent(ACTION).setPackage(context.packageName).putExtra("command", command),
            )
            return true
        }

        fun lock(context: Context): Boolean =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && send(context, "lock")

        /**
         * Se o processo dos gestos morreu, o Android marca o serviço como
         * "travado" e não religa sozinho. Com WRITE_SECURE_SETTINGS dá para
         * desligar e religar o serviço; sem ela, os botões do sistema voltam
         * para ninguém ficar sem navegação.
         */
        private var lastEnsure = 0L

        fun ensure(context: Context) {
            if (BankMode.isOn(context) || !NavGestures.isOn(context) || isRunning(context)) return
            val now = System.currentTimeMillis()
            if (now - lastEnsure < 3_000) return
            lastEnsure = now
            val resolver = context.contentResolver
            val key = Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            val current = Settings.Secure.getString(resolver, key).orEmpty()
            val mine = component(context).flattenToString()
            if (Xiaomi.canWrite(context) && current.split(':').any {
                    it.equals(mine, true) || it.equals(component(context).flattenToShortString(), true)
                }) {
                try {
                    val others = current.split(':').filter {
                        it.isNotBlank() && !it.equals(mine, true) &&
                            !it.equals(component(context).flattenToShortString(), true)
                    }
                    // Desliga e religa com intervalo (seguidos, o sistema ignora).
                    Settings.Secure.putString(resolver, key, others.joinToString(":"))
                    android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                        if (!BankMode.isOn(context)) runCatching {
                            Settings.Secure.putString(resolver, key, (others + mine).joinToString(":"))
                            Settings.Secure.putInt(resolver, Settings.Secure.ACCESSIBILITY_ENABLED, 1)
                        }
                    }, 600)
                    return
                } catch (_: SecurityException) {
                    // Cai para devolver os botões.
                }
            }
            NavGestures.hideSystemButtons(context, false)
        }
    }
}

/**
 * Root (Magisk/KernelSU/APatch). No HyperOS 2/3 o launcher da Xiaomi só faz
 * os gestos quando é a tela inicial padrão; com root + LSPosed, o módulo
 * HyperLauncher (lol.drake.hyperlauncher) libera os gestos para outro
 * launcher. Aqui o app só verifica o ambiente e aplica os comandos.
 */
object Root {
    private const val HYPER_LAUNCHER = "lol.drake.hyperlauncher"
    private val suPaths = listOf(
        "/system/bin/su", "/system/xbin/su", "/sbin/su", "/debug_ramdisk/su",
        "/system/sbin/su", "/vendor/bin/su", "/su/bin/su",
    )

    fun moduleInstalled(context: Context): Boolean = try {
        context.packageManager.getPackageInfo(HYPER_LAUNCHER, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    /** Só olha se existe o binário `su` (não abre o pedido de root). */
    fun suPresent(): Boolean {
        val dirs = (System.getenv("PATH") ?: "").split(':').map { "$it/su" }
        return (suPaths + dirs).any { java.io.File(it).exists() }
    }

    /** Roda comandos como root. Abre o pedido do Magisk na primeira vez. */
    fun run(vararg commands: String, timeoutSeconds: Long = 15): Pair<Int, String> {
        val process = ProcessBuilder("su").redirectErrorStream(true).start()
        process.outputStream.bufferedWriter().use { writer ->
            for (command in commands) writer.write("$command\n")
            writer.write("exit\n")
        }
        val finished = process.waitFor(timeoutSeconds, java.util.concurrent.TimeUnit.SECONDS)
        if (!finished) {
            process.destroy()
            return -1 to "Tempo esgotado esperando o root"
        }
        return process.exitValue() to process.inputStream.bufferedReader().readText().trim()
    }

    fun check(): Map<String, Any> {
        val result = runCatching {
            run(
                "id -u",
                "[ -d /data/adb/lspd ] && echo LSPOSED",
                "pm list packages $HYPER_LAUNCHER",
            )
        }.getOrElse { -1 to (it.message ?: "") }
        val lines = result.second.lines().map { it.trim() }
        return mapOf(
            "granted" to (lines.firstOrNull() == "0"),
            "lsposed" to lines.contains("LSPOSED"),
            "hyperLauncher" to lines.any { it == "package:$HYPER_LAUNCHER" },
            "output" to result.second.take(300),
        )
    }

    /** Dá WRITE_SECURE_SETTINGS ao app, liga os gestos e reinicia o launcher do sistema. */
    fun applyGestures(context: Context): Boolean {
        context.getSharedPreferences("safereen_launcher", Context.MODE_PRIVATE)
            .edit().putBoolean("wantGestures", true).apply()
        val (code, _) = run(
            "pm grant ${context.packageName} android.permission.WRITE_SECURE_SETTINGS",
            "settings put global force_fsg_nav_bar 1",
            "am force-stop com.miui.home",
        )
        return code == 0
    }
}
