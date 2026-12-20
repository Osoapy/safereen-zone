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

    fun isXiaomi(): Boolean =
        listOf(Build.MANUFACTURER, Build.BRAND).any { it.lowercase() in setOf("xiaomi", "redmi", "poco") }

    fun info(context: Context): Map<String, Any?> = mapOf(
        "xiaomi" to isXiaomi(),
        "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
        "sdk" to Build.VERSION.SDK_INT,
        "osVersion" to (property("ro.mi.os.version.name") ?: property("ro.miui.ui.version.name")),
        "gesturesForced" to (Settings.Global.getInt(context.contentResolver, KEY, 0) == 1),
        "canWriteSecure" to (context.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) == PackageManager.PERMISSION_GRANTED),
        "package" to context.packageName,
    )

    fun setForced(context: Context, enabled: Boolean): Boolean = try {
        Settings.Global.putInt(context.contentResolver, KEY, if (enabled) 1 else 0)
    } catch (_: SecurityException) {
        false
    }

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
class LockService : AccessibilityService() {
    override fun onServiceConnected() {
        instance = this
    }

    override fun onUnbind(intent: Intent?): Boolean {
        instance = null
        return super.onUnbind(intent)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onInterrupt() = Unit

    companion object {
        @Volatile
        var instance: LockService? = null

        fun lock(): Boolean =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
                instance?.performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN) == true
    }
}
