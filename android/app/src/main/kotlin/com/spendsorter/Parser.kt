package com.spendsorter

val CATEGORIES = listOf("Food", "Cafe", "Grocery", "Drinks", "Petrol", "Other")
val INCOME = listOf("Salary", "Friend", "Refund", "Other")

data class Alert(
    val paise: Long,
    val debit: Boolean,
    val payee: String?,    // name shown to the user
    val payeeKey: String?, // UPI ID or name, used to remember the section
    val reference: String?,
    val account: String? = null, // last digits, then "bank ··digits" once the sender is known
)

object Bank {
    /** The name shown to the user. Saved entries keep the sender's short name. */
    fun shown(account: String) = account.replace("BNSB", "Nagrik")

    // Indian business senders look like "AD-HDFCBK-S". "-P" is promotion, and phone numbers never match.
    private val sender = Regex("""^[A-Z]{2}-([A-Z0-9]{3,9})(-[ST])?$""", RegexOption.IGNORE_CASE)
    private val known = listOf(
        "HDFC" to "HDFC", "ICICI" to "ICICI", "SBI" to "SBI", "AXIS" to "Axis", "KOTAK" to "Kotak",
        "BOB" to "Bank of Baroda", "PNB" to "PNB", "CANBNK" to "Canara", "UNION" to "Union Bank",
        "IDFC" to "IDFC First", "BRTC" to "BRTC Society", "INDUS" to "IndusInd", "YESB" to "Yes Bank", "BNSB" to "BNSB",
    )

    fun label(bank: String, digits: String?) = digits?.let { "$bank ··${it.takeLast(4)}" } ?: bank

    /** The bank's name, or null if this sender cannot be a bank. */
    fun name(address: String): String? {
        val header = sender.matchEntire(address)?.groupValues?.get(1)?.uppercase() ?: return null
        return known.firstOrNull { header.contains(it.first) }?.second ?: header
    }
}

object Parser {
    private fun rx(pattern: String) = Regex(pattern, RegexOption.IGNORE_CASE)

    private val amount = rx("""(?:\bRs\.?|\bINR|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""")
    // SBI writes "debited by 100.0" with no currency.
    private val bareAmount = rx("""\b(?:debited|credited)\s+(?:by|for|with)\s+([0-9][0-9,]*(?:\.[0-9]{1,2})?)""")
    private val direction = rx("""\b(?:debited|spent|withdrawn|credited|deposited)\b|\bSent(?=\s+(?:Rs|INR|₹))|\bReceived\b(?=!|\s+(?:Rs|INR|₹))|(?<=\bis\s)(?:Cr|Db)(?=\s+by\b)""")
    private val incoming = setOf("credited", "deposited", "received", "cr")
    private val notDone = rx("""\b(will be|could be|can be|declined|failed|unsuccessful|requested|loan|wallet|apply now)\b""")
    private val banking = rx("""\b(?:a/c|ac|acct|account|card)\b""")
    private val account = rx("""\b(?:a/c|ac|acct|account|card)(?:\s*(?:no\.?|number|ending(?:\s+with)?))?\s*[:.]*\s*(?:SB\s*[/:]\s*)?[xX*]*(\d{3,6})""")
    private val reference = rx("""(?:reference\s*(?:number|no\.?)?\s*(?:is|:)?|\bRef(?:\s*no)?\b\.?:?|\bUPI\s*:|\(UPI|\bUPI/P2[AM]/|\bIMPS\s*-[^-]+-|RRN\s*[/:])\s*(\d{9,})""")

