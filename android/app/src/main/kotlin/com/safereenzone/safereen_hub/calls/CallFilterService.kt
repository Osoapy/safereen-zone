package com.safereenzone.safereen_hub.calls

import android.net.Uri
import android.os.Build
import android.telecom.Call
import android.telecom.CallScreeningService
import android.telecom.Connection

/** Decide, antes de tocar, se a chamada recebida passa. */
class CallFilterService : CallScreeningService() {
    override fun onScreenCall(details: Call.Details) {
        // Na dúvida (ou com erro), a chamada toca.
        val response = runCatching { screen(details) }.getOrNull() ?: CallResponse.Builder().build()
        respondToCall(details, response)
    }

    private fun screen(details: Call.Details): CallResponse? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            details.callDirection != Call.Details.DIRECTION_INCOMING
        ) {
            return null
        }
        val config = CallStore.config(this)
        if (!config.enabled) return null
        val number = details.handle?.takeIf { it.scheme == "tel" }?.schemeSpecificPart?.let(Uri::decode)
        val failed = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            details.callerNumberVerificationStatus == Connection.VERIFICATION_STATUS_FAILED
        val now = System.currentTimeMillis()
        val last = number?.let { CallStore.lastUnknownBlock(this, it) }
        val reason = CallRules.reason(config, number, failed, last, now)
        CallStore.record(this, number.orEmpty(), reason, now)
        if (reason == null) return null
        val response = CallResponse.Builder()
        if (config.silence && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            response.setSilenceCall(true)
        } else {
            // Continua no registro de chamadas do celular, sem notificação.
            response.setDisallowCall(true).setRejectCall(true).setSkipNotification(true)
        }
        return response.build()
    }
}
