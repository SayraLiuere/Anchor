import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:psu_second_brain/models/log_entry.dart';
import 'package:psu_second_brain/models/schedule_block.dart';
import 'package:psu_second_brain/models/trigger_label.dart';
import 'package:psu_second_brain/services/features.dart';
import 'package:psu_second_brain/services/review.dart';
import 'package:psu_second_brain/services/schedule_service.dart';
import 'package:psu_second_brain/services/screen_time.dart';

/// A log confirmed for a drafted session that started at [start].
LogEntry confirmed(String group, DateTime start, Trigger t, {bool synthetic = false, String? source}) =>
    LogEntry(
      id: 'l${start.millisecondsSinceEpoch}$t',
      timestamp: start.add(const Duration(hours: 2)), // confirmed later
      kind: EntryKind.episode,
      mood: 3,
      stress: 3,
      craving: 3,
      triggers: [t],
      appGroup: group,
      draftId: 'pkg@${start.millisecondsSinceEpoch}',
      synthetic: synthetic,
      source: source,
    );

DetectedSession session(String id, String group, DateTime start, double minutes, {bool ongoing = false}) =>
    DetectedSession(
      id: id,
      package: 'pkg',
      label: 'App',
      group: group,
      start: start,
      end: start.add(Duration(minutes: minutes.round())),
      minutes: minutes,
      ongoing: ongoing,
    );

TriggerLabel label(Trigger answer, Trigger? suggested, {bool shown = true, LabelSource source = LabelSource.user}) =>
    TriggerLabel(
      id: 'x',
      sessionId: 's',
      group: 'video',
      start: DateTime(2026, 12, 7, 22),
      minutes: 20,
      source: source,
      answer: answer,
      suggested: suggested,
      suggestionShown: shown,
    );