    // A payee counts only if the text after it shows it was not cut off.
    private const val END = """(?=\s+on\s+\d|\.\s|\.$)"""
    private val vpa = rx("""\bVPA\s+([\w.\-*]+@[A-Za-z]+)(?:\s+\(?([^()]*?)\)?$END)?""")
    private val handle = rx("""\b(?:to|from)\s+([\w.\-*]+@[A-Za-z]+)""")
    private val named = listOf(
        rx("""\bIMPS\s*-\s*([^-]+?)\s*-\s*\d{9,}"""),                                // HDFC transfer
        rx("""\bUPI/P2[AM]/\d+/\s*([A-Za-z][\w &'.]{1,40}?)(?=\s+Not\b|\s*/|$)"""),  // Axis
        rx(""";\s*([A-Za-z][\w &'.\-]{1,50}?)\s+credited\b"""),                       // ICICI
        rx("""\btrf\s+to\s+([A-Za-z][\w &'.\-]{1,50}?)\s+Ref"""),                    // SBI
        rx("""\b(?:at|to|towards|from|by)\s+(?!your\b|account\b|a/c\b|VPA\b)([A-Za-z][\w &'.\-]{1,50}?)(?=\s+on\s+\d)"""),
    )

    private val nagrikUpi = rx("""\bTrf\.?\s+FRM\s+UPI\b""")

    fun referenceIn(text: String): String? =
        reference.find(text.replace(Regex("""\s+"""), " "))?.groupValues?.get(1)

    fun parse(text: String): Alert? {
        val clean = text.replace(Regex("""\s+"""), " ").trim()
        if (notDone.containsMatchIn(clean) || !banking.containsMatchIn(clean)) return null
        val way = direction.find(clean) ?: return null
        val money = amount.find(clean) ?: bareAmount.find(clean) ?: return null
        val paise = money.groupValues[1].replace(",", "").toBigDecimal().movePointRight(2).toLong()
        if (paise <= 0) return null

        val upi = vpa.find(clean) ?: handle.find(clean)
        // A UPI ID at the very end of a cut-off preview may be incomplete, so do not trust it.
        val id = upi?.takeIf { it.range.last < clean.length - 1 }?.groupValues?.get(1)
        val name = upi?.groupValues?.getOrNull(2)?.trim()?.ifEmpty { null }
            ?: if (upi == null && !nagrikUpi.containsMatchIn(clean)) named.firstNotNullOfOrNull { it.find(clean) }?.groupValues?.get(1)?.trim() else null
        // A masked UPI ID shows only its last characters, so the name is added to tell payees apart.
        val key = if (id?.contains('*') == true) "$id|${name.orEmpty()}" else id ?: name

        return Alert(
            paise = paise,
            debit = way.value.lowercase() !in incoming,
            // Nagrik Bank names no payee. Without a key, one section is not reused for every transfer.
            payee = name ?: id ?: "UPI transfer".takeIf { nagrikUpi.containsMatchIn(clean) },
            payeeKey = key?.lowercase(),
            reference = reference.find(clean)?.groupValues?.get(1),
            account = account.find(clean)?.groupValues?.get(1),
        )
    }

    private val known = listOf(
        "Food" to Regex("""\b(swiggy|zomato|restaurant|dhaba|biryani|pizza|dominos|kfc)"""),
        "Cafe" to Regex("""\b(cafe|coffee|chai|tea|starbucks|chaayos)\b"""),
        "Petrol" to Regex("""\b(petrol|petroleum|fuels?|indian ?oil|hpcl|bpcl)\b"""),
        "Drinks" to Regex("""\b(wines?|liquor|brewery|pub|bar)\b"""),
    )

    fun guess(payee: String?): String? {
        val lower = payee?.lowercase() ?: return null
        return known.firstOrNull { it.second.containsMatchIn(lower) }?.first
    }

    fun rupees(paise: Long): String =
        "₹" + if (paise % 100 == 0L) "${paise / 100}" else "%d.%02d".format(paise / 100, paise % 100)
}

/**
 * Whether a saved entry and an alert from the other bank source can be one payment.
 * Two different reference numbers are always two payments.
 */
fun samePayment(savedUniq: String, savedAccount: String?, alert: Alert): Boolean {
    if (alert.reference != null && '|' !in savedUniq) return false
    val a = savedAccount.orEmpty()
    val b = alert.account.orEmpty()
    // One source may name the bank without the account digits.
    return a == b || (a.substringBefore(' ') == b.substringBefore(' ') && ("··" !in a || "··" !in b))
}
