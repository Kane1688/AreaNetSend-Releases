package com.localsend.kuikly.system

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.util.Locale

internal data class AndroidDeviceNames(val productName: String, val model: String)

/** Optional vendor display metadata; never reads identifiers or changes saved product settings. */
internal class AndroidDeviceNameResolver(
    private val startProcess: () -> Process = {
        ProcessBuilder("/system/bin/getprop", "ro.product.marketname").start()
    },
    private val nanoTime: () -> Long = System::nanoTime,
    private val pause: (Long) -> Unit = Thread::sleep,
) {
    private var attempted = false
    private var marketingName: String? = null

    @Synchronized
    fun resolve(manufacturer: String, brand: String, model: String): AndroidDeviceNames {
        val supported = listOf(manufacturer, brand).any {
            it.trim().lowercase(Locale.ROOT) in setOf("xiaomi", "redmi", "poco")
        }
        if (supported && !attempted) {
            attempted = true
            marketingName = readMarketingName()
        }
        val name = marketingName.takeIf { supported }
        return if (name != null) AndroidDeviceNames(name, name)
        else AndroidDeviceNames(model, "$manufacturer $model")
    }

    private fun readMarketingName(): String? {
        var process: Process? = null
        try {
            if (Thread.currentThread().isInterrupted) throw InterruptedException()
            val began = nanoTime()
            process = startProcess()
            val output = ByteArrayOutputStream()
            val stdout = process.inputStream
            while (true) {
                if (Thread.currentThread().isInterrupted) throw InterruptedException()
                if (nanoTime() - began >= TIMEOUT_NANOS) return null
                if (!collectAvailable(stdout, output)) return null
                val exit = try { process.exitValue() } catch (_: IllegalThreadStateException) { null }
                if (exit != null) {
                    if (exit != 0 || !collectAvailable(stdout, output)) return null
                    return validName(output.toByteArray())
                }
                // Process.waitFor(timeout, unit) requires API 26; this also supports API 21.
                pause(5)
            }
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            return null
        } catch (_: Exception) {
            return null
        } finally {
            // Keep stderr separate: an access-denied diagnostic must never become a device name.
            runCatching { process?.destroy() }
            runCatching { process?.inputStream?.close() }
            runCatching { process?.errorStream?.close() }
            runCatching { process?.outputStream?.close() }
        }
    }

    /** Read only currently available bytes, so inherited pipes cannot prolong the deadline. */
    private fun collectAvailable(input: InputStream, output: ByteArrayOutputStream): Boolean {
        val buffer = ByteArray(MAX_OUTPUT_BYTES + 1)
        while (true) {
            val available = input.available()
            if (available <= 0) return true
            val remaining = MAX_OUTPUT_BYTES + 1 - output.size()
            if (remaining <= 0) return false
            val count = input.read(buffer, 0, minOf(available, remaining))
            if (count <= 0) return true
            output.write(buffer, 0, count)
            if (output.size() > MAX_OUTPUT_BYTES) return false
        }
    }

    private fun validName(bytes: ByteArray): String? {
        val decoded = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString()
        // getprop terminates its one value with a newline; other control characters are invalid.
        val line = decoded.removeSuffix("\n")
        if (line.any { it.isISOControl() || it == '\u2028' || it == '\u2029' }) return null
        return line.trim().takeIf { it.isNotEmpty() && it.lowercase(Locale.ROOT) !in setOf("null", "unknown") }
    }

    companion object {
        private const val TIMEOUT_NANOS = 250000000L
        private const val MAX_OUTPUT_BYTES = 256
        /** Resolve at most once per app process, even if its Kuikly host is recreated. */
        val instance = AndroidDeviceNameResolver()
    }
}
