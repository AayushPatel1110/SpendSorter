package com.spendsorter

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.PixelFormat
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewConfiguration
import kotlin.math.abs
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.widget.FrameLayout
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast

object Popup {
    private var current: View? = null

    fun title(txn: Txn) =
        Parser.rupees(txn.paise) + (if (txn.debit) " paid to " else " received from ") + (txn.payee ?: "unknown")

    private val ICONS = mapOf(
        "Food" to "🍔", "Cafe" to "☕", "Friend" to "🤝", "Drinks" to "🍹", "Petrol" to "⛽", "Grocery" to "🛒",
        "Salary" to "💼", "Refund" to "↩️", "Other" to "📦",
    )

    private fun round(context: Context, color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = radius * context.resources.displayMetrics.density
    }

    /** The light or dark choice made in the app, or else the phone's. */
    private fun dark(context: Context): Boolean =
        when (context.getSharedPreferences("ui", Context.MODE_PRIVATE).getString("mode", "system")) {
            "dark" -> true
            "light" -> false
            else -> context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
                Configuration.UI_MODE_NIGHT_YES
        }

    fun themed(context: Context): Context = android.view.ContextThemeWrapper(
        context,
        if (dark(context)) android.R.style.Theme_Material else android.R.style.Theme_Material_Light,
    )

