package com.safereenzone.safereen_hub

import android.os.Looper
import com.safereenzone.safereen_hub.alarm.AlarmBus
import com.safereenzone.safereen_hub.alarm.AlarmChannel
import com.safereenzone.safereen_hub.alarm.AlarmRingingService
import com.safereenzone.safereen_hub.alarm.AlarmActivity
import com.safereenzone.safereen_hub.keyboard.KeyboardChannel
import com.safereenzone.safereen_hub.launcher.BankMode
import com.safereenzone.safereen_hub.launcher.LauncherChannel
import com.safereenzone.safereen_hub.launcher.LockService
import com.safereenzone.safereen_hub.update.UpdateChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        UpdateChannel(this, messenger)
        AlarmChannel(this, messenger)
        launcher = LauncherChannel(this, messenger)
        keyboard = KeyboardChannel(this, messenger)
    }

    private var keyboard: KeyboardChannel? = null

    private var launcher: LauncherChannel? = null

    override fun onDestroy() {
        launcher?.dispose()
        launcher = null
        keyboard?.dispose()
        keyboard = null
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        LockService.ensure(this)
        // Só com a tela livre: o serviço da notificação tem poucos segundos para
        // subir, e a abertura do app pode ocupar mais que isso.
        Looper.myQueue().addIdleHandler {
            BankMode.refresh(applicationContext)
            false
        }
        AlarmBus.appVisible = true
        // Abriu o app com um alarme tocando: mostra a tela do alarme.
        AlarmRingingService.current?.let { (id, title) ->
            startActivity(AlarmActivity.intent(this, id, title))
        }
    }

    override fun onPause() {
        AlarmBus.appVisible = false
        super.onPause()
    }
}
