package com.spendsorter

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.text.Html
import android.util.Base64
import java.security.KeyStore
import java.util.Properties
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.mail.Folder
import javax.mail.Multipart
import javax.mail.Part
import javax.mail.Session
import javax.mail.Store
import javax.mail.search.AndTerm
import javax.mail.search.BodyTerm
import javax.mail.search.ComparisonTerm
import javax.mail.search.FromStringTerm
import javax.mail.search.ReceivedDateTerm

/** The Gmail login, with the app password encrypted by a key that never leaves the phone. */
object Account {
    private fun prefs(context: Context) = context.getSharedPreferences("account", Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey("mail", null) as SecretKey?)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder("mail", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build()
            )
            generateKey()
        }
    }

    fun save(context: Context, email: String, password: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        prefs(context).edit()
            .putString("email", email)
            .putString("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .putString("password", Base64.encodeToString(cipher.doFinal(password.toByteArray()), Base64.NO_WRAP))
            .apply()
    }

    fun email(context: Context): String? = prefs(context).getString("email", null)

    fun password(context: Context): String? {
        val data = prefs(context).getString("password", null) ?: return null
        val iv = Base64.decode(prefs(context).getString("iv", null), Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(Base64.decode(data, Base64.NO_WRAP)))
    }

    fun clear(context: Context) = prefs(context).edit().clear().apply()
}

object Mail {
    fun open(email: String, password: String): Store {
        val settings = Properties().apply {
            put("mail.imaps.ssl.checkserveridentity", "true")
            put("mail.imaps.connectiontimeout", "15000")
            put("mail.imaps.timeout", "15000")
        }
        return Session.getInstance(settings).getStore("imaps").apply { connect("imap.gmail.com", 993, email, password) }
    }

    /**
     * Saves every HDFC alert of the last days that is not already known. Returns the new ones.
     * Payments already known from SMS are marked as also seen in email.
     */
    fun recent(context: Context, days: Int): List<Txn> {
        val email = Account.email(context) ?: return emptyList()
        val password = Account.password(context) ?: return emptyList()
        val since = java.util.Date(System.currentTimeMillis() - days * 86_400_000L)
        val added = mutableListOf<Txn>()
        open(email, password).use { store ->
            store.getFolder("INBOX").use { inbox ->
                inbox.open(Folder.READ_ONLY)
                val found = inbox.search(AndTerm(FromStringTerm("hdfcbank"), ReceivedDateTerm(ComparisonTerm.GE, since)))
                for (message in found) {
                    val alert = Parser.parse(text(message)) ?: continue
                    // Without a reference it cannot be told apart from the SMS for the same payment.
                    if (alert.reference == null) continue
                    val time = message.receivedDate?.time ?: System.currentTimeMillis()
                    Db(context).add(labelled(alert), time, channel = "mail")?.let { added += it }
                }
            }
        }
        return added
    }

    /** Uses the same account name as the HDFC SMS. */
    fun labelled(alert: Alert) = alert.copy(account = Bank.label("HDFC", alert.account))

    private fun text(part: Part): String {
        val content = part.content
        if (content is Multipart) return (0 until content.count).joinToString(" ") { text(content.getBodyPart(it)) }
        if (content !is String) return ""
        if (!part.isMimeType("text/html")) return content
        val visible = content.replace(Regex("(?is)<(style|script|head)\\b.*?</\\1>"), " ")
        return Html.fromHtml(visible, Html.FROM_HTML_MODE_LEGACY).toString().replace('\u00a0', ' ')
    }
}