void main() {
  final day = DateTime(2026, 12, 7);
  DateTime at(int h, [int d = 0]) => DateTime(2026, 12, 7 - d, h);

  group('suggestions', () {
    test('the hour is when the session started, not when it was logged', () {
      final c = confirmations([confirmed('video', at(22), Trigger.boredom)]);
      expect(c.single.hour, 22);
    });

    test('most common trigger for the same group and hour ±1', () {
      final history = confirmations([
        confirmed('video', at(22, 1), Trigger.boredom),
        confirmed('video', at(23, 2), Trigger.boredom),
        confirmed('video', at(21, 3), Trigger.stress),
        confirmed('social', at(22, 4), Trigger.stress), // other group
        confirmed('video', at(15, 5), Trigger.stress), // other hour
      ]);
      final s = suggestTrigger(history, 'video', 22)!;
      expect((s.trigger, s.count, s.strong), (Trigger.boredom, 2, false));
      expect(suggestTrigger(history, 'games', 22), isNull);
    });

    test('23:00 and 00:00 are neighbours', () {
      final history = confirmations([confirmed('video', at(0), Trigger.lateNight)]);
      expect(suggestTrigger(history, 'video', 23)?.trigger, Trigger.lateNight);
    });

    test('a tie goes to the most recent; demo data and "other" never count', () {
      final history = confirmations([
        confirmed('video', at(22, 3), Trigger.stress),
        confirmed('video', at(22, 1), Trigger.boredom),
        confirmed('video', at(22, 1), Trigger.reward, synthetic: true),
        confirmed('video', at(22, 1), Trigger.reward, synthetic: true),
        confirmed('video', at(22, 1), Trigger.other),
      ]);
      expect(suggestTrigger(history, 'video', 22)?.trigger, Trigger.boredom);
    });

    test('about 1 in 5 questions hides the suggestion', () {
      final r = Random(1);
      final blind = List.generate(5000, (_) => askBlind(r)).where((b) => b).length;
      expect(blind / 5000, closeTo(0.2, 0.03));
    });
  });

  group('the review', () {
    test('lists today\'s finished sessions of 15+ minutes, oldest first', () {
      final now = at(21);
      final list = reviewSessions([
        session('b', 'video', at(18), 40),
        session('a', 'social', at(9), 15),
        session('short', 'video', at(12), 14),
        session('yday', 'video', at(22, 1), 60),
        session('now', 'games', at(20), 50, ongoing: true),
      ], now);
      expect(list.map((s) => s.id), ['a', 'b']);
    });

    test('after 3 matching confirmations the rest are labelled "inferred"', () {
      final history = confirmations([
        for (var d = 1; d <= 3; d++) confirmed('video', at(22, d), Trigger.boredom),
        for (var d = 1; d <= 2; d++) confirmed('social', at(9, d), Trigger.stress),
      ]);
      var n = 0;
      final labels = inferLabels(
        sessions: [
          session('worst', 'video', at(22), 50),
          session('strong', 'video', at(21), 20),
          session('weak', 'social', at(9), 20),
          session('logged', 'video', at(23), 20),
        ],
        history: history,
        done: {'worst', 'logged'},
        newId: () => 'id${n++}',
        now: at(23),
      );
      expect(labels.map((l) => (l.sessionId, l.answer, l.source)),
          [('strong', Trigger.boredom, LabelSource.inferred)]);
    });
  });

  group('agreement', () {
    test('the agreement rate comes from the stored labels', () {
      final labels = [
        label(Trigger.boredom, Trigger.boredom), // shown, accepted
        label(Trigger.stress, Trigger.boredom), // shown, changed
        label(Trigger.boredom, Trigger.boredom, shown: false), // hidden, same
        label(Trigger.stress, Trigger.boredom, shown: false), // hidden, differs
        label(Trigger.reward, Trigger.reward, shown: false), // hidden, same
        label(Trigger.stress, null, shown: false), // no history: not counted
        label(Trigger.boredom, Trigger.boredom, source: LabelSource.inferred), // not counted
      ];
      // Round trip first, so the rate is computed from what is saved.
      final stored = [for (final l in labels) TriggerLabel.fromJson(l.toJson())!];
      final a = AgreementStats(stored);
      expect((a.shown, a.accepted, a.acceptRate), (2, 1, 0.5));
      expect((a.blind, a.blindAgreed), (3, 2));
      expect(a.agreementRate, closeTo(2 / 3, 1e-9));
      expect(AgreementStats(const []).agreementRate, isNull);
    });

    test('labels store source, suggestion and answer; unknown values are skipped', () {
      final j = label(Trigger.stress, Trigger.boredom).toJson();
      expect((j['source'], j['suggested'], j['answer'], j['suggestion_shown']),
          ('user', 'boredom', 'stress', true));
      expect(TriggerLabel.fromJson({...j, 'answer': 'something_new'}), isNull);
      expect(label(Trigger.stress, null).toJson().containsKey('suggested'), isFalse);
    });
  });

  group('when to ask', () {
    test('after the day\'s last block, never before 18:00; no blocks, no time', () {
      final blocks = [
        ScheduleBlock(id: 'c', title: 'Class', type: BlockType.classBlock, start: 9 * 60, end: 17 * 60,
            weekdays: {1}), // Monday 7 Dec
        ScheduleBlock(id: 'w', title: 'Work', type: BlockType.work, start: 18 * 60, end: 20 * 60 + 30,
            weekdays: {2}),
        ScheduleBlock(id: 's', title: 'Sleep', type: BlockType.sleep, start: 23 * 60, end: 7 * 60,
            weekdays: {1, 2, 3, 4, 5, 6, 7}),
      ];
      final times = reviewTimes(ScheduleService(blocks), day.add(const Duration(hours: 8)), days: 3);
      expect(times.map(DateTime.fromMillisecondsSinceEpoch),
          [DateTime(2026, 12, 7, 18), DateTime(2026, 12, 8, 20, 30)]);
    });
  });

  test('review answers carry no ratings into the averages', () {
    final review = LogEntry(
        id: 'r', timestamp: at(21), kind: EntryKind.episode, mood: 3, stress: 3, craving: 3,
        triggers: [Trigger.boredom], source: 'review');
    final sheet = LogEntry(
        id: 's', timestamp: at(20), kind: EntryKind.episode, mood: 1, stress: 5, craving: 5,
        triggers: [Trigger.stress]);
    expect(review.rated, isFalse);
    final f = BehaviourFeatures.fromLogs([review, sheet], now: at(22));
    expect((f.meanMood, f.meanStress), (1, 5));
  });
}
