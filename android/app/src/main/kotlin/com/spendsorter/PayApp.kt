package com.spendsorter

/** Reads payment notifications from Google Pay and Paytm. Ads, rewards and requests do not match. */
object PayApp {
    val apps = mapOf(
        "com.google.android.apps.nbu.paisa.user" to "Google Pay",
        "net.one97.paytm" to "Paytm",
    )

    private const val MONEY = """(?:₹|Rs\.?|INR)\s?([0-9][0-9,]*(?:\.[0-9]{1,2})?)"""
    private const val NAME = """([^₹]{1,60}?)"""
    private fun rx(pattern: String) = Regex(pattern, RegexOption.IGNORE_CASE)

    // Each pattern must match from the start, so promotional sentences do not count.
    private val received = listOf(
        rx("""^$NAME (?:has )?(?:paid|sent) you $MONEY""") to (2 to 1),
        rx("""^(?:you(?:'ve| have)? )?received $MONEY from $NAME(?: in | on |[.!]|$)""") to (1 to 2),
        rx("""^$MONEY received from $NAME(?: in | on |[.!]|$)""") to (1 to 2),
    )
    private val sent = listOf(
        rx("""^(?:you )?(?:paid|sent) $MONEY to $NAME(?: from | using | on |[.!]|$)""") to (1 to 2),
        rx("""^payment of $MONEY to $NAME (?:is |was )?successful""") to (1 to 2),
        rx("""^$MONEY (?:paid|sent) (?:successfully )?to $NAME(?: from | using | on |[.!]|$)""") to (1 to 2),
    )

    fun parse(title: String, text: String): Alert? {
        for (line in listOf(title, text).map { it.trim() }) {
            for ((patterns, debit) in listOf(received to false, sent to true)) {
                for ((pattern, groups) in patterns) {
                    val m = pattern.find(line) ?: continue
                    val paise = m.groupValues[groups.first].replace(",", "").toBigDecimal().movePointRight(2).toLong()
                    val name = m.groupValues[groups.second].trim()
                    if (paise <= 0 || name.isEmpty()) continue
                    return Alert(paise, debit, name, name.lowercase(), null)
                }
            }
        }
        return null
    }
}
