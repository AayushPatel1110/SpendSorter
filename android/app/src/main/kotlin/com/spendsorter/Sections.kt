package com.spendsorter

import android.content.Context

/** The spending labels: the built-in ones you kept and any you add. "Other" stays last. */
object Sections {
    private fun prefs(context: Context) = context.getSharedPreferences("sections", Context.MODE_PRIVATE)

    private fun read(context: Context, key: String): List<String> =
        prefs(context).getString(key, "").orEmpty().split("\n").filter { it.isNotEmpty() }

    private fun write(context: Context, key: String, names: List<String>) =
        prefs(context).edit().putString(key, names.joinToString("\n")).apply()

    fun custom(context: Context): List<String> = read(context, "list")

    /** Built-in labels you removed. */
    fun hidden(context: Context): List<String> = read(context, "hidden")

    fun all(context: Context): List<String> {
        val gone = hidden(context).toSet()
        return CATEGORIES.filter { it != "Other" && it !in gone } + custom(context) +
            listOf("Other").filter { it !in gone }
    }

    fun icon(context: Context, name: String): String = prefs(context).getString("icon:$name", null) ?: "🏷️"

    fun icons(context: Context): Map<String, String> = custom(context).associateWith { icon(context, it) } +
        prefs(context).all.filterKeys { it.startsWith("icon:") }.map { it.key.removePrefix("icon:") to it.value.toString() }

    /**
     * The name as saved, or null if it is empty, already used, or there are too many for the popup.
     * The name of a removed built-in label brings that label back.
     */
    fun add(context: Context, name: String, icon: String): String? {
        val clean = name.replace(Regex("\\s+"), " ").trim().take(14).dropLastWhile { it.isHighSurrogate() }.trim()
        hidden(context).firstOrNull { it.equals(clean, true) }?.let {
            restore(context, it)
            return it
        }
        val taken = CATEGORIES + custom(context) + INCOME + listOf("All", "Unsorted", "Received")
        val mine = custom(context)
        if (clean.isEmpty() || clean.startsWith("_") || mine.size >= 9 || taken.any { it.equals(clean, true) }) return null
        write(context, "list", mine + clean)
        prefs(context).edit().putString("icon:$clean", icon).apply()
        return clean
    }

    /** Payments already saved under it keep the name. One label always stays. */
    fun remove(context: Context, name: String) {
        if (all(context).size <= 1) return
        if (name in CATEGORIES) write(context, "hidden", (hidden(context) + name).distinct())
        else write(context, "list", custom(context) - name)
    }

    fun restore(context: Context, name: String) = write(context, "hidden", hidden(context) - name)

    fun clear(context: Context) = prefs(context).edit().clear().apply()
}
