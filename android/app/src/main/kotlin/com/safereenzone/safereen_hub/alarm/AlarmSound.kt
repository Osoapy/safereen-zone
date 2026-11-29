package com.safereenzone.safereen_hub.alarm

import android.content.Context
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import com.safereenzone.safereen_hub.R
import java.io.File

/**
 * Qual som o alarme toca, em ordem de prioridade:
 *  1. arquivo escolhido pelo usuário (copiado para dentro do app);
 *  2. conta mestre: a música do repositório (raw/safereen_alarm_v2);
 *  3. demais contas: raw/alarm_default (faixa NCS), se existir no build;
 *  4. som de alarme padrão do Android.
 */
object AlarmSound {
    private const val PREFS = "safereen_alarm_sound"
    private const val KEY_MASTER = "master"
    private const val KEY_CUSTOM_NAME = "custom_name"
    private const val CUSTOM_FILE = "alarm_custom_sound"
    const val MAX_BYTES = 30 * 1024 * 1024

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun customFile(context: Context) = File(context.filesDir, CUSTOM_FILE)

    fun setMaster(context: Context, master: Boolean) {
        prefs(context).edit().putBoolean(KEY_MASTER, master).apply()
    }

    fun customName(context: Context): String? =
        prefs(context).getString(KEY_CUSTOM_NAME, null)
            ?.takeIf { customFile(context).exists() }

    /** Salva o arquivo escolhido; lança se não for um áudio que o Android toca. */
    fun setCustom(context: Context, bytes: ByteArray, name: String) {
        require(bytes.size <= MAX_BYTES) { "Arquivo grande demais (máx. 30 MB)" }
        val temp = File(context.filesDir, "$CUSTOM_FILE.tmp")
        temp.writeBytes(bytes)
        val player = MediaPlayer()
        try {
            player.setDataSource(temp.absolutePath)
            player.prepare()
        } catch (error: Exception) {
            temp.delete()
            throw IllegalArgumentException("Esse arquivo não é um áudio suportado")
        } finally {
            player.release()
        }
        val target = customFile(context)
        target.delete()
        check(temp.renameTo(target)) { "Não foi possível salvar o arquivo" }
        prefs(context).edit().putString(KEY_CUSTOM_NAME, name).apply()
    }

    fun clearCustom(context: Context) {
        customFile(context).delete()
        prefs(context).edit().remove(KEY_CUSTOM_NAME).apply()
    }

    /** Lista de candidatos, do preferido ao último recurso. */
    fun candidates(context: Context): List<Uri> {
        val list = mutableListOf<Uri>()
        val custom = customFile(context)
        if (custom.exists()) list += Uri.fromFile(custom)
        if (prefs(context).getBoolean(KEY_MASTER, false)) {
            list += rawUri(context, R.raw.safereen_alarm_v2)
        } else {
            @Suppress("DiscouragedApi")
            val ncs = context.resources.getIdentifier("alarm_default", "raw", context.packageName)
            if (ncs != 0) list += rawUri(context, ncs)
        }
        RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_ALARM)?.let { list += it }
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)?.let { list += it }
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)?.let { list += it }
        return list
    }

    private fun rawUri(context: Context, id: Int): Uri =
        Uri.parse("android.resource://${context.packageName}/$id")
}
