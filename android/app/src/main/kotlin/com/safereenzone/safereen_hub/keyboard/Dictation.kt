package com.safereenzone.safereen_hub.keyboard

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer

/**
 * Ditado pelo reconhecedor de voz do próprio celular. Continua ouvindo a cada
 * pausa, até a pessoa parar ou ficar em silêncio.
 */
class Dictation(private val context: Context, private val listener: Listener) {
    interface Listener {
        fun onSpeechPartial(text: String)
        fun onSpeechFinal(text: String)
        fun onSpeechLevel(level: Float)

        /** Terminou; [error] diz o motivo quando não foi escolha da pessoa. */
        fun onSpeechEnd(error: String?)
    }

    private var recognizer: SpeechRecognizer? = null
    private var language = "pt"
    private var stopping = false
    private var partial = ""

    val active get() = recognizer != null

    fun start(language: String) {
        cancel()
        this.language = language
        stopping = false
        recognizer = SpeechRecognizer.createSpeechRecognizer(context).also {
            it.setRecognitionListener(Callback())
        }
        listen()
    }

    /** Para de ouvir e espera o texto do que já foi dito. */
    fun stop() {
        if (stopping) return cancelWith(null)
        stopping = true
        recognizer?.stopListening()
    }

    fun cancel() {
        recognizer?.setRecognitionListener(null)
        recognizer?.destroy()
        recognizer = null
        partial = ""
    }

    private fun listen() {
        partial = ""
        val tag = when (language) {
            "en" -> "en-US"
            "es" -> "es-ES"
            else -> "pt-BR"
        }
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, tag)
            .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // Pede o texto já com vírgulas, pontos e maiúsculas.
            intent.putExtra(
                RecognizerIntent.EXTRA_ENABLE_FORMATTING,
                RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY,
            )
        }
        recognizer?.startListening(intent)
    }

    private fun cancelWith(error: String?) {
        cancel()
        listener.onSpeechEnd(error)
    }

    private fun textOf(results: Bundle?) =
        results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty()

    private inner class Callback : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) = Unit
        override fun onBeginningOfSpeech() = Unit
        override fun onBufferReceived(buffer: ByteArray?) = Unit
        override fun onEndOfSpeech() = Unit
        override fun onEvent(eventType: Int, params: Bundle?) = Unit

        override fun onRmsChanged(rmsdB: Float) = listener.onSpeechLevel((rmsdB / 10f).coerceIn(0f, 1f))

        override fun onPartialResults(partialResults: Bundle?) {
            val text = textOf(partialResults)
            if (text.isEmpty()) return
            partial = text
            listener.onSpeechPartial(text)
        }

        override fun onResults(results: Bundle?) {
            val text = textOf(results).ifEmpty { partial }
            if (text.isNotEmpty()) listener.onSpeechFinal(text)
            if (stopping) cancelWith(null) else listen()
        }

        override fun onError(error: Int) {
            // Alguns reconhecedores terminam em erro depois de já ter entendido.
            if (partial.isNotEmpty()) listener.onSpeechFinal(partial)
            cancelWith(
                if (stopping) null else when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> null
                    SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT ->
                        "O ditado precisa de internet neste celular"
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "Permita o microfone para ditar"
                    SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "O microfone está em uso por outro app"
                    ERROR_LANGUAGE_NOT_SUPPORTED, ERROR_LANGUAGE_UNAVAILABLE ->
                        "O reconhecedor do celular não tem este idioma"
                    else -> "O ditado parou. Tente de novo"
                },
            )
        }
    }

    companion object {
        // Constantes de SpeechRecognizer que só existem do Android 12 em diante.
        private const val ERROR_LANGUAGE_NOT_SUPPORTED = 12
        private const val ERROR_LANGUAGE_UNAVAILABLE = 13

        fun isAvailable(context: Context) = SpeechRecognizer.isRecognitionAvailable(context)
    }
}
