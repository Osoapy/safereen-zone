package com.safereenzone.safereen_hub.keyboard

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Canal das configurações do teclado (app e tela aberta pela engrenagem). */
class KeyboardChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "safereen/keyboard")

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPrefs" -> result.success(
                KeyboardPrefs.all(activity) + ("gifsReady" to Giphy.key(activity).isNotEmpty()),
            )
            "setPrefs" -> {
                val values = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                KeyboardPrefs.save(activity, values)
                if (values[KeyboardPrefs.CLIPBOARD] == false) ClipHistory.clear(activity)
                result.success(
                    KeyboardPrefs.all(activity) + ("gifsReady" to Giphy.key(activity).isNotEmpty()),
                )
            }
            "status" -> result.success(
                mapOf(
                    "enabled" to SafereenKeyboard.isEnabled(activity),
                    "selected" to SafereenKeyboard.isSelected(activity),
                    "spellChecker" to SafereenSpellChecker.isSelected(activity),
                ),
            )
            "openSystemSettings" -> {
                activity.startActivity(
                    Intent(Settings.ACTION_INPUT_METHOD_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(true)
            }
            "useSpellChecker" -> result.success(SafereenSpellChecker.select(activity))
            "clearClipboard" -> {
                ClipHistory.clear(activity)
                result.success(true)
            }
            "forgetWords" -> {
                PersonalWords.clear(activity)
                result.success(true)
            }
            "openSpellChecker" -> {
                val opened = runCatching {
                    activity.startActivity(
                        Intent("android.settings.SPELL_CHECKER_SETTINGS")
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                }.isSuccess
                if (!opened) {
                    activity.startActivity(
                        Intent(Settings.ACTION_INPUT_METHOD_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                }
                result.success(true)
            }
            "openGiphy" -> result.success(
                runCatching {
                    activity.startActivity(
                        Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://developers.giphy.com/dashboard/"))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                }.isSuccess,
            )
            "pick" -> {
                (activity.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager)
                    .showInputMethodPicker()
                result.success(true)
            }
            "close" -> {
                activity.finish()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}
