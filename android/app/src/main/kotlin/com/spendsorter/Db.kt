package com.spendsorter

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

data class Txn(
    val id: Long, val paise: Long, val debit: Boolean, val payee: String?,
    val payeeKey: String?, val category: String?, val note: String, val time: Long, val account: String?,
    val source: String?, // "sms", "app" (no bank SMS yet) or "manual"
    val app: String?,    // payment app whose notification matched
    val sms: Boolean,    // a bank SMS reported it
    val mail: Boolean,   // a bank email reported it
    val reference: String?, // the bank's transaction number, if a message had one
)

// A bank SMS and an app notification for one payment arrive within this time.
private const val WINDOW = 15 * 60 * 1000L
private val LOCK = Any() // SMS and email can arrive on different threads.

class Db(private val context: Context) : SQLiteOpenHelper(context.applicationContext, "spend.db", null, 4) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE txn(id INTEGER PRIMARY KEY, uniq TEXT UNIQUE, paise INTEGER, debit INTEGER, payee TEXT, payee_key TEXT, category TEXT, note TEXT, time INTEGER, account TEXT, source TEXT, app TEXT, sms INTEGER DEFAULT 0, mail INTEGER DEFAULT 0)")
        db.execSQL("CREATE TABLE payee(payee_key TEXT PRIMARY KEY, category TEXT)")
    }

    override fun onUpgrade(db: SQLiteDatabase, old: Int, new: Int) {
        if (old < 2) db.execSQL("ALTER TABLE txn ADD COLUMN account TEXT")
        if (old < 3) {
            db.execSQL("ALTER TABLE txn ADD COLUMN source TEXT")
            db.execSQL("ALTER TABLE txn ADD COLUMN app TEXT")
        }
        if (old < 4) {
            db.execSQL("ALTER TABLE txn ADD COLUMN sms INTEGER DEFAULT 0")
            db.execSQL("ALTER TABLE txn ADD COLUMN mail INTEGER DEFAULT 0")
            // Until now every bank entry came from an SMS.
            db.execSQL("UPDATE txn SET sms=1 WHERE source='sms'")
        }
    }

    /**
     * Saves a payment once, however many sources report it. [channel] is "sms" or "mail".
     * Returns null if it was already known.
     */
    fun add(alert: Alert, time: Long, source: String = "sms", channel: String = "sms"): Txn? = synchronized(LOCK) {
        // A transfer between your own accounts has one reference for both sides.
        val uniq = alert.reference?.let { if (alert.debit) it else "$it+" }
            ?: "${alert.paise}|${alert.debit}|${alert.payeeKey}|$time|${alert.account}"
        val known = query("uniq=?", uniq).firstOrNull()
        if (known != null) {
            if (source == "sms") mark(channel, known.id)
            return null
        }

        // Saved earlier without its reference, which is now understood: not a new payment.
        if (source == "sms" && alert.reference != null) {
            val before = query(
                "$channel=1 AND uniq LIKE '%|%' AND paise=${alert.paise} AND debit=${if (alert.debit) 1 else 0} " +
                    "AND ABS(time-$time)<600000",
            ).firstOrNull { it.account == alert.account }
            if (before != null) {
                writableDatabase.update("txn", ContentValues().apply { put("uniq", uniq) }, "id=?", arrayOf(before.id.toString()))
                return null
            }
        }

        if (source == "sms") {
            // The other bank source may have saved it, with one of the two lacking a reference.
            val twin = twin(channel, alert, time)
            if (twin != null) {
                mark(channel, twin)
                if (alert.reference != null) {
                    writableDatabase.update("txn", ContentValues().apply { put("uniq", uniq) }, "id=?", arrayOf(twin.toString()))
                }
                return null
            }
            // The app notification may have arrived first: complete that entry.
            val early = nearest("source='app'", alert, time)
            if (early != null) {
                writableDatabase.update("txn", ContentValues().apply {
                    put("uniq", uniq)
                    put("account", alert.account)
                    put("source", "sms")
                    put(channel, 1)
                }, "id=?", arrayOf(early.id.toString()))
                return null
            }
        }
        val saved = insert(uniq, alert, time, source, null) ?: return null
        if (source != "sms") return saved
        mark(channel, saved.id)
        return get(saved.id)
    }

    private fun mark(channel: String, id: Long) {
        writableDatabase.update("txn", ContentValues().apply { put(channel, 1) }, "id=?", arrayOf(id.toString()))
    }

    private fun twin(channel: String, alert: Alert, time: Long): Long? {
        val other = if (channel == "sms") "mail" else "sms"
        readableDatabase.rawQuery(
            "SELECT id,uniq,account FROM txn WHERE source='sms' AND $channel=0 AND $other=1 " +
                "AND paise=${alert.paise} AND debit=${if (alert.debit) 1 else 0} " +
                "AND time BETWEEN ${time - WINDOW} AND ${time + WINDOW} ORDER BY ABS(time-$time)",
            null,
        ).use { c ->
            while (c.moveToNext()) if (samePayment(c.getString(1), c.getString(2), alert)) return c.getLong(0)
        }
        return null
    }

    /** Marks the matching bank entry as confirmed. Returns a new entry only if there is none. */
    fun confirm(app: String, alert: Alert, time: Long): Txn? = synchronized(LOCK) {
        val uniq = "$app|${alert.paise}|${alert.debit}|${alert.payeeKey}|$time"
        if (query("uniq=?", uniq).isNotEmpty()) return null
        val match = nearest("source='sms' AND app IS NULL", alert, time)
        if (match != null) {
            writableDatabase.update("txn", ContentValues().apply {
                put("app", app)
                if (match.payee == null) put("payee", alert.payee)
            }, "id=?", arrayOf(match.id.toString()))
            return null
        }
        // Apps repeat notifications. The same one again soon after is not a new payment.
        val repeat = nearest("app='$app'", alert, time)
        if (repeat != null && repeat.payee == alert.payee && Math.abs(repeat.time - time) < 60_000) return null
        return insert(uniq, alert.copy(account = app), time, "app", app)
    }

    private fun nearest(extra: String, alert: Alert, time: Long): Txn? = query(
        "$extra AND paise=${alert.paise} AND debit=${if (alert.debit) 1 else 0} " +
            "AND time BETWEEN ${time - WINDOW} AND ${time + WINDOW}",
    ).minByOrNull { Math.abs(it.time - time) }

    private fun insert(uniq: String, alert: Alert, time: Long, source: String, app: String?): Txn? {
        val id = writableDatabase.insertWithOnConflict("txn", null, ContentValues().apply {
            put("uniq", uniq)
            put("paise", alert.paise)
            put("debit", if (alert.debit) 1 else 0)
            put("payee", alert.payee)
            put("payee_key", alert.payeeKey)
            putNull("category") // Only you choose a section.
            put("note", "")
            put("time", time)
            put("account", alert.account)
            put("source", source)
            put("app", app)
        }, SQLiteDatabase.CONFLICT_IGNORE)
        return if (id == -1L) null else get(id)
    }

    /** For messages without a reference: is this payment already saved from the same SMS? */
    fun similar(alert: Alert, time: Long): Boolean = readableDatabase.rawQuery(
        "SELECT 1 FROM txn WHERE paise=${alert.paise} AND debit=${if (alert.debit) 1 else 0} " +
            "AND sms=1 AND IFNULL(account,'')=? AND ABS(time-$time)<120000",
        arrayOf(alert.account.orEmpty()),
    ).use { it.moveToFirst() }

    /** Runs many saves as one, which is much faster. */
    fun <T> batch(work: () -> T): T {
        writableDatabase.beginTransaction()
        try {
            val result = work()
            writableDatabase.setTransactionSuccessful()
            return result
        } finally {
            writableDatabase.endTransaction()
        }
    }

    private fun remembered(key: String?): String? {
        if (key == null) return null
        readableDatabase.rawQuery("SELECT category FROM payee WHERE payee_key=?", arrayOf(key)).use {
            return if (it.moveToFirst()) it.getString(0) else null
        }
    }

    /** The section chosen last time for this payee. Only offered, never saved by itself. */
    fun suggest(txn: Txn): String? =
        if (!txn.debit) null
        else Sections.all(context).let { kept ->
            remembered(txn.payeeKey)?.takeIf { it in kept } ?: Parser.guess(txn.payee)?.takeIf { it in kept }
        }

    /** Sets or clears the section. [others] also sorts this payee's waiting payments. */
    fun sort(txn: Txn, category: String?, note: String, others: Boolean = false) {
        writableDatabase.update("txn", ContentValues().apply {
            put("category", category)
            put("note", note)
        }, "id=?", arrayOf(txn.id.toString()))
        if (txn.payeeKey == null || !txn.debit || category == null) return
        writableDatabase.replace("payee", null, ContentValues().apply {
            put("payee_key", txn.payeeKey)
            put("category", category)
        })
        if (others) {
            writableDatabase.update("txn", ContentValues().apply { put("category", category) },
                "payee_key=? AND category IS NULL AND debit=1", arrayOf(txn.payeeKey))
        }
    }

    fun setNote(id: Long, note: String) {
        writableDatabase.update("txn", ContentValues().apply { put("note", note) }, "id=?", arrayOf(id.toString()))
    }

    fun delete(id: Long) { writableDatabase.delete("txn", "id=?", arrayOf(id.toString())) }

    /** Erases every payment and every remembered payee. */
    fun reset() {
        writableDatabase.delete("txn", null, null)
        writableDatabase.delete("payee", null, null)
    }

    fun get(id: Long): Txn? = query("id=?", id.toString()).firstOrNull()

    fun all(): List<Txn> = query("1")

    private fun query(where: String, vararg args: String): List<Txn> {
        readableDatabase.rawQuery(
            "SELECT id,paise,debit,payee,payee_key,category,note,time,account,source,app,sms,mail,uniq FROM txn WHERE $where ORDER BY time DESC",
            args,
        ).use { c ->
            val out = mutableListOf<Txn>()
            while (c.moveToNext()) out += Txn(
                c.getLong(0), c.getLong(1), c.getInt(2) == 1, c.getString(3),
                c.getString(4), c.getString(5), c.getString(6) ?: "", c.getLong(7), c.getString(8),
                c.getString(9), c.getString(10), c.getInt(11) == 1, c.getInt(12) == 1,
                c.getString(13)?.takeIf { '|' !in it }?.removeSuffix("+"),
            )
            return out
        }
    }
}
