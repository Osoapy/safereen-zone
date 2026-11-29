package com.safereenzone.safereen_hub

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.content.ContextCompat
import com.safereenzone.safereen_hub.alarm.AlarmBus
import com.safereenzone.safereen_hub.alarm.AlarmChannel
import com.safereenzone.safereen_hub.alarm.AlarmFallback
import com.safereenzone.safereen_hub.alarm.AlarmReceiver
import com.safereenzone.safereen_hub.alarm.AlarmRingingService
import com.safereenzone.safereen_hub.update.UpdateChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var alarmChannel: AlarmChannel? = null
    private var pendingFallback: Pair<Int, String>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        UpdateChannel(this, messenger)
        alarmChannel = AlarmChannel(this, messenger) { showOverLockScreen(false) }
        AlarmBus.listener = alarmChannel
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleAlarmIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleAlarmIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        AlarmBus.listener = alarmChannel
        // Veio da notificação de plano B: agora em primeiro plano, o serviço pode iniciar.
        pendingFallback?.let { (id, title) ->
            pendingFallback = null
            try {
                ContextCompat.startForegroundService(
                    this,
                    Intent(this, AlarmRingingService::class.java)
                        .setAction(AlarmRingingService.ACTION_RING)
                        .putExtra(AlarmReceiver.EXTRA_ID, id)
                        .putExtra(AlarmReceiver.EXTRA_TITLE, title),
                )
                AlarmFallback.cancel(this)
            } catch (_: IllegalStateException) {
                // Mantém a notificação insistente tocando.
            }
            return
        }
        // Abriu o app com um alarme tocando: mostra a tela do alarme.
        AlarmRingingService.current?.let { (id, title) -> alarmChannel?.onRinging(id, title) }
    }

    override fun onDestroy() {
        if (AlarmBus.listener === alarmChannel) AlarmBus.listener = null
        super.onDestroy()
    }

    private fun handleAlarmIntent(intent: Intent?) {
        if (intent?.action != AlarmRingingService.ACTION_SHOW_ALARM) return
        if (intent.getBooleanExtra(AlarmReceiver.EXTRA_FALLBACK, false) &&
            AlarmRingingService.current == null
        ) {
            pendingFallback = intent.getIntExtra(AlarmReceiver.EXTRA_ID, 0) to
                (intent.getStringExtra(AlarmReceiver.EXTRA_TITLE) ?: "Alarme")
            // Evita repetir ao recriar a Activity (rotação etc.).
            intent.removeExtra(AlarmReceiver.EXTRA_FALLBACK)
        }
        if (AlarmRingingService.current != null || pendingFallback != null) {
            showOverLockScreen(true)
        }
    }

    /** Liga a tela e aparece sobre a tela de bloqueio só enquanto o alarme toca. */
    private fun showOverLockScreen(show: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(show)
            setTurnScreenOn(show)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (show) window.addFlags(flags) else window.clearFlags(flags)
        }
        if (show) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }
}
