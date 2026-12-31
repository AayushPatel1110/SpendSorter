package com.spendsorter

import android.content.Context

/** The spending sections: the built-in ones and any you add. "Other" stays last. */
object Sections {
    private fun prefs(context: Context) = context.getSharedPreferences("sections", Context.MODE_PRIVATE)

    fun custom(context: Context): List<String> =
        prefs(context).getString("list", "").orEmpty().split("\n").filter { it.isNotEmpty() }

    fun all(context: Context): List<String> = CATEGORIES - "Other" + custom(context) + "Other"

    /** False if the name is empty, already used, or there are too many for the popup. */
    fun add(context: Context, name: String): Boolean {
        val clean = name.replace(Regex("\\s+"), " ").trim().take(14).trim()
        val taken = all(context) + INCOME + listOf("All", "Unsorted", "Received")
        val mine = custom(context)
        if (clean.isEmpty() || mine.size >= 9 || taken.any { it.equals(clean, true) }) return false
        save(context, mine + clean)
        return true
    }

    /** Payments already saved under it keep the name. */
    fun remove(context: Context, name: String) = save(context, custom(context) - name)

    fun clear(context: Context) = prefs(context).edit().clear().apply()

    private fun save(context: Context, names: List<String>) =
        prefs(context).edit().putString("list", names.joinToString("\n")).apply()
}
