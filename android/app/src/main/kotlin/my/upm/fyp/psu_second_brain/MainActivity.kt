package my.upm.fyp.psu_second_brain

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingAction: String? = null
    private val io = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAction = intent?.getStringExtra(MiraWorker.EXTRA_ACTION)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mira/native")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasUsagePermission" -> result.success(UsageReader.hasPermission(this))
                "openUsageSettings" -> {
                    val pkgIntent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                        .setData(Uri.parse("package:$packageName"))
                    try {
                        startActivity(pkgIntent)
                    } catch (e: Exception) {
                        // Some phones only support the generic list.
                        startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    }
                    result.success(null)
                }
                "getUsage" -> {
                    val start = (call.argument<Number>("start"))!!.toLong()
                    val end = (call.argument<Number>("end"))!!.toLong()
                    background(result) { UsageReader.toMap(UsageReader.read(this, start, end)) }
                }
                "getEpisodes" -> {
                    val start = (call.argument<Number>("start"))!!.toLong()
                    val end = (call.argument<Number>("end"))!!.toLong()
                    val min = call.argument<Int>("minMinutes") ?: 15
                    background(result) {
                        val r = UsageReader.read(this, start, end)
                        UsageReader.episodes(this, r, min).map { UsageReader.episodeMap(this, it, r.ongoing) }
                    }
                }
                "getSessions" -> {
                    val start = (call.argument<Number>("start"))!!.toLong()
                    val end = (call.argument<Number>("end"))!!.toLong()
                    background(result) { UsageReader.sessionsMap(this, UsageReader.read(this, start, end)) }
                }
                "getDailyUsage" -> {
                    val days = call.argument<Int>("days") ?: 7
                    background(result) {
                        (days - 1 downTo 0).map { d ->
                            val start = UsageReader.startOfDay(d)
                            val end = if (d == 0) System.currentTimeMillis() else UsageReader.startOfDay(d - 1)
                            UsageReader.toMap(UsageReader.read(this, start, end)) + ("dayStart" to start)
                        }
                    }
                }
                "hasNotificationPermission" -> result.success(notificationsAllowed())
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33 && !notificationsAllowed()) {
                        ActivityCompat.requestPermissions(
                            this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7,
                        )
                    }
                    result.success(notificationsAllowed())
                }
                "setConfig" -> {
                    MiraConfig.save(this, call.argument<String>("json") ?: "{}")
                    result.success(null)
                }
                "setSchedule" -> {
                    // Schedule blocks for the worker (C1; read by D1/D2). No titles.
                    MiraConfig.prefs(this).edit()
                        .putString("schedule", call.argument<String>("json") ?: "[]").apply()
                    result.success(null)
                }
                "setFocusPlan" -> {
                    // D2: class, study and work ranges for the next week, epoch ms.
                    MiraConfig.prefs(this).edit()
                        .putString("focusPlan", call.argument<String>("json") ?: "{}").apply()
                    result.success(null)
                }
                "takePending" -> result.success(PendingQueue.take(this))
                "setHeadsUpPlan" -> {
                    // D1: flagged slot starts and quiet ranges, epoch ms.
                    MiraConfig.prefs(this).edit()
                        .putString("headsUpPlan", call.argument<String>("json") ?: "{}").apply()
                    result.success(null)
                }
                "setReviewPlan" -> {
                    // D5: when each day's last block ends, epoch ms.
                    MiraConfig.prefs(this).edit()
                        .putString("reviewPlan", call.argument<String>("json") ?: "{}").apply()
                    result.success(null)
                }
                "pauseLimitWarnings" -> {
                    // C3 gentle evening: 0 lifts the pause.
                    val until = call.argument<Number>("until")?.toLong() ?: 0L
                    MiraConfig.prefs(this).edit().putLong("pauseLimitWarningsUntil", until).apply()
                    result.success(null)
                }
                "markLogged" -> {
                    MiraConfig.prefs(this).edit()
                        .putString("lastLogDay", call.argument<String>("day")).apply()
                    result.success(null)
                }
                "testNudge" -> {
                    postNotification(
                        this, 999, MiraWorker.CH_NUDGE,
                        "You've hit your social media limit",
                        "1h 2m on social media today (limit 1h 0m). Mira is wondering what pulled you in. Tap to log it.",
                        "log",
                    )
                    result.success(null)
                }
                "appVersion" -> {
                    // e.g. "1.0.0+1" (versionName+versionCode), for the export (E2).
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode
                        else @Suppress("DEPRECATION") info.versionCode.toLong()
                    result.success("${info.versionName}+$code")
                }
                "checkNow" -> {
                    // One immediate run of the same background check.
                    androidx.work.WorkManager.getInstance(this).enqueue(
                        androidx.work.OneTimeWorkRequest.Builder(MiraWorker::class.java).build(),
                    )
                    result.success(null)
                }
                "takeLaunchAction" -> {
                    result.success(pendingAction)
                    pendingAction = null
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val action = intent.getStringExtra(MiraWorker.EXTRA_ACTION) ?: return
        channel?.invokeMethod("launchAction", action)
    }

    private fun notificationsAllowed() = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
        PackageManager.PERMISSION_GRANTED

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("usage_error", e.message, null) }
            }
        }
    }
}
