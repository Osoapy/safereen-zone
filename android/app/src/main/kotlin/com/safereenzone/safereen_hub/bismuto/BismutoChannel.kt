package com.safereenzone.safereen_hub.bismuto

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Abre o Bismuto e conta ao Flutter quando a pessoa pede para trocar o endereço. */
class BismutoChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "safereen/bismuto")
    private val change = {
        // O Bismuto tem uma tarefa própria: traz o Safereen de volta.
        activity.startActivity(
            Intent(activity, activity.javaClass)
                .addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        channel.invokeMethod("changeAddress", null)
    }

    init {
        channel.setMethodCallHandler(this)
        BismutoActivity.onChangeAddress = change
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "open") return result.notImplemented()
        try {
            activity.startActivity(
                Intent(activity, BismutoActivity::class.java)
                    .putExtra(BismutoActivity.EXTRA_HOME, call.argument<String>("home"))
                    .putExtra(BismutoActivity.EXTRA_PATH, call.argument<String>("path"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            result.success(null)
        } catch (error: Exception) {
            result.error("bismuto_error", error.message, null)
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        if (BismutoActivity.onChangeAddress === change) BismutoActivity.onChangeAddress = null
    }
}
