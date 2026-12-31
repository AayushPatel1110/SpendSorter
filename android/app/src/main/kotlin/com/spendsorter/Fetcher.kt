package com.spendsorter

import android.content.Context
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Reads recent HDFC mail in the background when Gmail announces a new alert. */
object Fetcher {
    private val worker = Executors.newSingleThreadScheduledExecutor()
    private var waiting = false

    @Synchronized
    fun request(context: Context) {
        if (waiting) return
        waiting = true
        val app = context.applicationContext
        // Once soon, and once more in case the mail was not ready.
        worker.schedule({ read(app) }, 3, TimeUnit.SECONDS)
        worker.schedule({
            synchronized(this) { waiting = false }
            read(app)
        }, 60, TimeUnit.SECONDS)
    }

    private fun read(context: Context) {
        val added = try { Mail.recent(context, 2) } catch (e: Exception) { return }
        added.forEach { Handler(Looper.getMainLooper()).post { Popup.show(context, it) } }
    }
}
