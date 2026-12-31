package com.spendsorter

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle

private const val ISLAND = -3
private const val LIFE = 60 * 60 * 1000L

/**
 * The latest payment that still needs details, as an Android Live Update. Phones that support it
 * show it beside the camera; others show an ordinary silent notification.
 */
object Island {
    private fun prefs(context: Context) = context.getSharedPreferences("island", Context.MODE_PRIVATE)
    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)

    /** A new payment replaces the one shown, and takes its place only if it needs details. */
    fun next(context: Context, txn: Txn) {
        manager(context).cancel(ISLAND)
        if (!txn.debit || txn.category != null) return
        prefs(context).edit().putLong("txn", txn.id).apply()
        manager(context).createNotificationChannel(
            NotificationChannel("awaiting", "Awaiting details", NotificationManager.IMPORTANCE_LOW)
        )
        val open = PendingIntent.getActivity(
            context, ISLAND,
            Intent(context, MainActivity::class.java).putExtra("txn", txn.id),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notice = Notification.Builder(context, "awaiting")
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(Parser.rupees(txn.paise) + " to add")
            .setContentText("Paid to ${txn.payee ?: "unknown"}. Tap to add details.")
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            // The system removes it after an hour, so no timer runs in the app.
            .setTimeoutAfter(LIFE)
            // Asks Android to promote it to a Live Update.
            .addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        // Android shows three buttons: your two most used sections, then everything else.
        usual(context, txn).forEachIndexed { index, section ->
            notice.addAction(button(section, PendingIntent.getBroadcast(
                context, 10 + index,
                Intent(context, SectionReceiver::class.java).putExtra("txn", txn.id).putExtra("section", section),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )))
        }
        notice.addAction(button("More", PendingIntent.getActivity(
            context, 20,
            Intent(context, QuickAddActivity::class.java).putExtra("txn", txn.id)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )))
        if (Build.VERSION.SDK_INT >= 36) notice.setShortCriticalText(Parser.rupees(txn.paise))
        manager(context).notify(ISLAND, notice.build())
    }

    private fun button(label: String, action: PendingIntent) =
        Notification.Action.Builder(null as Icon?, label, action).build()

    private fun usual(context: Context, txn: Txn): List<String> {
        val counts = Db(context).all().filter { it.debit }.groupingBy { it.category }.eachCount()
        // Food and Cafe until there is history.
        val suggested = Db(context).suggest(txn)
        return Sections.all(context).sortedByDescending { if (it == suggested) Int.MAX_VALUE else counts[it] ?: 0 }.take(2)
    }

    /** Removes it once its payment has a section or is deleted. */
    fun clearIfDone(context: Context) {
        val txn = Db(context).get(prefs(context).getLong("txn", -1))
        if (txn == null || txn.category != null) manager(context).cancel(ISLAND)
    }
}
