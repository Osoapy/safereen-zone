package com.safereenzone.safereen_hub.bismuto

/** Compara endereços como o navegador: esquema, nome e porta. */
object BismutoOrigin {
    private val local = setOf("localhost", "127.0.0.1")

    /** Fora do próprio aparelho, só com https. */
    fun allowed(scheme: String?, host: String?): Boolean =
        !host.isNullOrBlank() && (scheme == "https" || (scheme == "http" && host in local))

    /** Porta ausente vale -1, como em android.net.Uri. */
    fun of(scheme: String?, host: String?, port: Int): String? {
        val kind = scheme?.lowercase() ?: return null
        val name = host?.lowercase()?.ifBlank { null } ?: return null
        val standard = (kind == "https" && port == 443) || (kind == "http" && port == 80)
        return if (port < 0 || standard) "$kind://$name" else "$kind://$name:$port"
    }
}
