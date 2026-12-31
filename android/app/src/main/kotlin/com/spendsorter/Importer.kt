package com.spendsorter

import android.content.Context
import android.provider.Telephony

/** Reads past bank SMS from the inbox. Nothing leaves the phone and no popups are shown. */
object Importer {
    /** Returns how many new payments were saved. */
    fun run(context: Context, since: Long, until: Long = Long.MAX_VALUE): Int {
        val db = Db(context)
        val columns = arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE)
        val inbox = context.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI, columns,
            "${Telephony.Sms.DATE} >= ? AND ${Telephony.Sms.DATE} < ?",
            arrayOf(since.toString(), until.toString()), "${Telephony.Sms.DATE} ASC",
        ) ?: return 0
        return inbox.use { sms ->
            db.batch {
                var added = 0
                while (sms.moveToNext()) {
                    val bank = Bank.name(sms.getString(0).orEmpty()) ?: continue
                    val found = Parser.parse(sms.getString(1).orEmpty()) ?: continue
                    val alert = found.copy(account = Bank.label(bank, found.account))
                    val time = sms.getLong(2)
                    if (alert.reference == null && db.similar(alert, time)) continue
                    if (db.add(alert, time) != null) added++
                }
                added
            }
        }
    }
}
