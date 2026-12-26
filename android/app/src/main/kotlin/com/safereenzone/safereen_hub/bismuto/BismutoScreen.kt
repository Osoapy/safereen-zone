package com.safereenzone.safereen_hub.bismuto

import android.content.Context
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.projection.MediaProjection
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.util.DisplayMetrics
import android.util.Log
import android.view.Display

/**
 * Transmite a tela em H.264. Cada quadro vai para a página, que o entrega à
 * chamada: o WebView não sabe capturar a tela sozinho.
 */
class BismutoScreen(
    context: Context,
    private val projection: MediaProjection,
    /** Fora da thread da tela. O codec é o nome que o navegador entende. */
    private val onFrame: (key: Boolean, time: Long, codec: String, data: ByteArray) -> Unit,
    private val onStop: () -> Unit,
) {
    private val displays = context.getSystemService(DisplayManager::class.java)
    private val thread = HandlerThread("bismuto-tela").apply { start() }
    private val handler = Handler(thread.looper)
    private var codec: MediaCodec? = null
    private var display: VirtualDisplay? = null
    private var size = 0 to 0
    private var header = ByteArray(0)
    private var name = ""
    private var stopped = false

    private val rotation = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(id: Int) = Unit
        override fun onDisplayRemoved(id: Int) = Unit
        override fun onDisplayChanged(id: Int) {
            if (id == Display.DEFAULT_DISPLAY) screenSize().let { resize(it.first, it.second) }
        }
    }

    private val ended = object : MediaProjection.Callback() {
        /** Parou pelo Android (barra de status ou tela bloqueada). */
        override fun onStop() {
            stop()
            onStop.invoke()
        }

        /** Android 14+: também quando a pessoa mostra só um app. */
        override fun onCapturedContentResize(width: Int, height: Int) = resize(width, height)
    }

    private fun screenSize(): Pair<Int, Int> {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        displays.getDisplay(Display.DEFAULT_DISPLAY).getRealMetrics(metrics)
        return metrics.widthPixels to metrics.heightPixels
    }

    fun start() = handler.post {
        try {
            projection.registerCallback(ended, handler)
            size = screenSize().let { fit(it.first, it.second) }
            val surface = open()
            display = projection.createVirtualDisplay(
                "Bismuto", size.first, size.second, DisplayMetrics.DENSITY_DEFAULT,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, surface, null, handler,
            )
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                displays.registerDisplayListener(rotation, handler)
            }
        } catch (error: Exception) {
            Log.w("Bismuto", "Tela: ${error.message}")
            stop()
            onStop.invoke()
        }
    }

    private fun open(): android.view.Surface {
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, size.first, size.second).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, 4_000_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, 30)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 5)
            // Tela parada não gera quadros: repete, para quem entrou agora ver.
            setLong(MediaFormat.KEY_REPEAT_PREVIOUS_FRAME_AFTER, 200_000)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                setFloat(MediaFormat.KEY_MAX_FPS_TO_ENCODER, 30f)
                setInteger(MediaFormat.KEY_MAX_B_FRAMES, 0)
            }
        }
        val next = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        codec = next
        next.setCallback(Output(), handler)
        next.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        val surface = next.createInputSurface()
        next.start()
        return surface
    }

    private inner class Output : MediaCodec.Callback() {
        override fun onInputBufferAvailable(codec: MediaCodec, index: Int) = Unit
        override fun onOutputFormatChanged(codec: MediaCodec, format: MediaFormat) = Unit

        override fun onOutputBufferAvailable(codec: MediaCodec, index: Int, info: MediaCodec.BufferInfo) {
            if (codec !== this@BismutoScreen.codec) return // de antes de girar
            try {
                val buffer = codec.getOutputBuffer(index) ?: return
                buffer.position(info.offset).limit(info.offset + info.size)
                val data = ByteArray(info.size).also(buffer::get)
                codec.releaseOutputBuffer(index, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) {
                    header = data
                    name = codecName(data) ?: name
                    return
                }
                if (data.isEmpty() || name.isEmpty()) return
                val key = info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME != 0
                onFrame(key, info.presentationTimeUs, name, if (key) header + data else data)
            } catch (error: IllegalStateException) {
                Log.w("Bismuto", "Quadro da tela: ${error.message}")
            }
        }

        override fun onError(codec: MediaCodec, error: MediaCodec.CodecException) {
            if (codec !== this@BismutoScreen.codec) return
            Log.w("Bismuto", "Codificador: ${error.diagnosticInfo}")
            stop()
            onStop.invoke()
        }
    }

    /** Girou: um codificador novo na mesma captura. O Android 14 só deixa criar uma. */
    private fun resize(width: Int, height: Int) {
        val next = fit(width, height)
        val shown = display ?: return
        if (stopped || next == size) return
        size = next
        val old = codec
        try {
            val surface = open()
            shown.resize(next.first, next.second, DisplayMetrics.DENSITY_DEFAULT)
            shown.surface = surface
            old?.stop()
            old?.release()
        } catch (error: Exception) {
            Log.w("Bismuto", "Girar a tela: ${error.message}")
            stop()
            onStop.invoke()
        }
    }

    /** A página perdeu quadros e precisa de um completo. */
    fun key() = handler.post {
        runCatching { codec?.setParameters(Bundle().apply { putInt(MediaCodec.PARAMETER_KEY_REQUEST_SYNC_FRAME, 0) }) }
    }

    fun stop() {
        handler.post {
            if (stopped) return@post
            stopped = true
            displays.unregisterDisplayListener(rotation)
            projection.unregisterCallback(ended)
            runCatching { display?.release() }
            runCatching { codec?.stop() }
            runCatching { codec?.release() }
            codec = null
            runCatching { projection.stop() }
            thread.quitSafely()
        }
    }

    companion object {
        private const val LONGEST = 1280

        /** Cabe em 1280 de lado, em múltiplos de 16, como os codificadores pedem. */
        fun fit(width: Int, height: Int): Pair<Int, Int> {
            val scale = minOf(1.0, LONGEST.toDouble() / maxOf(width, height, 1))
            fun side(value: Int) = (Math.round(value * scale / 16).toInt() * 16).coerceAtLeast(16)
            return side(width) to side(height)
        }

        /** "avc1.PPCCLL", lido do SPS (o bloco de tipo 7). */
        fun codecName(config: ByteArray): String? {
            for (i in 0 until config.size - 6) {
                val start = config[i].toInt() == 0 && config[i + 1].toInt() == 0 && config[i + 2].toInt() == 1
                if (start && config[i + 3].toInt() and 0x1f == 7) {
                    return "avc1." + (4..6).joinToString("") { "%02X".format(config[i + it].toInt() and 0xff) }
                }
            }
            return null
        }
    }
}
