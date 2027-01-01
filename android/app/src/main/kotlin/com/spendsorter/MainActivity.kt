package com.spendsorter

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Bridge between the Flutter screens and the Kotlin storage and popup. */
class MainActivity : FlutterActivity() {
    private val db by lazy { Db(this) }
    private var channel: MethodChannel? = null
    private var pendingImport: Triple<Long, Long, MethodChannel.Result>? = null
    private var pendingExport: Pair<List<List<Any?>>, MethodChannel.Result>? = null
    private val balances by lazy { getSharedPreferences("balances", MODE_PRIVATE) }
    private val budgets by lazy { getSharedPreferences("budgets", MODE_PRIVATE) }

    private fun import(since: Long, until: Long, result: MethodChannel.Result) {
        thread {
            val added = try { Importer.run(this, since, until) } catch (e: Exception) { -1 }
            runOnUiThread { result.success(added) }
        }
    }

    /** Writes the workbook where you chose to save it. An empty answer means you backed out. */
    override fun onActivityResult(code: Int, outcome: Int, data: Intent?) {
        super.onActivityResult(code, outcome, data)
        if (code != 3) return
        val (rows, result) = pendingExport ?: return
        pendingExport = null
        val target = data?.data
        if (outcome != RESULT_OK || target == null) return result.success("")
        thread {
            val error = try {
                contentResolver.openOutputStream(target, "wt")!!.use { Xlsx.write(it, rows) }
                null
            } catch (e: Exception) {
                "Could not save: ${e.message ?: e.javaClass.simpleName}"
            }
            runOnUiThread { result.success(error) }
        }
    }

