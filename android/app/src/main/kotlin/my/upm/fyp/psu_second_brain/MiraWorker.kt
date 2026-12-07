package my.upm.fyp.psu_second_brain

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

/** Settings pushed from Flutter (see lib/services/screen_time.dart). */
class MiraConfig(json: JSONObject) {
    val warnings = json.optBoolean("warningsEnabled", true)
    val limits: Map<String, Int> = json.optJSONObject("limits")?.let { o ->
        o.keys().asSequence().associateWith { o.getInt(it) }
    } ?: mapOf(UsageReader.SOCIAL to 60, UsageReader.GAMES to 60, UsageReader.VIDEO to 90, "total" to 300)
    val sessionMinutes = json.optInt("sessionMinutes", 30)
    val logReminder = json.optBoolean("logReminder", true)
    val reminderHour = json.optInt("reminderHour", 21)
    val petName = json.optString("petName", "Mira")
    val askAfterSession = json.optBoolean("askAfterSession", true)
    val draftMinutes = json.optInt("draftMinutes", 15)
    /** Heads-up before a usually heavy hour (D1). */
    val headsUp = json.optBoolean("headsUp", true)
    /** Silent nudge when scrolling during class, study or work (D2). */
    val classNudge = json.optBoolean("classNudge", true)

    val anyEnabled get() = warnings || logReminder || headsUp || classNudge

    companion object {
        private const val PREFS = "mira_native"

        fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun load(ctx: Context) = MiraConfig(JSONObject(prefs(ctx).getString("config", "{}") ?: "{}"))

        fun save(ctx: Context, json: String) {
            prefs(ctx).edit().putString("config", json).apply()
            schedule(ctx, MiraConfig(JSONObject(json)))
        }

        fun schedule(ctx: Context, cfg: MiraConfig) {
            val wm = WorkManager.getInstance(ctx)
            if (!cfg.anyEnabled) {
                wm.cancelUniqueWork(MiraWorker.NAME)
                return
            }
            // 15 minutes is the shortest interval Android allows for periodic background work.
            val req = PeriodicWorkRequest.Builder(MiraWorker::class.java, 15, TimeUnit.MINUTES).build()
            wm.enqueueUniquePeriodicWork(MiraWorker.NAME, ExistingPeriodicWorkPolicy.KEEP, req)
        }
    }
}

/** Runs every ~15 minutes: screen-time warnings, doomscroll nudges and log reminders. */
class MiraWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {

    companion object {
        const val NAME = "mira_watch"
        const val CH_NUDGE = "mira_nudges"
        const val CH_REMIND = "mira_reminders"
        const val EXTRA_ACTION = "mira_action"
        /** Same as reviewMinMinutes in lib/services/review.dart (D5). */
        const val REVIEW_MIN_MINUTES = 15
    }

