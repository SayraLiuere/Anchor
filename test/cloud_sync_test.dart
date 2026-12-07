import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:psu_second_brain/models/context_note.dart';
import 'package:psu_second_brain/models/fact.dart';
import 'package:psu_second_brain/models/if_then_plan.dart';
import 'package:psu_second_brain/models/log_entry.dart';
import 'package:psu_second_brain/models/nudge_event.dart';
import 'package:psu_second_brain/models/schedule_block.dart';
import 'package:psu_second_brain/models/trigger_label.dart';
import 'package:psu_second_brain/services/cloud_sync.dart';
import 'package:psu_second_brain/services/screen_time.dart';
import 'package:psu_second_brain/services/usage_snapshots.dart';

/// In-memory Firestore stand-in that applies the design's key rule: a saved
/// day can be created but never changed.
class FakeStore implements CloudStore {
  final users = <String, Map<String, dynamic>>{};
  final docs = <String, Map<String, Map<String, dynamic>>>{}; // "uid/collection" -> id -> doc
  final writes = <String>[];

  @override
  Future<String> signIn(String code, String pin) async =>
      pin == '123456' ? 'uid-${code.toLowerCase()}' : throw StateError('bad pin');
  @override
  Future<void> signOut() async {}
  @override
  Future<Map<String, dynamic>?> getUser(String uid) async => users[uid];
  @override
  Future<void> setUser(String uid, Map<String, dynamic> data) async {
    final old = users[uid];
    if (old != null && old['code'] != data['code']) throw StateError('code changed');
    users[uid] = {...?old, ...data};
  }

  @override
  Future<Map<String, Map<String, dynamic>>> getAll(String uid, String c) async =>
      Map.of(docs['$uid/$c'] ?? {});
  @override
  Future<void> put(String uid, String c, String id, Map<String, dynamic> data) async {
    final col = docs.putIfAbsent('$uid/$c', () => {});
    if (c == 'daily' && col.containsKey(id)) throw StateError('a saved day is final');
    // Round-trip through JSON like a real database (DateTime -> string).
    col[id] = jsonDecode(jsonEncode(data, toEncodable: (o) => o is DateTime ? toOffsetIso(o) : o))
        as Map<String, dynamic>;
    writes.add('$c/$id');
  }

  @override
  Future<void> delete(String uid, String c, String id) async => docs['$uid/$c']?.remove(id);
}

final day = buildSnapshots([
  RawSession('social', DateTime(2026, 12, 6, 21), DateTime(2026, 12, 6, 22, 30)),
], [DateTime(2026, 12, 6, 20, 59)], ['2026-12-06']);

LogEntry log(String id, {bool synthetic = false}) => LogEntry(
      id: id, timestamp: DateTime(2026, 12, 6, 21, 40), kind: EntryKind.episode,
      mood: 2, stress: 4, craving: 4, durationMinutes: 40, triggers: [Trigger.boredom],
      note: 'secret note about my ex', appPackage: 'com.zhiliaoapp.musically', appLabel: 'TikTok',
      appGroup: 'social', draftId: 'com.zhiliaoapp.musically@1', blockType: 'class', synthetic: synthetic);

CloudData data({List<LogEntry>? logs, List<Fact>? facts}) => CloudData(
      preferences: NudgeSettings()..limits['social'] = 45,
      daily: day.days,
      hourly: day.hours,
      logs: logs ?? [log('a'), log('demo', synthetic: true)],
      blocks: [
        ScheduleBlock(id: 'lec', title: 'Data Mining', type: BlockType.classBlock,
            start: parseHm('09:00'), end: parseHm('11:00'), weekdays: {1, 3}),
      ],
      facts: facts ??
          [
            Fact(id: 'f1', text: 'A walk helps when stressed', category: FactCategory.whatHelps,
                createdAt: DateTime(2026, 12, 1)),
            Fact(id: 'f2', text: 'Anxiety medication at night', category: FactCategory.pattern,
                private: true, createdAt: DateTime(2026, 12, 1)),
          ],
      notes: [
        ContextNote(id: 'n1', date: '2026-12-06', type: NoteType.plan, label: 'Gentle evening'),
        ContextNote(id: 'n2', date: '2026-12-06', type: NoteType.health, label: 'Period cramps'),
      ],
      nudges: [
        NudgeEvent(id: 'nu1', firedAt: DateTime(2026, 12, 6, 10), type: 'calendar', group: 'video',
            blockType: 'class', response: 'in_class'),
      ],
      risk: [
        RiskDay(date: '2026-12-06', level: 'High', score: .82, model: 'Random Forest (100 trees)',
            reasons: ['About 9.0h of screen time a day'], computedAt: DateTime(2026, 12, 6, 23)),
      ],
      recapText: 'Overview\nThis week...',
      recapAt: DateTime(2026, 12, 6, 20),
    );

