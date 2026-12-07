package com.localsend.kuikly.system

import java.io.File
import java.io.IOException

/** Ownership lasts until shared accepts a prepared result; only this task's copies may roll back. */
internal class AndroidMediaPreparation {
    private val lock = Any()
    private val copies = mutableListOf<File>()
    private var running = true
    @Volatile private var cancelled = false

    fun own(file: File) = synchronized(lock) { copies.add(file); Unit }
    fun checkActive() {
        if (cancelled || Thread.currentThread().isInterrupted) throw IOException("media_cancelled")
    }
    fun complete(): Boolean = synchronized(lock) {
        running = false
        if (cancelled) rollback()
        !cancelled
    }
    fun fail() = synchronized(lock) { running = false; cancelled = true; rollback() }
    fun cancel() = synchronized(lock) { cancelled = true; if (!running) rollback() }
    fun commit(): Boolean = synchronized(lock) {
        if (running || cancelled) false else { copies.clear(); true }
    }
    private fun rollback() { copies.forEach { runCatching { it.delete() } }; copies.clear() }
}
