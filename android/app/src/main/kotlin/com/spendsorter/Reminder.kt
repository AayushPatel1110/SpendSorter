package com.spendsorter

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

private const val DELAY = 10 * 60 * 1000L
private const val RECENT = 2 * 24 * 60 * 60 * 1000L
private const val NOTICE = -2

/** Reminds you once about a payment whose details were not added. It stays saved either way. */
object Reminder {
    /** Checks this payment again a little later. No timer runs in the app meanwhile. */
    fun later(context: Context, txn: Txn) {
        Island.next(context, txn)
        if (!txn.debit || txn.category != null) return
        val check = PendingIntent.getBroadcast(
            context, txn.id.toInt(),
            Intent(context, ReminderReceiver::class.java).putExtra("txn", txn.id),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        context.getSystemService(AlarmManager::class.java)
            .set(AlarmManager.RTC_WAKEUP, System.currentTimeMillis() + DELAY, check)
    }

    private fun waiting(context: Context): List<Txn> {
        val since = System.currentTimeMillis() - RECENT
        return Db(context).all().filter { it.debit && it.category == null && it.time >= since }
    }

    /** Takes the reminder away once nothing is waiting. */
    fun clearIfDone(context: Context) {
        Island.clearIfDone(context)
        if (waiting(context).isEmpty()) context.getSystemService(NotificationManager::class.java).cancel(NOTICE)
    }

    /** One notification for everything still waiting, so reminders do not pile up. */
    fun show(context: Context, id: Long) {
        val txn = Db(context).get(id) ?: return
        if (txn.category != null) return
        val all = waiting(context).ifEmpty { listOf(txn) }
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel("remind", "Missing details", NotificationManager.IMPORTANCE_DEFAULT)
        )
        val open = Intent(context, MainActivity::class.java)
        if (all.size == 1) open.putExtra("txn", all[0].id)
        manager.notify(NOTICE, Notification.Builder(context, "remind")
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(
                if (all.size == 1) "You forgot to add details for " + Parser.rupees(all[0].paise)
                else "${all.size} payments are waiting for details"
            )
            .setContentText(
                if (all.size == 1) "Paid to ${all[0].payee ?: "unknown"}. It is saved. Tap to add its section."
                else Parser.rupees(all.sumOf { it.paise }) + " is saved without a section. Tap to add it."
            )
            .setContentIntent(PendingIntent.getActivity(
                context, NOTICE, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            ))
            .setAutoCancel(true)
            .build())
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) =
        Reminder.show(context, intent.getLongExtra("txn", -1))
}