    private fun granted(permission: String) = checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code != 2) return
        val (since, until, result) = pendingImport ?: return
        pendingImport = null
        if (grants.firstOrNull() == PackageManager.PERMISSION_GRANTED) import(since, until, result) else result.success(-1)
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (Build.VERSION.SDK_INT >= 33) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        channel?.invokeMethod("open", takeTxnId())
    }

    private fun takeTxnId(): Long? {
        val id = intent.getLongExtra("txn", -1)
        intent.removeExtra("txn")
        return id.takeIf { it >= 0 }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "spend").apply {
            setMethodCallHandler { call, result ->
                fun number(name: String) = call.argument<Number>(name)!!.toLong()
                fun string(name: String) = call.argument<String>(name)!!
                when (call.method) {
                    "status" -> result.success(mapOf(
                        "sms" to granted(Manifest.permission.RECEIVE_SMS),
                        "overlay" to Settings.canDrawOverlays(this@MainActivity),
                        "listener" to Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
                            .orEmpty().contains("$packageName/"),
                    ))
                    "allowOverlay" -> {
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                        result.success(null)
                    }
                    "allowListener" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(null)
                    }
                    "allowSms" -> {
                        requestPermissions(arrayOf(Manifest.permission.RECEIVE_SMS), 1)
                        result.success(null)
                    }
                    "list" -> result.success(db.all().map {
                        mapOf(
                            "id" to it.id, "paise" to it.paise, "debit" to it.debit, "payee" to it.payee,
                            "category" to it.category, "note" to it.note, "time" to it.time,
                            "account" to it.account, "source" to it.source, "app" to it.app,
                            "sms" to it.sms, "mail" to it.mail, "reference" to it.reference,
                        )
                    })
                    "sort" -> {
                        db.get(number("id"))?.let {
                            db.sort(it, string("category").ifEmpty { null }, string("note"), call.argument<Boolean>("others") == true)
                        }
                        Reminder.clearIfDone(this@MainActivity)
                        result.success(null)
                    }
                    "note" -> {
                        db.setNote(number("id"), string("note"))
                        result.success(null)
                    }
                    "delete" -> {
                        db.delete(number("id"))
                        Reminder.clearIfDone(this@MainActivity)
                        result.success(null)
                    }
                    "reset" -> {
                        db.reset()
                        Sections.clear(this@MainActivity)
                        Reminder.clearIfDone(this@MainActivity)
                        balances.edit().clear().apply()
                        budgets.edit().clear().apply()
                        result.success(null)
                    }
                    "sections" -> result.success(Sections.custom(this@MainActivity))
                    "sectionIcons" -> result.success(Sections.icons(this@MainActivity))
                    "addSection" -> {
                        val added = Sections.add(this@MainActivity, string("name"), string("icon"))
                        result.success(added)
                    }
                    "hiddenSections" -> result.success(Sections.hidden(this@MainActivity))
                    "restoreSection" -> {
                        Sections.restore(this@MainActivity, string("name"))
                        result.success(null)
                    }
                    "removeSection" -> {
                        Sections.remove(this@MainActivity, string("name"))
                        result.success(null)
                    }
                    "addCash" -> result.success(
                        db.add(Alert(number("paise"), true, "Cash", null, null), System.currentTimeMillis(), "manual")?.id
                    )
                    "addFunds" -> {
                        val account = string("account").takeIf { it != "Cash / other" }
                        db.add(
                            Alert(number("paise"), false, "Added funds", null, null, account),
                            System.currentTimeMillis(), "manual",
                        )
                        result.success(null)
                    }
                    "test" -> {
                        val txn = Parser.parse(string("text"))?.let { db.add(it, System.currentTimeMillis()) }
                        txn?.let { Popup.show(this@MainActivity, it) }
                        result.success(txn != null)
                    }
                    "import" -> {
                        val since = number("since")
                        val until = call.argument<Number>("until")?.toLong() ?: Long.MAX_VALUE
                        if (granted(Manifest.permission.READ_SMS)) {
                            import(since, until, result)
                        } else {
                            pendingImport = Triple(since, until, result)
                            requestPermissions(arrayOf(Manifest.permission.READ_SMS), 2)
                        }
                    }
                    "balances" -> result.success(balances.all)
                    "setBalance" -> {
                        balances.edit().putString(string("account"), "${number("paise")}|${System.currentTimeMillis()}").apply()
                        result.success(null)
                    }
                    "budgets" -> result.success(budgets.all)
                    "setBudget" -> {
                        val paise = number("paise")
                        budgets.edit().apply {
                            if (paise > 0) putString(string("category"), paise.toString()) else remove(string("category"))
                        }.apply()
                        result.success(null)
                    }
                    "mail" -> result.success(Account.email(this@MainActivity))
                    "connect" -> {
                        val email = string("email").trim()
                        val password = string("password").replace(" ", "")
                        thread {
                            val error = try {
                                Mail.open(email, password).close()
                                Account.save(this@MainActivity, email, password)
                                null
                            } catch (e: Exception) {
                                e.message ?: e.javaClass.simpleName
                            }
                            runOnUiThread { result.success(error) }
                        }
                    }
                    "disconnect" -> {
                        Account.clear(this@MainActivity)
                        result.success(null)
                    }
                    "checkMail" -> thread {
                        val added = try { Mail.recent(this@MainActivity, 7).size } catch (e: Exception) { -1 }
                        runOnUiThread { result.success(added) }
                    }
                    "island" -> {
                        // Android 16 has a page for Live Updates; older phones get the app's notification page.
                        val live = Intent("android.settings.APP_NOTIFICATION_PROMOTION_SETTINGS")
                        val page = if (live.resolveActivity(packageManager) != null ||
                            Build.VERSION.SDK_INT >= 36
                        ) live else Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        page.putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        try {
                            startActivity(page)
                        } catch (e: Exception) {
                            startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                        }
                        result.success(null)
                    }
                    "theme" -> result.success(getSharedPreferences("ui", MODE_PRIVATE).getString("mode", "system"))
                    "setTheme" -> {
                        getSharedPreferences("ui", MODE_PRIVATE).edit().putString("mode", string("mode")).apply()
                        result.success(null)
                    }
                    "checkUpdate" -> thread {
                        try {
                            val found = Update.newer(this@MainActivity)
                            runOnUiThread { result.success(found) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("update", e.message, null) }
                        }
                    }
                    "installUpdate" -> if (!Update.allowed(this@MainActivity)) {
                        result.success("Allow installs from Spend Sorter, then tap Update again")
                    } else {
                        val sha256 = string("sha256")
                        thread {
                            val error = try {
                                Update.install(this@MainActivity, sha256)
                                null
                            } catch (e: Exception) {
                                "Update failed: ${e.message ?: e.javaClass.simpleName}"
                            }
                            runOnUiThread { result.success(error) }
                        }
                    }
                    "appPasswords" -> {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://myaccount.google.com/apppasswords")))
                        result.success(null)
                    }
                    "export" -> {
                        pendingExport?.second?.success("")
                        pendingExport = call.argument<List<List<Any?>>>("rows")!! to result
                        val save = Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
                            .putExtra(Intent.EXTRA_TITLE, string("name"))
                        try {
                            startActivityForResult(save, 3)
                        } catch (e: ActivityNotFoundException) {
                            pendingExport = null
                            result.success("This phone has no file picker")
                        }
                    }
                    "appVersion" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                    "openLink" -> {
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(string("url"))))
                        } catch (e: ActivityNotFoundException) {
                            Toast.makeText(this@MainActivity, "No browser found", Toast.LENGTH_SHORT).show()
                        }
                        result.success(null)
                    }
                    "initial" -> result.success(takeTxnId())
                    else -> result.notImplemented()
                }
            }
        }
    }
}
