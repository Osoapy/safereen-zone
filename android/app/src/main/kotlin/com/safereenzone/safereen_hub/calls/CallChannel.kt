package com.safereenzone.safereen_hub.calls

import android.app.Activity
import android.app.role.RoleManager
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class CallChannel(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "safereen/calls").also { it.setMethodCallHandler(this) }

    private fun roles(): RoleManager? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        if (!activity.packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)) return null
        return activity.getSystemService(RoleManager::class.java)
            ?.takeIf { it.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "state" -> {
                    val roles = roles()
                    result.success(
                        mapOf(
                            "available" to (roles != null),
                            "granted" to (
                                Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                                    roles?.isRoleHeld(RoleManager.ROLE_CALL_SCREENING) == true
                                ),
                            "config" to CallStore.configJson(activity),
                            "history" to CallStore.historyJson(activity),
                        ),
                    )
                }
                // A resposta aparece quando o app volta para a frente.
                "requestRole" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        roles()?.let {
                            @Suppress("DEPRECATION")
                            activity.startActivityForResult(
                                it.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING),
                                REQUEST_ROLE,
                            )
                        }
                    }
                    result.success(null)
                }
                "setConfig" -> {
                    CallStore.setConfig(activity, call.argument<String>("config")!!)
                    result.success(null)
                }
                "clearHistory" -> {
                    CallStore.clearHistory(activity)
                    result.success(null)
                }
                "clear" -> {
                    CallStore.clear(activity)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("calls_error", error.message, null)
        }
    }

    fun dispose() = channel.setMethodCallHandler(null)

    private companion object {
        const val REQUEST_ROLE = 7_411
    }
}
