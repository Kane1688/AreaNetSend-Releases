package com.localsend.kuikly.system

import android.content.Intent

/** Buffers system share intents until the shared page subscribes to native events. */
object LocalSendShareIntents {
    private val pending = ArrayDeque<Intent>()
    private var listener: ((Intent) -> Unit)? = null

    @Synchronized fun receive(intent: Intent?) {
        if (intent == null || intent.action !in setOf(Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE)) return
        val copy = Intent(intent)
        val current = listener
        if (current != null) current(copy) else { if (pending.size >= 16) pending.removeFirst(); pending.addLast(copy) }
    }

    @Synchronized fun attach(next: (Intent) -> Unit) {
        listener = next
        while (pending.isNotEmpty()) next(pending.removeFirst())
    }

    @Synchronized fun detach() { listener = null }
}
