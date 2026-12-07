package my.upm.fyp.psu_second_brain

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationManagerCompat
import androidx.work.Data
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.TimeUnit

/**
 * One-tap answers on screen-time nudges (D3, FR27, thesis 3.5.11).
 * Every nudge is recorded as a NudgeEvent; "I'll stop here" / "Keep going"
 * save an episode without opening the app, and 30 minutes later a follow-up
 * fills left_within_10min and minutes_next_30. The app merges all of it on
 * its next open (lib/services/focus.dart applyPending).
 */
object Nudges {
    const val A_STOP = "my.upm.fyp.psu_second_brain.STOP_HERE"
    const val A_KEEP = "my.upm.fyp.psu_second_brain.KEEP_GOING"

    /** What the buttons need: the app in front when the nudge fired. */
    data class Buttons(
        val nudgeId: String, val group: String, val pkg: String, val sessionStart: Long, val notifId: Int,
    ) {
        fun into(i: Intent): Intent = i.putExtra("nudge_id", nudgeId).putExtra("group", group)
            .putExtra("pkg", pkg).putExtra("session_start", sessionStart).putExtra("notif_id", notifId)

        companion object {
            fun from(i: Intent) = Buttons(
                i.getStringExtra("nudge_id") ?: "", i.getStringExtra("group") ?: "",
                i.getStringExtra("pkg") ?: "", i.getLongExtra("session_start", 0), i.getIntExtra("notif_id", 0),
            )
        }
    }

    /**
     * Records a nudge (type limit, session or heads_up) and schedules its
     * 30-minute follow-up. [pkg] is the app in front, used only on the phone
     * for the follow-up; only its group is stored.
     */
    fun record(ctx: Context, type: String, group: String?, pkg: String?, now: Long): String {
        val id = UUID.randomUUID().toString()
        PendingQueue.add(ctx, JSONObject()
            .put("kind", "nudge").put("id", id).put("fired_at", now).put("type", type)
            .apply { if (group != null) put("group", group) })
        val data = Data.Builder().putString("nudge_id", id).putLong("fired_at", now)
            .apply { if (pkg != null) putString("pkg", pkg) }.build()
        WorkManager.getInstance(ctx).enqueue(
            OneTimeWorkRequest.Builder(NudgeFollowupWorker::class.java)
                .setInitialDelay(FOLLOWUP_MIN, TimeUnit.MINUTES).setInputData(data).build(),
        )
        return id
    }

    const val FOLLOWUP_MIN = 30L
    const val LEFT_MIN = 10L
}

/** Handles "I'll stop here" / "Keep going" without opening the app. */
class NudgeActionReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val x = Nudges.Buttons.from(intent)
        val now = System.currentTimeMillis()
        NotificationManagerCompat.from(ctx).cancel(x.notifId)
        val stop = intent.action == Nudges.A_STOP
        if (!stop && intent.action != Nudges.A_KEEP) return
        PendingQueue.add(ctx, JSONObject()
            .put("kind", "response").put("nudge_id", x.nudgeId)
            .put("response", if (stop) "stopped" else "kept_going").put("at", now))
        PendingQueue.add(ctx, JSONObject()
            .put("kind", "episode").put("id", UUID.randomUUID().toString()).put("at", now)
            .put("group", x.group).put("minutes", maxOf(1L, (now - x.sessionStart) / 60_000))
            .put("resisted", stop).put("source", "self").put("craving", 3)
            .put("nudge_id", x.nudgeId))
        // A tapped answer counts as today's log for the evening reminder.
        MiraConfig.prefs(ctx).edit()
            .putString("lastLogDay", SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(now))).apply()
    }
}

/**
 * 30 minutes after a nudge: did the user leave the app within 10 minutes
 * (short gaps such as the notification shade do not count as leaving), and
 * how many minutes of social, video and games followed?
 */
class NudgeFollowupWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
    override fun doWork(): Result {
        val ctx = applicationContext
        if (!UsageReader.hasPermission(ctx)) return Result.success()
        val id = inputData.getString("nudge_id") ?: return Result.success()
        val fired = inputData.getLong("fired_at", 0)
        val end = fired + Nudges.FOLLOWUP_MIN * 60_000L
        val r = UsageReader.read(ctx, fired, minOf(end, System.currentTimeMillis()))
        val minutes = UsageReader.PSU_GROUPS.sumOf { r.groupMs(it) } / 60_000.0
        val e = JSONObject().put("kind", "followup").put("nudge_id", id)
            .put("minutes_next_30", Math.round(minutes * 10) / 10.0)
        val pkg = inputData.getString("pkg")
        if (pkg != null) {
            val ep = UsageReader.episodes(ctx, r, 0).firstOrNull {
                it.pkg == pkg && it.start <= fired + 60_000L && it.end >= fired - 60_000L
            }
            e.put("left_within_10min", ep == null || ep.end < fired + Nudges.LEFT_MIN * 60_000L)
        }
        PendingQueue.add(ctx, e)
        return Result.success()
    }
}
