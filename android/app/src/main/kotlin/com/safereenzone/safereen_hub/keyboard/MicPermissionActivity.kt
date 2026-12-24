package com.safereenzone.safereen_hub.keyboard

import android.Manifest
import android.app.Activity
import android.os.Bundle

/** Um teclado não pode pedir permissão: esta tela invisível pede por ele. */
class MicPermissionActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 1)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) = finish()
}