Map<String, dynamic> user(CloudData d) => userDoc(
    code: 'p07', consentAt: DateTime(2026, 12, 6, 9), appVersion: '1.0.0+1', dataSchema: 9,
    data: d, now: DateTime(2026, 12, 6, 23));

void main() {
  group('privacy: what may leave the phone', () {
    test('logs lose note text, app names and draft ids; demo logs never upload', () {
      final docs = cloudDocs(data());
      expect(docs['logs']!.keys, ['a']);
      final a = docs['logs']!['a']!;
      for (final k in ['context_note', 'app_label', 'app_package', 'draft_id']) {
        expect(a.containsKey(k), isFalse, reason: k);
      }
      expect(a['app_group'], 'social');
      expect(a['block_type'], 'class');
      expect(a['local_time'], startsWith('2026-12-06T21:40:00'));
      expect(a['timestamp'], isA<DateTime>());
      final text = jsonEncode(docs, toEncodable: (o) => o.toString());
      for (final secret in ['secret note', 'TikTok', 'zhiliaoapp', 'Anxiety', 'Period cramps']) {
        expect(text, isNot(contains(secret)), reason: secret);
      }
    });

    test('private facts and health notes stay on the phone', () {
      final docs = cloudDocs(data());
      expect(docs['facts']!.keys, ['f1']);
      expect(docs['notes']!.keys, ['n1']);
    });

    test('a day uploads with its hours inside; the user document has code and preferences', () {
      final d = cloudDocs(data())['daily']!['2026-12-06']!;
      expect(d['social_min'], 90);
      expect(d['hours'], [
        {'hour': 21, 'category': 'social', 'minutes': 60.0},
        {'hour': 22, 'category': 'social', 'minutes': 30.0},
      ]);
      final u = user(data());
      expect(u['code'], 'P07');
      expect((u['preferences'] as Map)['limits']['social'], 45);
      expect(u['consent_version'], consentVersion);
      expect(u.containsKey('displayName'), isFalse);
    });

    test('codes map to account names; bad codes are refused', () {
      expect(codeToEmail(' P07 '), 'p07@anchor-study.local');
      expect(validCode('P07'), isTrue);
      expect(validCode('p 07'), isFalse);
      expect(validCode('x'), isFalse);
    });
  });

  group('sync', () {
    test('first push uploads everything allowed; a second push uploads nothing', () async {
      final store = FakeStore();
      final s = CloudSync(store);
      final r1 = await s.push(uid: 'u', user: user(data()), data: data(), synced: {});
      expect(r1.uploaded, 8); // 1 day, 1 log, 1 block, 1 fact, 1 note, 1 nudge, 1 risk, 1 recap
      expect(store.users['u']!['code'], 'P07');
      final r2 = await s.push(uid: 'u', user: user(data()), data: data(), synced: r1.fingerprints);
      expect(r2.uploaded, 0);
    });

    test('only changed documents upload; deletions reach the cloud; days never re-upload', () async {
      final store = FakeStore();
      final s = CloudSync(store);
      final r1 = await s.push(uid: 'u', user: user(data()), data: data(), synced: {});
      store.writes.clear();
      final changed = data(
        logs: [log('b')], // 'a' deleted, 'b' added
        facts: [Fact(id: 'f1', text: 'A short walk helps when stressed', category: FactCategory.whatHelps,
            createdAt: DateTime(2026, 12, 1))],
      );
      final r2 = await s.push(uid: 'u', user: user(changed), data: changed, synced: r1.fingerprints);
      expect(store.writes, ['logs/b', 'facts/f1']);
      expect(r2.deleted, 1);
      expect(store.docs['u/logs']!.keys, ['b']);
      expect(r2.fingerprints.containsKey('daily/2026-12-06'), isTrue);
    });

    test('a new phone gets everything back, without duplicates or re-uploads', () async {
      final store = FakeStore();
      final s = CloudSync(store);
      await s.push(uid: 'u', user: user(data()), data: data(), synced: {});

      final restored = await s.pull('u');
      expect(restored.preferences!.limits['social'], 45);
      final fresh = CloudData(preferences: NudgeSettings());
      final merged = mergeRestore(fresh, restored.data);
      expect(merged.daily.single.date, '2026-12-06');
      expect(merged.hourly, hasLength(2));
      expect(merged.logs.single.id, 'a');
      expect(merged.logs.single.note, ''); // note text never came back: it never left
      expect(merged.logs.single.timestamp, DateTime(2026, 12, 6, 21, 40));
      expect(merged.blocks.single.title, 'Data Mining');
      expect(merged.facts.single.id, 'f1');
      expect(merged.notes.single.label, 'Gentle evening');
      expect(merged.nudges.single.response, 'in_class');
      expect(merged.risk.single.level, 'High');
      expect(merged.recapText, startsWith('Overview'));

      // Merging twice adds nothing more.
      expect(mergeRestore(merged, restored.data).logs, hasLength(1));

      // The next push re-uploads nothing (and never touches the saved day).
      store.writes.clear();
      final fps = fingerprintsAfterRestore(merged, restored.data);
      final mergedWithPrefs = CloudData(
        preferences: restored.preferences!, daily: merged.daily, hourly: merged.hourly,
        logs: merged.logs, blocks: merged.blocks, facts: merged.facts, notes: merged.notes,
        nudges: merged.nudges, risk: merged.risk, recapText: merged.recapText, recapAt: merged.recapAt);
      await s.push(uid: 'u', user: user(mergedWithPrefs), data: mergedWithPrefs, synced: fps);
      expect(store.writes, isEmpty);
    });

    test('restoring onto a phone that has its own data keeps all of it', () async {
      final store = FakeStore();
      final s = CloudSync(store);
      await s.push(uid: 'u', user: user(data()), data: data(), synced: {});
      final phone = CloudData(preferences: NudgeSettings(), logs: [log('local-only')]);
      final merged = mergeRestore(phone, (await s.pull('u')).data);
      expect(merged.logs.map((l) => l.id), ['local-only', 'a']);
    });

    test('the participant code cannot change once set', () async {
      final store = FakeStore();
      await CloudSync(store).push(uid: 'u', user: user(data()), data: data(), synced: {});
      final other = {...user(data()), 'code': 'P99'};
      expect(() => store.setUser('u', other), throwsStateError);
    });
  });

  test('plans and trigger labels sync; labels lose the session id (app name)', () async {
    final plan = IfThenPlan(id: 'p1', trigger: Trigger.boredom, action: 'take a short walk',
        createdAt: DateTime(2026, 12, 1));
    final label = TriggerLabel(id: 't1', sessionId: 'com.zhiliaoapp.musically@1', group: 'social',
        start: DateTime(2026, 12, 6, 21), minutes: 40, source: LabelSource.user, answer: Trigger.boredom,
        suggested: Trigger.boredom, suggestionShown: false, worst: true, at: DateTime(2026, 12, 6, 22));
    final d = CloudData(preferences: NudgeSettings(), plans: [plan], labels: [label]);
    final docs = cloudDocs(d);
    expect(docs['plans']!['p1']!['action'], 'take a short walk');
    expect(docs['trigger_labels']!['t1']!.containsKey('session_id'), isFalse);
    expect(jsonEncode(docs['trigger_labels'], toEncodable: (o) => o.toString()), isNot(contains('zhiliaoapp')));

    final store = FakeStore();
    final s = CloudSync(store);
    final r1 = await s.push(uid: 'u', user: user(d), data: d, synced: {});
    expect(r1.uploaded, 2);
    final back = mergeRestore(CloudData(preferences: NudgeSettings()), (await s.pull('u')).data);
    expect(back.plans.single.action, 'take a short walk');
    final l = back.labels.single;
    expect((l.answer, l.suggested, l.suggestionShown, l.sessionId), (Trigger.boredom, Trigger.boredom, false, ''));

    // A deleted plan is deleted in the cloud; labels are history and stay.
    final none = CloudData(preferences: NudgeSettings(), labels: [label]);
    final r2 = await s.push(uid: 'u', user: user(none), data: none, synced: r1.fingerprints);
    expect((r2.uploaded, r2.deleted), (0, 1));
    expect(store.docs['u/trigger_labels']!.keys, ['t1']);
  });

  test('risk days and fingerprints are stable', () {
    final r = RiskDay(date: '2026-12-06', level: 'Medium', score: .5, model: 'Heuristic engine (MVP)',
        reasons: ['x'], computedAt: DateTime(2026, 12, 6, 22));
    expect(RiskDay.fromJson(r.toJson()).toJson(), r.toJson());
    expect(fingerprint({'a': 1, 'b': DateTime(2026)}), fingerprint({'a': 1, 'b': DateTime(2026)}));
    expect(fingerprint({'a': 1}), isNot(fingerprint({'a': 2})));
  });
}