    private val ctx get() = applicationContext
    private val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    override fun doWork(): Result {
        val cfg = MiraConfig.load(ctx)
        val prefs = MiraConfig.prefs(ctx)
        val now = System.currentTimeMillis()

        if (cfg.warnings && UsageReader.hasPermission(ctx)) {
            val r = UsageReader.read(ctx, UsageReader.startOfDay(), now)
            val names = mapOf(
                UsageReader.SOCIAL to "social media", UsageReader.GAMES to "games",
                UsageReader.VIDEO to "videos", "total" to "your phone",
            )
            // C3: a "Gentle evening" plan pauses limit warnings until morning.
            val paused = now < prefs.getLong("pauseLimitWarningsUntil", 0L)
            for ((group, limit) in cfg.limits) {
                if (limit <= 0 || paused) continue
                val minutes = (if (group == "total") r.screenMs else r.groupMs(group)) / 60000
                // Warn when the limit is crossed, and once more at double the limit.
                val level = when {
                    minutes >= limit * 2 -> 2
                    minutes >= limit -> 1
                    else -> 0
                }
                val key = "warned_${group}_$today"
                if (level > prefs.getInt(key, 0)) {
                    prefs.edit().putInt(key, level).apply()
                    val what = names[group] ?: group
                    // D3: buttons only when a social, video or game app is in front.
                    val front = r.ongoing?.takeIf {
                        val g = UsageReader.describe(ctx, it.pkg).second
                        g in UsageReader.PSU_GROUPS && (group == "total" || g == group)
                    }
                    val frontGroup = front?.let { UsageReader.describe(ctx, it.pkg).second }
                    val limitId = 100 + Math.floorMod(group.hashCode(), 50)
                    val nudgeId = Nudges.record(ctx, "limit", frontGroup ?: group.takeIf { it != "total" }, front?.pkg, now)
                    notify(
                        id = limitId,
                        channel = CH_NUDGE,
                        title = if (level == 1) "You've hit your $what limit" else "Still going on $what…",
                        text = "${fmt(minutes)} on $what today (limit ${fmt(limit.toLong())}). " +
                            "${cfg.petName} is wondering what pulled you in. Tap to log it.",
                        action = "log",
                        buttons = front?.let { Nudges.Buttons(nudgeId, frontGroup!!, it.pkg, it.start, limitId) },
                    )
                }
            }

            val s = r.ongoing
            if (s != null) {
                val (label, group) = UsageReader.describe(ctx, s.pkg)
                val mins = (s.end - s.start) / 60000
                val key = "session_${s.pkg}_${s.start}"
                if (group in setOf(UsageReader.SOCIAL, UsageReader.VIDEO, UsageReader.GAMES) &&
                    mins >= cfg.sessionMinutes && !prefs.getBoolean(key, false)
                ) {
                    prefs.edit().putBoolean(key, true).apply()
                    val nudgeId = Nudges.record(ctx, "session", group, s.pkg, now)
                    notify(
                        id = 200,
                        channel = CH_NUDGE,
                        title = "${fmt(mins)} on $label straight",
                        text = "Might be a good moment for a little break. ${cfg.petName} misses you 🐾",
                        action = "log",
                        buttons = Nudges.Buttons(nudgeId, group, s.pkg, s.start, 200),
                    )
                }
            }
        }

        // Right after a long session ends, ask what pulled the user in. The tap opens
        // the auto-drafted episode, so logging is one or two taps.
        if (cfg.askAfterSession && UsageReader.hasPermission(ctx)) {
            val r = UsageReader.read(ctx, now - 6 * 3600_000L, now)
            val lastAsk = prefs.getLong("lastDraftAsk", 0L)
            val fresh = UsageReader.episodes(ctx, r, cfg.draftMinutes).filter { s ->
                val ongoing = r.ongoing?.let { it.pkg == s.pkg && it.end == s.end } ?: false
                !ongoing && now - s.end <= 60 * 60_000L &&
                    !prefs.getBoolean("asked_${s.pkg}@${s.start}", false)
            }
            val s = fresh.maxByOrNull { it.end }
            // At most one of these every 45 minutes, so it never feels like nagging.
            if (s != null && now - lastAsk >= 45 * 60_000L) {
                val id = "${s.pkg}@${s.start}"
                prefs.edit().putBoolean("asked_$id", true).putLong("lastDraftAsk", now).apply()
                val (label, _) = UsageReader.describe(ctx, s.pkg)
                notify(
                    id = 400,
                    channel = CH_NUDGE,
                    title = "${fmt((s.activeMs + 30_000) / 60000)} on $label",
                    text = "${cfg.petName} saved it for you. What pulled you in? It only takes a tap.",
                    action = "draft:$id",
                )
            }
        }

        headsUp(cfg, prefs, now)
        if (cfg.classNudge && UsageReader.hasPermission(ctx)) FocusNudge.check(ctx, now)

        if (cfg.logReminder) eveningReview(cfg, prefs, now)

        if (cfg.logReminder) {
            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            val loggedToday = prefs.getString("lastLogDay", "") == today
            val remindedToday = prefs.getString("remindedDay", "") == today
            if (hour >= cfg.reminderHour && !loggedToday && !remindedToday) {
                prefs.edit().putString("remindedDay", today).apply()
                notify(
                    id = 300,
                    channel = CH_REMIND,
                    title = "${cfg.petName} wants to hear about your day",
                    text = "How did your phone habits go today? A 20-second check-in helps me learn.",
                    action = "checkin",
                )
            }
        }
        return Result.success()
    }

