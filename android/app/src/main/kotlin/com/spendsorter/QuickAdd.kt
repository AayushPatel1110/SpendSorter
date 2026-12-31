package com.spendsorter

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.Toast

/** A section button on the island notification: saves without opening anything. */
class SectionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val section = intent.getStringExtra("section") ?: return
        val db = Db(context)
        val txn = db.get(intent.getLongExtra("txn", -1)) ?: return
        if (txn.category == null) {
            db.sort(txn, section, txn.note)
            Toast.makeText(context, Parser.rupees(txn.paise) + " saved to " + section, Toast.LENGTH_SHORT).show()
        }
        Reminder.clearIfDone(context)
    }
}

/** "More": the popup card over whatever is on screen, with every section and the note. */
class QuickAddActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val txn = Db(this).get(intent.getLongExtra("txn", -1)) ?: return finish()
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_PAN)
        val card = Popup.card(Popup.themed(this), txn) {
            Reminder.clearIfDone(this)
            finish()
        }
        card.isClickable = true // So taps inside it do not close the screen.
        setContentView(FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#66000000"))
            setOnClickListener { finish() }
            addView(card, FrameLayout.LayoutParams(-1, -2, Gravity.TOP))
        })
    }
}
