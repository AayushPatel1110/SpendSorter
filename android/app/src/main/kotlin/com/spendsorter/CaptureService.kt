package com.spendsorter

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/** Watches Google Pay, Paytm and HDFC mail notifications. Other apps' notifications are ignored. */
class CaptureService : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName == "com.google.android.gm") return onMail(sbn.notification)
        val app = PayApp.apps[sbn.packageName] ?: return
        val n = sbn.notification
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        fun text(key: String) = n.extras.getCharSequence(key)?.toString().orEmpty()

        val alert = PayApp.parse(text(Notification.EXTRA_TITLE), text(Notification.EXTRA_TEXT)) ?: return
        val time = n.`when`.takeIf { it > 0 } ?: sbn.postTime
        // A popup appears only when no bank SMS has recorded this payment yet.
        val txn = Db(this).confirm(app, alert, time) ?: return
        Popup.show(this, txn)
    }

    /** An HDFC alert arrived in the Gmail app. */
    private fun onMail(n: Notification) {
        if (Account.email(this) == null) return
        val all = listOf(Notification.EXTRA_TITLE, Notification.EXTRA_TEXT, Notification.EXTRA_BIG_TEXT)
            .joinToString(" ") { n.extras.getCharSequence(it)?.toString().orEmpty() }
        if (!all.contains("HDFC", ignoreCase = true)) return
        // The preview is cut short, so the app reads the mail itself.
        Fetcher.request(this)
    }
}