    /**
     * D1 pre-emptive nudge. The app sends the next week's flagged slot starts and
     * quiet ranges (lib/services/risk_grid.dart); this applies the same rule as
     * headsUpDue there: a slot starts in 10-25 min, not in a quiet block, no nudge
     * in the last hour, heads-ups on. Once per slot.
     */
    private fun headsUp(cfg: MiraConfig, prefs: android.content.SharedPreferences, now: Long) {
        if (!cfg.headsUp) return
        val plan = try {
            JSONObject(prefs.getString("headsUpPlan", "{}") ?: "{}")
        } catch (e: Exception) {
            return
        }
        val slots = plan.optJSONArray("slots") ?: return
        val quiet = plan.optJSONArray("quiet")
        var due = -1L
        for (i in 0 until slots.length()) {
            val t = slots.getLong(i)
            if (t - now in 10 * 60_000L..25 * 60_000L) { due = t; break }
        }
        if (due < 0 || prefs.getBoolean("headsup_$due", false)) return
        if (quiet != null) {
            for (i in 0 until quiet.length()) {
                val q = quiet.getJSONArray(i)
                if (now >= q.getLong(0) && now < q.getLong(1)) return
            }
        }
        if (now - prefs.getLong("lastNudgeAt", 0L) < 60 * 60_000L) return
        prefs.edit().putBoolean("headsup_$due", true).apply()
        Nudges.record(ctx, "heads_up", null, null, now)
        val at = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(due))
        notify(
            id = 500,
            channel = CH_NUDGE,
            title = "Heads-up from ${cfg.petName}",
            text = "Around $at is usually a heavy phone time for you. Want to plan something " +
                "else before it starts? 🐾",
            action = "open",
        )
    }

    /**
     * D5 evening review: once a day, after the last block ends (the app sends
     * the times, see reviewTimes in lib/services/review.dart; on a day with no
     * blocks, the reminder hour), when today had a finished session of 15+
     * minutes. Within 3 hours of that time. It replaces the day's check-in
     * reminder, so the evening has one notification, not two.
     */
    private fun eveningReview(cfg: MiraConfig, prefs: android.content.SharedPreferences, now: Long) {
        if (!UsageReader.hasPermission(ctx) || prefs.getString("reviewDay", "") == today) return
        val dayStart = UsageReader.startOfDay()
        val nextDay = UsageReader.startOfDay(-1)
        val times = try {
            JSONObject(prefs.getString("reviewPlan", "{}") ?: "{}").optJSONArray("times")
        } catch (e: Exception) {
            null
        }
        var due = dayStart + cfg.reminderHour * 3600_000L
        if (times != null) {
            for (i in 0 until times.length()) {
                val t = times.getLong(i)
                if (t in dayStart until nextDay) { due = t; break }
            }
        }
        if (now < due || now - due > 3 * 3600_000L) return
        val r = UsageReader.read(ctx, dayStart, now)
        val long = UsageReader.episodes(ctx, r, REVIEW_MIN_MINUTES).filter { s ->
            s.start >= dayStart && r.ongoing?.let { it.pkg == s.pkg && it.end == s.end } != true
        }
        if (long.isEmpty()) return
        prefs.edit().putString("reviewDay", today).putString("remindedDay", today).apply()
        val n = long.size
        notify(
            id = 700,
            channel = CH_REMIND,
            title = "How did today go?",
            text = "You had ${if (n == 1) "one long session" else "$n long sessions"} today. " +
                "Tap the one that felt worst. It takes 10 seconds 🐾",
            action = "review",
        )
    }

    private fun fmt(min: Long) = if (min >= 60) "${min / 60}h ${min % 60}m" else "${min}m"

    private fun notify(
        id: Int, channel: String, title: String, text: String, action: String, buttons: Nudges.Buttons? = null,
    ) {
        // Every nudge counts for D1's "no nudge in the last hour".
        if (channel == CH_NUDGE) {
            MiraConfig.prefs(ctx).edit().putLong("lastNudgeAt", System.currentTimeMillis()).apply()
        }
        postNotification(ctx, id, channel, title, text, action, buttons)
    }
}

fun postNotification(
    ctx: Context, id: Int, channel: String, title: String, text: String, action: String,
    buttons: Nudges.Buttons? = null,
) {
    if (Build.VERSION.SDK_INT >= 33 &&
        ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) !=
        PackageManager.PERMISSION_GRANTED
    ) return
    ensureChannels(ctx)
    val intent = Intent(ctx, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        putExtra(MiraWorker.EXTRA_ACTION, action)
    }
    val pi = PendingIntent.getActivity(
        ctx, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
    val b = NotificationCompat.Builder(ctx, channel)
        .setSmallIcon(R.drawable.ic_stat_mira)
        .setContentTitle(title)
        .setContentText(text)
        .setStyle(NotificationCompat.BigTextStyle().bigText(text))
        .setContentIntent(pi)
        .setAutoCancel(true)
        .setPriority(NotificationCompat.PRIORITY_DEFAULT)
    // D3: one-tap answers, saved without opening the app.
    if (buttons != null) {
        listOf("I'll stop here" to Nudges.A_STOP, "Keep going" to Nudges.A_KEEP).forEachIndexed { n, (label, a) ->
            val i = buttons.into(Intent(ctx, NudgeActionReceiver::class.java).setAction(a))
            val p = PendingIntent.getBroadcast(
                ctx, id * 10 + n, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            b.addAction(0, label, p)
        }
    }
    NotificationManagerCompat.from(ctx).notify(id, b.build())
}

fun ensureChannels(ctx: Context) {
    if (Build.VERSION.SDK_INT < 26) return
    val nm = ctx.getSystemService(NotificationManager::class.java)
    nm.createNotificationChannel(
        NotificationChannel(MiraWorker.CH_NUDGE, "Screen-time nudges", NotificationManager.IMPORTANCE_DEFAULT)
            .apply { description = "Warnings when you pass your limits or scroll for a long time" },
    )
    nm.createNotificationChannel(
        NotificationChannel(MiraWorker.CH_REMIND, "Log reminders", NotificationManager.IMPORTANCE_DEFAULT)
            .apply { description = "Daily reminder to check in with Mira" },
    )
}
