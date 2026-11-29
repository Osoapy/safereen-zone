package com.safereenzone.safereen_hub

import com.safereenzone.safereen_hub.update.UpdateChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        UpdateChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }
}
