package at.leonhorner.justanothergymapp.core.model

/**
 * The link to a reference video of a variant. Only web addresses are kept, so that a link from an
 * imported file cannot open another app, dial a number or point to a file.
 */
object ReferenceVideoLink {
    /**
     * The link for [text], or `null` when [text] is empty or no web address. An address without a
     * scheme, such as "example.com/video", gets "https://".
     */
    fun url(text: String?): String? {
        val trimmed = text?.trim().orEmpty()
        if (trimmed.isEmpty() || trimmed.any { it.isWhitespace() }) return null
        for (scheme in listOf("https://", "http://")) {
            if (trimmed.startsWith(scheme, ignoreCase = true)) {
                // The scheme is written in lower case, because Android only opens such a link.
                val link = scheme + trimmed.substring(scheme.length)
                return link.takeIf { host(it) != null }
            }
        }
        // Another scheme, or text such as "tel:123" that only becomes an address by adding one.
        if ("://" in trimmed) return null
        val link = "https://$trimmed"
        val host = host(link) ?: return null
        if ('@' in authority(link)) return null
        return link.takeIf { '.' in host || host == "localhost" }
    }

    /** Whether [text] can be saved as a link: it is empty or a web address. */
    fun isValid(text: String): Boolean = text.isBlank() || url(text) != null

    /** The host of a web address, for showing where a link leads. */
    fun host(link: String): String? {
        val hostAndPort = authority(link).substringAfterLast('@')
        val host =
            if (hostAndPort.startsWith("[")) {
                hostAndPort.substringBefore(']') + "]"
            } else {
                hostAndPort.substringBefore(':')
            }
        return host.takeIf { it.isNotEmpty() }
    }

    private fun authority(link: String): String =
        link
            .substringAfter("://", missingDelimiterValue = "")
            .substringBefore('/')
            .substringBefore('?')
            .substringBefore('#')
}
