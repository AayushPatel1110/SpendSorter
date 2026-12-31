package com.spendsorter

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/** Runs only when an SMS arrives. Only bank senders are read. */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        // A long SMS arrives in parts.
        Telephony.Sms.Intents.getMessagesFromIntent(intent)
            .groupBy { it.originatingAddress.orEmpty() }
            .forEach { (sender, parts) ->
                val bank = Bank.name(sender) ?: return@forEach
                val alert = Parser.parse(parts.joinToString("") { it.messageBody.orEmpty() }) ?: return@forEach
                val app = context.applicationContext
                val txn = Db(app).add(
                    alert.copy(account = Bank.label(bank, alert.account)),
                    parts.first().timestampMillis,
                ) ?: return@forEach
                Popup.show(app, txn)
            }
    }
}
