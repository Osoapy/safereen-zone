package com.safereenzone.safereen_hub

import android.content.Intent
import android.os.Looper
import com.safereenzone.safereen_hub.alarm.AlarmBus
import com.safereenzone.safereen_hub.alarm.AlarmChannel
import com.safereenzone.safereen_hub.alarm.AlarmRingingService
import com.safereenzone.safereen_hub.alarm.AlarmActivity
import com.safereenzone.safereen_hub.bismuto.BismutoChannel
import com.safereenzone.safereen_hub.keyboard.KeyboardChannel
import com.safereenzone.safereen_hub.launcher.BankMode
import com.safereenzone.safereen_hub.launcher.LauncherChannel
import com.safereenzone.safereen_hub.launcher.LockService
import com.safereenzone.safereen_hub.calls.CallChannel
import com.safereenzone.safereen_hub.system.SystemChannel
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
        system = SystemChannel(this, messenger)
        calls = CallChannel(this, messenger)
        bismuto = BismutoChannel(this, messenger)
    }

    private var system: SystemChannel? = null
    private var calls: CallChannel? = null
    private var bismuto: BismutoChannel? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        system?.onNewIntent(intent)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (system?.onActivityResult(requestCode, resultCode) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    private var keyboard: KeyboardChannel? = null

    private var launcher: LauncherChannel? = null

    override fun onDestroy() {
        launcher?.dispose()
        launcher = null
        keyboard?.dispose()
        keyboard = null
        bismuto?.dispose()
        bismuto = null
        system?.dispose()
        system = null
        calls?.dispose()
        calls = null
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
        AlarmRingingService.current?.let {
            startActivity(AlarmActivity.intent(this, it))
        }
    }

    override fun onPause() {
        AlarmBus.appVisible = false
        super.onPause()
    }
}
