import 'dart:math';

import '../models/log_entry.dart';
import '../models/schedule_block.dart';
import '../models/trigger_label.dart';
import 'schedule_service.dart';
import 'screen_time.dart' show DetectedSession;

/// Evening review and trigger suggestions (D5, FR28-FR29).

/// Sessions this long or longer are listed in the review.
const reviewMinMinutes = 15;

/// Confirmations of the same trigger (same group, hour ±1) before Mira labels
/// a session on her own.
const inferAfter = 3;

/// About 1 in this many questions comes without the suggestion.
const blindEvery = 5;

/// The review is never sent before this hour, even when the last block
/// ends earlier.
const reviewEarliestHour = 18;

/// One trigger the user confirmed for a session of [group] starting at [hour].
class Confirmation {
  Confirmation(this.group, this.hour, this.trigger, this.at);

  final String group;
  final int hour;
  final Trigger trigger;
  final DateTime at;
}

/// Triggers the user confirmed for detected sessions: logs made from a draft
/// (log sheet or evening review), never demo data, never "other". The hour is
/// when the session started.
List<Confirmation> confirmations(List<LogEntry> logs) => [
      for (final l in logs)
        if (!l.synthetic && l.kind == EntryKind.episode && l.appGroup != null)
          for (final t in l.triggers)
            if (t != Trigger.other)
              Confirmation(
                l.appGroup!,
                (l.draftId == null ? null : DetectedSession.startOf(l.draftId!))?.hour ??
                    l.timestamp.hour,
                t,
                l.timestamp,
              ),
    ];

/// A suggested trigger and how many confirmations back it.
class Suggestion {
  Suggestion(this.trigger, this.count);

  final Trigger trigger;
  final int count;

  /// Enough confirmations to label a session without asking.
  bool get strong => count >= inferAfter;
}

int _hourGap(int a, int b) {
  final d = (a - b).abs();
  return min(d, 24 - d);
}

/// The most common confirmed trigger for [group] within an hour of [hour]
/// (23 and 0 are neighbours). Ties go to the most recently confirmed. Null
/// with no history.
Suggestion? suggestTrigger(List<Confirmation> history, String group, int hour) {
  final counts = <Trigger, int>{};
  final latest = <Trigger, DateTime>{};
  for (final c in history) {
    if (c.group != group || _hourGap(c.hour, hour) > 1) continue;
    counts[c.trigger] = (counts[c.trigger] ?? 0) + 1;
    if (latest[c.trigger] == null || c.at.isAfter(latest[c.trigger]!)) latest[c.trigger] = c.at;
  }
  if (counts.isEmpty) return null;
  final best = counts.keys.reduce((a, b) {
    final byCount = counts[a]!.compareTo(counts[b]!);
    if (byCount != 0) return byCount > 0 ? a : b;
    return latest[a]!.isAfter(latest[b]!) ? a : b;
  });
  return Suggestion(best, counts[best]!);
}

/// True about 1 time in [blindEvery]: ask without showing the suggestion.
bool askBlind(Random random) => random.nextInt(blindEvery) == 0;

/// Today's finished sessions of [reviewMinMinutes]+ minutes, oldest first.
List<DetectedSession> reviewSessions(List<DetectedSession> sessions, DateTime now) {
  final midnight = DateTime(now.year, now.month, now.day);
  return sessions
      .where((s) => !s.ongoing && !s.start.isBefore(midnight) && s.minutes >= reviewMinMinutes)
      .toList()
    ..sort((a, b) => a.start.compareTo(b.start));
}

/// Labels for the rest of today's sessions that are neither logged nor
/// labelled yet, where the history is strong enough ([inferAfter]+
/// confirmations). Sessions with weaker history are left alone.
List<TriggerLabel> inferLabels({
  required List<DetectedSession> sessions,
  required List<Confirmation> history,
  required Set<String> done,
  required String Function() newId,
  required DateTime now,
}) =>
    [
      for (final s in sessions)
        if (!done.contains(s.id))
          if (suggestTrigger(history, s.group, s.start.hour) case final sug? when sug.strong)
            TriggerLabel(
              id: newId(),
              sessionId: s.id,
              group: s.group,
              start: s.start,
              minutes: s.minutes,
              source: LabelSource.inferred,
              answer: sug.trigger,
              suggested: sug.trigger,
              at: now,
            ),
    ];

/// How often the user's answer matched the history's suggestion: when it was
/// shown (accepted) and when it was hidden (agreed on their own). Only the
/// user's own answers count; inferred labels agree by definition.
class AgreementStats {
  AgreementStats(List<TriggerLabel> labels) {
    for (final l in labels) {
      if (l.source != LabelSource.user || l.suggested == null) continue;
      if (l.suggestionShown) {
        shown++;
        if (l.agreed!) accepted++;
      } else {
        blind++;
        if (l.agreed!) blindAgreed++;
      }
    }
  }

  int shown = 0, accepted = 0, blind = 0, blindAgreed = 0;

  double? get acceptRate => shown == 0 ? null : accepted / shown;

  /// The agreement rate: hidden suggestion, same answer anyway.
  double? get agreementRate => blind == 0 ? null : blindAgreed / blind;
}

/// When to send each evening review for the next [days] days, as epoch ms:
/// when the day's last block ends (not before [reviewEarliestHour]). Sleep
/// blocks, folders and blocks running past midnight don't count. Days with
/// no blocks are left out; the worker then uses the reminder hour.
List<int> reviewTimes(ScheduleService schedule, DateTime now, {int days = 7}) {
  final out = <int>[];
  for (var i = 0; i < days; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final ends = [
      for (final o in schedule.occurrencesOn(day))
        if (o.block.type != BlockType.folder && o.block.type != BlockType.sleep && !o.block.crossesMidnight)
          o.end,
    ];
    if (ends.isEmpty) continue;
    final last = ends.reduce((a, b) => a.isAfter(b) ? a : b);
    final earliest = DateTime(day.year, day.month, day.day, reviewEarliestHour);
    out.add((last.isBefore(earliest) ? earliest : last).millisecondsSinceEpoch);
  }
  return out;
}
