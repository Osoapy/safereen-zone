package com.safereenzone.safereen_hub.alarm

import android.content.Context
import android.content.SharedPreferences
import android.os.UserManager
import java.io.File

/**
 * Armazenamento "protegido pelo dispositivo": diferente do normal, pode ser
 * lido depois de reiniciar o celular e ANTES do primeiro desbloqueio. Sem
 * isso, um reinício de madrugada deixava os alarmes mudos até desbloquear.
 */
object AlarmStorage {
    private fun device(context: Context): Context = context.createDeviceProtectedStorageContext()

    private fun unlocked(context: Context): Boolean =
        context.getSystemService(UserManager::class.java)?.isUserUnlocked ?: true

    @Synchronized
    fun prefs(context: Context, name: String): SharedPreferences {
        val device = device(context)
        // Versões antigas gravavam no armazenamento normal. Só age na primeira
        // vez: depois de movido, o arquivo de origem não existe mais.
        if (!context.isDeviceProtectedStorage && unlocked(context)) {
            device.moveSharedPreferencesFrom(context, name)
        }
        return device.getSharedPreferences(name, Context.MODE_PRIVATE)
    }

    @Synchronized
    fun file(context: Context, name: String): File {
        val target = File(device(context).filesDir, name)
        if (context.isDeviceProtectedStorage || !unlocked(context)) return target
        val old = File(context.filesDir, name)
        if (old.exists()) {
            // Cópia, porque os dois armazenamentos têm criptografias diferentes.
            if (!target.exists()) {
                val temp = File(target.path + ".tmp")
                runCatching { old.copyTo(temp, overwrite = true) }
                    .onFailure {
                        temp.delete()
                        return old
                    }
                if (!temp.renameTo(target)) return old
            }
            old.delete()
        }
        return target
    }
}
