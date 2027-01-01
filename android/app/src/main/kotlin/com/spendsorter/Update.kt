package com.spendsorter

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.widget.Toast
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/** Finds a newer version on GitHub and hands it to Android to install. Nothing about you is sent. */
object Update {
    private const val REPO = "AayushPatel1110/SpendSorter"
    private const val VERSION = "https://raw.githubusercontent.com/$REPO/download/version.json"
    private const val APK = "https://github.com/$REPO/raw/download/SpendSorter.apk"

    private fun open(address: String) = (URL(address).openConnection() as HttpURLConnection).apply {
        connectTimeout = 15_000
        readTimeout = 30_000
        useCaches = false
        if (responseCode != 200) throw java.io.IOException("GitHub answered $responseCode")
    }

    @Suppress("DEPRECATION")
    private fun installed(context: Context): Long {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        return if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
    }

    /** The newer version's name and checksum, or null if this one is the latest. */
    fun newer(context: Context): Map<String, String>? {
        val text = open(VERSION).inputStream.bufferedReader().use { it.readText() }
        val latest = JSONObject(text)
        if (latest.getLong("code") <= installed(context)) return null
        return mapOf("name" to latest.getString("name"), "sha256" to latest.getString("sha256"))
    }

    /** False if you still have to allow installs from this app; the setting is opened for you. */
    fun allowed(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < 26 || context.packageManager.canRequestPackageInstalls()) return true
        context.startActivity(
            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        return false
    }

    /** Downloads, checks the file is the one announced, then asks Android to install it. */
    fun install(context: Context, sha256: String) {
        val file = File(context.cacheDir, "update.apk")
        try {
            open(APK).inputStream.use { from -> file.outputStream().use { from.copyTo(it) } }
            val digest = MessageDigest.getInstance("SHA-256")
            file.inputStream().use { input ->
                val buffer = ByteArray(65536)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    digest.update(buffer, 0, read)
                }
            }
            val found = digest.digest().joinToString("") { "%02x".format(it) }
            if (!found.equals(sha256, true)) throw java.io.IOException("The download is incomplete. Try again in a few minutes.")

            val installer = context.packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            params.setAppPackageName(context.packageName)
            val id = installer.createSession(params)
            installer.openSession(id).use { session ->
                session.openWrite("app", 0, file.length()).use { to ->
                    file.inputStream().use { it.copyTo(to) }
                    session.fsync(to)
                }
                // Android fills in the answer, so this one has to be changeable.
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                    if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                val answer = PendingIntent.getBroadcast(context, id, Intent(context, InstallReceiver::class.java), flags)
                session.commit(answer.intentSender)
            }
        } finally {
            file.delete()
        }
    }
}

/** Android's reply to an install: it either needs your confirmation or says why it failed. */
class InstallReceiver : BroadcastReceiver() {
    @Suppress("DEPRECATION")
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION ->
                intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                    ?.let { context.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            PackageInstaller.STATUS_SUCCESS, PackageInstaller.STATUS_FAILURE_ABORTED -> {}
            else -> Toast.makeText(
                context,
                "Update not installed: ${intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)}",
                Toast.LENGTH_LONG,
            ).show()
        }
    }
}
