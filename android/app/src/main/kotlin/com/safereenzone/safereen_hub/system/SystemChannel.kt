package com.safereenzone.safereen_hub.system

import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.view.WindowManager
import com.safereenzone.safereen_hub.widget.WidgetStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Desbloqueio, compartilhar, links, widgets e por onde o app foi aberto. */
class SystemChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "safereen/system")
    private var launch: Map<String, String?>? = null
    private var unlocking: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
        readLaunch(activity.intent)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "canAuthenticate" -> result.success(
                    activity.getSystemService(KeyguardManager::class.java).isDeviceSecure,
                )
                "authenticate" -> authenticate(call.argument<String>("reason") ?: "Desbloquear", result)
                "hideFromRecents" -> {
                    hideFromRecents(call.argument<Boolean>("hide") ?: false)
                    result.success(null)
                }
                "share" -> {
                    val send = Intent(Intent.ACTION_SEND)
                        .setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                    call.argument<String>("title")?.takeIf { it.isNotBlank() }
                        ?.let { send.putExtra(Intent.EXTRA_SUBJECT, it) }
                    activity.startActivity(Intent.createChooser(send, null))
                    result.success(null)
                }
                "openLink" -> {
                    activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url")!!)))
                    result.success(null)
                }
                "takeLaunch" -> {
                    result.success(launch)
                    launch = null
                }
                "widgetData" -> {
                    WidgetStore.setData(activity, call.argument<String>("data")!!)
                    result.success(null)
                }
                "widgetQueue" -> result.success(WidgetStore.queue(activity))
                "widgetQueueDone" -> {
                    WidgetStore.dropQueue(activity, call.argument<Int>("count")!!)
                    result.success(null)
                }
                "widgetClear" -> {
                    WidgetStore.clear(activity)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("system_error", error.message, null)
        }
    }

    /** Nova abertura com o app já aberto. */
    fun onNewIntent(intent: Intent) {
        if (readLaunch(intent)) channel.invokeMethod("launch", null)
    }

    private fun readLaunch(intent: Intent?): Boolean {
        // Reaberto pelos recentes: o pedido antigo já foi atendido.
        if (intent == null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        launch = when {
            intent.action == Intent.ACTION_SEND -> {
                val text = listOfNotNull(
                    intent.getStringExtra(Intent.EXTRA_SUBJECT),
                    intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString(),
                ).filter { it.isNotBlank() }.distinct().joinToString("\n")
                if (text.isEmpty()) return false
                mapOf("target" to "new_note", "text" to text)
            }
            intent.hasExtra(EXTRA_TARGET) -> mapOf(
                "target" to intent.getStringExtra(EXTRA_TARGET),
                "id" to intent.getStringExtra(EXTRA_ID),
            )
            else -> return false
        }
        // A tela pode ser recriada com o mesmo intent.
        activity.intent = Intent(Intent.ACTION_MAIN)
        return true
    }

    private fun authenticate(reason: String, result: MethodChannel.Result) {
        if (unlocking != null) return result.success(false)
        unlocking = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            BiometricPrompt.Builder(activity)
                .setTitle(reason)
                .setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL,
                )
                .build()
                .authenticate(
                    CancellationSignal(),
                    activity.mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) =
                            finishUnlock(true)

                        override fun onAuthenticationError(code: Int, message: CharSequence?) = finishUnlock(false)
                    },
                )
            return
        }
        @Suppress("DEPRECATION")
        val intent = activity.getSystemService(KeyguardManager::class.java)
            .createConfirmDeviceCredentialIntent(reason, null)
        if (intent == null) return finishUnlock(false)
        @Suppress("DEPRECATION")
        activity.startActivityForResult(intent, REQUEST_UNLOCK)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_UNLOCK) return false
        finishUnlock(resultCode == Activity.RESULT_OK)
        return true
    }

    private fun finishUnlock(ok: Boolean) {
        unlocking?.success(ok)
        unlocking = null
    }

    private fun hideFromRecents(hide: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.setRecentsScreenshotEnabled(!hide)
        } else if (hide) {
            activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val EXTRA_TARGET = "safereen_target"
        const val EXTRA_ID = "safereen_id"
        private const val REQUEST_UNLOCK = 7_410
    }
}
