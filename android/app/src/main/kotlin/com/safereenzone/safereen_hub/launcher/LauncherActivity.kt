package com.safereenzone.safereen_hub.launcher

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.database.ContentObserver
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine

/**
 * Tela inicial (launcher). Roda o ponto de entrada Dart `launcherMain`, com
 * fundo transparente para o papel de parede do sistema aparecer por trás.
 * Só vira opção de "tela inicial" quando o alias HomeAlias é ativado.
 */
class LauncherActivity : FlutterActivity() {
    private var channel: LauncherChannel? = null
    private var keyboard: com.safereenzone.safereen_hub.keyboard.KeyboardChannel? = null

    private val packages = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            IconLoader.clear()
            channel?.emit("appsChanged")
        }
    }

    // Xiaomi: se o sistema desligar os gestos, religa (quando o usuário pediu).
    private val gestures = object : ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) {
            Handler(Looper.getMainLooper()).postDelayed({ Xiaomi.enforce(this@LauncherActivity) }, 400)
        }
    }

    override fun getDartEntrypointFunctionName(): String = "launcherMain"

    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        @Suppress("DEPRECATION")
        window.statusBarColor = Color.TRANSPARENT
        @Suppress("DEPRECATION")
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addAction(Intent.ACTION_PACKAGE_REMOVED)
            addAction(Intent.ACTION_PACKAGE_CHANGED)
            addAction(Intent.ACTION_PACKAGE_REPLACED)
            addDataScheme("package")
        }
        ContextCompat.registerReceiver(this, packages, filter, ContextCompat.RECEIVER_EXPORTED)
        contentResolver.registerContentObserver(Xiaomi.uri(), false, gestures)
        Xiaomi.enforce(this)
    }

    override fun onResume() {
        super.onResume()
        Xiaomi.enforce(this)
        LockService.ensure(this)
        BankMode.refresh(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = LauncherChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        keyboard = com.safereenzone.safereen_hub.keyboard.KeyboardChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Botão/gesto de início com o launcher já aberto: volta ao começo.
        if (intent.hasCategory(Intent.CATEGORY_HOME)) channel?.emit("home")
    }

    override fun onDestroy() {
        runCatching { unregisterReceiver(packages) }
        contentResolver.unregisterContentObserver(gestures)
        channel?.dispose()
        keyboard?.dispose()
        keyboard = null
        channel = null
        super.onDestroy()
    }
}