    /** The floating sorting card. */
    fun card(context: Context, txn: Txn, done: () -> Unit): View {
        fun dp(value: Int) = (value * context.resources.displayMetrics.density).toInt()
        val night = dark(context)
        val ink = Color.parseColor(if (night) "#F1F5F9" else "#111827")
        val grey = Color.parseColor(if (night) "#9CA3AF" else "#6B7280")
        val soft = Color.parseColor(if (night) "#1AFFFFFF" else "#0F334155")
        val glass = Color.parseColor(if (night) "#F5172126" else "#F5FBFDFD")
        val picked = Color.parseColor(if (night) "#115E59" else "#CCFBF1")
        fun label(value: String, size: Float, color: Int) = TextView(context).apply {
            text = value
            textSize = size
            setTextColor(color)
        }

        val box = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(18), dp(20), dp(10))
            background = round(context, glass, 32).apply {
                setStroke(dp(1), Color.parseColor(if (night) "#33FFFFFF" else "#FFFFFFFF"))
            }
            elevation = dp(8).toFloat()
        }
        box.addView(label(
            (if (txn.debit) "Debit" else "Credit") + (txn.account?.let { "  ·  ${Bank.shown(it)}" } ?: ""), 13f, grey))
        box.addView(label(
            (if (txn.debit) "−" else "+") + Parser.rupees(txn.paise), 34f,
            if (txn.debit) ink else Color.parseColor("#059669"),
        ).apply { typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL) })
        box.addView(label(txn.payee ?: "Unknown", 16f, ink))

        val note = EditText(context).apply {
            hint = "Add a note"
            textSize = 14f
            setText(txn.note)
            setTextColor(ink)
            setHintTextColor(grey)
            setSingleLine()
            background = round(context, soft, 12)
            setPadding(dp(14), dp(10), dp(14), dp(10))
        }
        val suggestion = txn.category ?: Db(context).suggest(txn)
        if (txn.category == null && suggestion != null) {
            box.addView(label("Last time: $suggestion. Tap a section to save.", 13f, grey))
        }
        val choices = if (txn.debit) Sections.all(context) else INCOME
        choices.chunked(if (txn.debit) 3 else 4).forEachIndexed { index, row ->
            val line = LinearLayout(context)
            row.forEach { name ->
                line.addView(label((ICONS[name] ?: Sections.icon(context, name)) + "\n" + name, 13f, ink).apply {
                    gravity = Gravity.CENTER
                    setPadding(0, dp(10), 0, dp(10))
                    background = round(context, if (name == suggestion) picked else soft, 20)
                    setOnClickListener {
                        Db(context).sort(txn, name, note.text.toString())
                        Reminder.clearIfDone(context)
                        done()
                    }
                }, LinearLayout.LayoutParams(0, -2, 1f).apply { setMargins(dp(4), dp(4), dp(4), dp(4)) })
            }
            // Keeps a short last row the same width as the others.
            repeat((if (txn.debit) 3 else 4) - row.size) {
                line.addView(View(context), LinearLayout.LayoutParams(0, 1, 1f).apply { setMargins(dp(4), 0, dp(4), 0) })
            }
            box.addView(line, LinearLayout.LayoutParams(-1, -2).apply { if (index == 0) topMargin = dp(12) })
        }
        box.addView(note, LinearLayout.LayoutParams(-1, -2).apply { setMargins(dp(4), dp(8), dp(4), 0) })
        box.addView(label("Save note", 14f, Color.WHITE).apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(12), 0, dp(12))
            background = round(context, Color.parseColor("#0F766E"), 16)
            setOnClickListener {
                Db(context).setNote(txn.id, note.text.toString())
                Toast.makeText(context, "Note saved", Toast.LENGTH_SHORT).show()
                done()
            }
        }, LinearLayout.LayoutParams(-1, -2).apply { setMargins(dp(4), dp(8), dp(4), 0) })
        // Some phones do not raise the keyboard over an overlay unless asked.
        note.setOnClickListener {
            note.requestFocus()
            context.getSystemService(InputMethodManager::class.java).showSoftInput(note, 0)
        }
        box.addView(label("Later", 14f, grey).apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(12), 0, dp(10))
            setOnClickListener { done() }
        })
        return SwipeAway(context, box, done).apply {
            setPadding(dp(12), dp(36), dp(12), dp(12))
            addView(box)
        }
    }

    fun show(context: Context, txn: Txn) {
        Reminder.later(context, txn)
        if (txn.category != null) {
            Toast.makeText(context, "${title(txn)}: saved to ${txn.category}", Toast.LENGTH_LONG).show()
            return
        }
        val locked = context.getSystemService(KeyguardManager::class.java).isKeyguardLocked
        // One popup at a time; extra payments stay in Unsorted and get a notification.
        if (locked || current != null || !Settings.canDrawOverlays(context)) return notify(context, txn)

        val windows = context.getSystemService(WindowManager::class.java)
        val view = card(themed(context), txn) {
            current?.let { windows.removeView(it) }
            current = null
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP
            softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_PAN
        }
        windows.addView(view, params)
        current = view
    }

    private fun notify(context: Context, txn: Txn) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel("sort", "Payments to sort", NotificationManager.IMPORTANCE_DEFAULT)
        )
        val open = PendingIntent.getActivity(
            context, txn.id.toInt(),
            Intent(context, MainActivity::class.java).putExtra("txn", txn.id),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        manager.notify(txn.id.toInt(), Notification.Builder(context, "sort")
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(title(txn))
            .setContentText("Tap to choose a section")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build())
    }
}

/** Lets the card be flicked off to the left or right, which does the same as "Later". */
private class SwipeAway(context: Context, private val card: View, private val done: () -> Unit) :
    FrameLayout(context) {
    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var startX = 0f
    private var startY = 0f

    // Buttons keep their taps: the drag is taken over only once it is clearly sideways.
    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            startX = event.rawX
            startY = event.rawY
        }
        val dx = abs(event.rawX - startX)
        return event.actionMasked == MotionEvent.ACTION_MOVE && dx > slop && dx > abs(event.rawY - startY)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val dx = event.rawX - startX
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                startX = event.rawX
                startY = event.rawY
            }
            MotionEvent.ACTION_MOVE -> {
                card.translationX = dx
                card.alpha = 1 - (abs(dx) / width).coerceAtMost(0.7f)
            }
            MotionEvent.ACTION_UP ->
                if (abs(dx) > width / 4) {
                    card.animate().translationX(if (dx > 0) width.toFloat() else -width.toFloat())
                        .alpha(0f).setDuration(150).withEndAction { done() }
                } else {
                    reset()
                }
            MotionEvent.ACTION_CANCEL -> reset()
        }
        return true
    }

    private fun reset() {
        card.animate().translationX(0f).alpha(1f).setDuration(150)
    }
}
