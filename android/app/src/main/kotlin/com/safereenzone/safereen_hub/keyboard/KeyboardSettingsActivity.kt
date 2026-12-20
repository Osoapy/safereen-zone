package com.safereenzone.safereen_hub.keyboard

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/** Configurações do teclado, abertas pela engrenagem (sem Firebase). */
class KeyboardSettingsActivity : FlutterActivity() {
    private var channel: KeyboardChannel? = null

    override fun getDartEntrypointFunctionName(): String = "keyboardSettingsMain"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = KeyboardChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onDestroy() {
        channel?.dispose()
        channel = null
        super.onDestroy()
    }
}
