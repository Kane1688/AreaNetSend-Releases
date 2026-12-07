package com.localsend.kuikly.system

/** Dynamic permission scope, never a persisted grant or a substitute for provider checks. */
internal fun androidMediaAccess(api: Int, legacy: Boolean, images: Boolean, videos: Boolean, selected: Boolean): String = when {
    api < 33 -> if (legacy) "full" else "denied"
    images && videos -> "full"
    images || videos || api >= 34 && selected -> "limited"
    else -> "denied"
}

/** Opaque catalog IDs cannot supply arbitrary file paths or content-provider authorities. */
internal data class AndroidMediaKey(val type: String, val id: Long) {
    companion object {
        fun parse(value: String): AndroidMediaKey? {
            val match = Regex("^(image|video):([1-9][0-9]{0,18})$").matchEntire(value) ?: return null
            return AndroidMediaKey(match.groupValues[1], match.groupValues[2].toLongOrNull() ?: return null)
        }
    }
}
