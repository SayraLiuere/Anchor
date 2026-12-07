import 'dart:convert';

import '../models/context_note.dart';
import '../models/fact.dart';
import '../models/if_then_plan.dart';
import '../models/log_entry.dart';
import '../models/nudge_event.dart';
import '../models/schedule_block.dart';
import '../models/trigger_label.dart';
import 'screen_time.dart' show NudgeSettings;
import 'usage_snapshots.dart';

/// Cloud database sync (Firestore, see docs/database_design.html).
///
/// This file is pure Dart: it turns the phone's data into cloud documents
/// (with the privacy rules built in), and syncs them through a [CloudStore],
/// which is Firestore in the app and an in-memory fake in tests.

/// Version of the consent text shown before the first upload.
const consentVersion = '1.0';

/// Participant code ("P07") to the Firebase Auth account name. The address
/// is never mailed; it only carries the code.
String codeToEmail(String code) => '${code.trim().toLowerCase()}@anchor-study.local';

/// Codes are letters and digits, 2 to 12 long.
bool validCode(String code) => RegExp(r'^[A-Za-z0-9]{2,12}$').hasMatch(code.trim());

/// One risk result per day, kept on the phone and synced (risk_daily).
class RiskDay {
  RiskDay({
    required this.date,
    required this.level,
    required this.score,
    required this.model,
    required this.reasons,
    required this.computedAt,
  });

  final String date;
  final String level;
  final double score;
  final String model;
  final List<String> reasons;
  final DateTime computedAt;

  Map<String, dynamic> toJson() => {
        'date': date,
        'level': level,
        'score': score,
        'model': model,
        'reasons': reasons,
        'computed_at': toOffsetIso(computedAt),
      };

  factory RiskDay.fromJson(Map<String, dynamic> j) => RiskDay(
        date: j['date'] as String,
        level: j['level'] as String? ?? 'Low',
        score: (j['score'] as num?)?.toDouble() ?? 0,
        model: j['model'] as String? ?? '',
        reasons: ((j['reasons'] as List?) ?? const []).cast<String>(),
        computedAt: _date(j['computed_at']) ?? DateTime.parse(j['date'] as String),
      );
}

/// Everything the phone holds that may sync.
class CloudData {
  CloudData({
    required this.preferences,
    this.limitSuggestionDismissedAt,
    this.daily = const [],
    this.hourly = const [],
    this.logs = const [],
    this.blocks = const [],
    this.facts = const [],
    this.notes = const [],
    this.nudges = const [],
    this.risk = const [],
    this.plans = const [],
    this.labels = const [],
    this.recapText,
    this.recapAt,
    this.recapLevel,
    this.recapModel,
  });

  final NudgeSettings preferences;
  final DateTime? limitSuggestionDismissedAt;
  final List<DaySnapshot> daily;
  final List<HourUsage> hourly;
  final List<LogEntry> logs;
  final List<ScheduleBlock> blocks;
  final List<Fact> facts;
  final List<ContextNote> notes;
  final List<NudgeEvent> nudges;
  final List<RiskDay> risk;

  /// If-then plans (D4) and evening-review trigger labels (D5).
  final List<IfThenPlan> plans;
  final List<TriggerLabel> labels;
  final String? recapText;
  final DateTime? recapAt;
  final String? recapLevel;
  final String? recapModel;
}

DateTime? _date(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return parseTimestamp(v);
  try {
    return (v as dynamic).toDate() as DateTime; // Firestore Timestamp
  } catch (_) {
    return null;
  }
}

// ---------- Phone -> cloud documents (privacy rules here) ----------

/// Log fields that never leave the phone: note text and app names.
const _logPrivate = {'context_note', 'app_label', 'app_package', 'draft_id'};

/// A log as a cloud document, or null for demo (synthetic) entries.
Map<String, dynamic>? logDoc(LogEntry l) {
  if (l.synthetic) return null;
  final j = l.toJson()..removeWhere((k, _) => _logPrivate.contains(k));
  j['local_time'] = j['timestamp'];
  j['timestamp'] = l.timestamp; // Firestore stores DateTime as a Timestamp
  return j;
}

/// A day with its hours inside (one document per day).
Map<String, dynamic> dailyDoc(DaySnapshot d, Iterable<HourUsage> hours) => {
      ...d.toJson(),
      'hours': [
        for (final h in hours)
          if (h.date == d.date) {'hour': h.hour, 'category': h.category, 'minutes': h.toJson()['minutes']},
      ],
    };

/// Only facts the user did not mark private.
Map<String, dynamic>? factDoc(Fact f) => f.private ? null : f.toJson();

/// Only notes that are not private (health notes always are).
Map<String, dynamic>? noteDoc(ContextNote n) => n.private ? null : n.toJson();

/// A trigger label without its session id, which holds the app's package
/// name. The group (social, video, games) stays.
Map<String, dynamic> labelDoc(TriggerLabel l) => l.toJson()..remove('session_id');

/// The participant's own document (code, consent, preferences).
Map<String, dynamic> userDoc({
  required String code,
  required DateTime consentAt,
  required String appVersion,
  required int dataSchema,
  required CloudData data,
  required DateTime now,
}) =>
    {
      'code': code.trim().toUpperCase(),
      'consent_at': consentAt,
      'consent_version': consentVersion,
      'last_sync_at': now,
      'app_version': appVersion,
      'data_schema': dataSchema,
      'timezone_name': now.timeZoneName,
      'utc_offset_minutes': now.timeZoneOffset.inMinutes,
      'preferences': {
        ...data.preferences.toJson(),
        if (data.limitSuggestionDismissedAt != null)
          'limit_suggestion_dismissed_at': toOffsetIso(data.limitSuggestionDismissedAt!),
      },
    };

/// Every document the phone would upload, by collection and id.
Map<String, Map<String, Map<String, dynamic>>> cloudDocs(CloudData d) {
  Map<String, Map<String, dynamic>> pick<T>(
          Iterable<T> xs, String Function(T) id, Map<String, dynamic>? Function(T) doc) =>
      {
        for (final x in xs)
          if (doc(x) case final m?) id(x): m,
      };
  return {
    'daily': pick(d.daily, (x) => x.date, (x) => dailyDoc(x, d.hourly)),
    'logs': pick(d.logs, (x) => x.id, logDoc),
    'blocks': pick(d.blocks, (x) => x.id, (x) => x.toJson()),
    'facts': pick(d.facts, (x) => x.id, factDoc),
    'notes': pick(d.notes, (x) => x.id, noteDoc),
    'nudges': pick(d.nudges, (x) => x.id, (x) => x.toJson()),
    'risk_daily': pick(d.risk, (x) => x.date, (x) => x.toJson()),
    'plans': pick(d.plans, (x) => x.id, (x) => x.toJson()),
    'trigger_labels': pick(d.labels, (x) => x.id, labelDoc),
    'recaps': {
      if (d.recapText != null && d.recapAt != null)
        dateKey(d.recapAt!): {
          'created_at': d.recapAt,
          'text': d.recapText,
          if (d.recapLevel != null) 'risk_level': d.recapLevel,
          if (d.recapModel != null) 'model': d.recapModel,
        },
    },
  };
}

/// Collections where a document deleted on the phone is deleted in the cloud.
/// Days, nudges, risk rows, trigger labels and recaps are history and are
/// never deleted.
const _deletable = {'logs', 'blocks', 'facts', 'notes', 'plans'};

/// A stable fingerprint of a document (FNV-1a over its JSON), to upload
/// only what changed since the last sync.
String fingerprint(Map<String, dynamic> doc) {
  final s = jsonEncode(doc, toEncodable: (o) => o is DateTime ? o.toUtc().toIso8601String() : o.toString());
  var h = 0x811c9dc5;
  for (final c in utf8.encode(s)) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}

// ---------- Cloud documents -> phone (restore on a new phone) ----------

LogEntry logFromDoc(String id, Map<String, dynamic> d) {
  final j = Map<String, dynamic>.from(d);
  final at = _date(d['timestamp']);
  j['id'] = id;
  j['timestamp'] = d['local_time'] as String? ?? (at == null ? null : toOffsetIso(at));
  return LogEntry.fromJson(j);
}

(DaySnapshot, List<HourUsage>) dailyFromDoc(Map<String, dynamic> d) {
  final day = DaySnapshot.fromJson(d);
  return (
    day,
    [
      for (final h in (d['hours'] as List? ?? const []))
        HourUsage(day.date, (h['hour'] as num).toInt(), h['category'] as String, (h['minutes'] as num).toDouble()),
    ],
  );
}

/// What a sign-in brings down: the cloud's records the phone lacks.
class CloudRestore {
  CloudRestore(this.data, this.preferences, this.dismissedAt);
  final CloudData data;

  /// Present when the cloud holds saved preferences.
  final NudgeSettings? preferences;
  final DateTime? dismissedAt;
}

// ---------- The store and the sync ----------

/// Where documents go: Firestore in the app, a fake in tests.
abstract class CloudStore {
  /// Signs in with the participant code and PIN; returns the account id.
  Future<String> signIn(String code, String pin);
  Future<void> signOut();
  Future<Map<String, dynamic>?> getUser(String uid);
  Future<void> setUser(String uid, Map<String, dynamic> data);
  Future<Map<String, Map<String, dynamic>>> getAll(String uid, String collection);
  Future<void> put(String uid, String collection, String id, Map<String, dynamic> data);
  Future<void> delete(String uid, String collection, String id);
}

class SyncResult {
  SyncResult(this.uploaded, this.deleted, this.fingerprints);
  final int uploaded, deleted;

  /// "collection/id" -> fingerprint of what the cloud now holds.
  final Map<String, String> fingerprints;
}

class CloudSync {
  CloudSync(this.store);

  final CloudStore store;

  static const collections = [
    'daily', 'logs', 'blocks', 'facts', 'notes', 'nudges', 'risk_daily', 'recaps',
    'plans', 'trigger_labels', // D4, D5
  ];

  /// Uploads the user document and every changed document; deletes what was
  /// removed on the phone (logs, blocks, facts, notes). [synced] are the
  /// fingerprints from the last sync. A saved day is uploaded once and then
  /// never again (the server rules forbid changing it).
  Future<SyncResult> push({
    required String uid,
    required Map<String, dynamic> user,
    required CloudData data,
    required Map<String, String> synced,
  }) async {
    await store.setUser(uid, user);
    final next = Map<String, String>.from(synced);
    var up = 0, del = 0;
    final docs = cloudDocs(data);
    for (final c in collections) {
      final now = docs[c] ?? const {};
      for (final e in now.entries) {
        final key = '$c/${e.key}';
        final fp = fingerprint(e.value);
        if (next[key] == fp || (c == 'daily' && next.containsKey(key))) continue;
        await store.put(uid, c, e.key, e.value);
        next[key] = fp;
        up++;
      }
      if (_deletable.contains(c)) {
        for (final key in next.keys.where((k) => k.startsWith('$c/')).toList()) {
          final id = key.substring(c.length + 1);
          if (!now.containsKey(id)) {
            await store.delete(uid, c, id);
            next.remove(key);
            del++;
          }
        }
      }
    }
    return SyncResult(up, del, next);
  }

  /// Downloads everything in the cloud for this account (on sign-in).
  Future<CloudRestore> pull(String uid) async {
    final user = await store.getUser(uid);
    final all = {for (final c in collections) c: await store.getAll(uid, c)};
    final days = [for (final d in all['daily']!.values) dailyFromDoc(d)];
    final recaps = all['recaps']!.values.toList()
      ..sort((a, b) => (_date(b['created_at']) ?? DateTime(0)).compareTo(_date(a['created_at']) ?? DateTime(0)));
    final prefs = user?['preferences'] as Map?;
    return CloudRestore(
      CloudData(
        preferences: NudgeSettings(),
        daily: [for (final (d, _) in days) d],
        hourly: [for (final (_, h) in days) ...h],
        logs: [for (final e in all['logs']!.entries) logFromDoc(e.key, e.value)],
        blocks: [for (final d in all['blocks']!.values) ScheduleBlock.fromJson(d)],
        facts: [for (final d in all['facts']!.values) Fact.fromJson(d)],
        notes: [for (final d in all['notes']!.values) ContextNote.fromJson(d)],
        nudges: [for (final d in all['nudges']!.values) NudgeEvent.fromJson(d)],
        risk: [for (final d in all['risk_daily']!.values) RiskDay.fromJson(d)],
        plans: [for (final d in all['plans']!.values) IfThenPlan.fromJson(d)].whereType<IfThenPlan>().toList(),
        // Restored labels have no session id (it never left the phone).
        labels: [
          for (final d in all['trigger_labels']!.values) TriggerLabel.fromJson({'session_id': '', ...d}),
        ].whereType<TriggerLabel>().toList(),
        recapText: recaps.isEmpty ? null : recaps.first['text'] as String?,
        recapAt: recaps.isEmpty ? null : _date(recaps.first['created_at']),
      ),
      prefs == null ? null : NudgeSettings.fromJson(Map<String, dynamic>.from(prefs)),
      _date(prefs?['limit_suggestion_dismissed_at']),
    );
  }
}

/// Fingerprints for the cloud's documents after a restore, so the next push
/// does not re-upload them (and never tries to change a saved day).
Map<String, String> fingerprintsAfterRestore(CloudData merged, CloudData fromCloud) {
  final local = cloudDocs(merged);
  final cloud = cloudDocs(fromCloud);
  return {
    for (final c in cloud.keys)
      for (final id in cloud[c]!.keys)
        if (local[c]?[id] case final doc?) '$c/$id': fingerprint(doc),
  };
}

/// Adds the cloud's records the phone does not have (by id or date). Never
/// removes or changes anything already on the phone.
CloudData mergeRestore(CloudData phone, CloudData cloud) {
  List<T> add<T>(List<T> mine, List<T> theirs, Object Function(T) id) {
    final have = mine.map(id).toSet();
    return [...mine, ...theirs.where((x) => !have.contains(id(x)))];
  }

  final days = add(phone.daily, cloud.daily, (d) => d.date);
  final newDates = cloud.daily.map((d) => d.date).toSet().difference(phone.daily.map((d) => d.date).toSet());
  final keepRecap = phone.recapAt == null ||
      (cloud.recapAt != null && cloud.recapAt!.isAfter(phone.recapAt!));
  return CloudData(
    preferences: phone.preferences,
    limitSuggestionDismissedAt: phone.limitSuggestionDismissedAt,
    daily: days..sort((a, b) => a.date.compareTo(b.date)),
    hourly: [...phone.hourly, ...cloud.hourly.where((h) => newDates.contains(h.date))],
    logs: add(phone.logs, cloud.logs, (l) => l.id),
    blocks: add(phone.blocks, cloud.blocks, (b) => b.id),
    facts: add(phone.facts, cloud.facts, (f) => f.id),
    notes: add(phone.notes, cloud.notes, (n) => n.id),
    nudges: add(phone.nudges, cloud.nudges, (n) => n.id),
    risk: add(phone.risk, cloud.risk, (r) => r.date),
    plans: add(phone.plans, cloud.plans, (p) => p.id),
    labels: add(phone.labels, cloud.labels, (l) => l.id),
    recapText: keepRecap ? (cloud.recapText ?? phone.recapText) : phone.recapText,
    recapAt: keepRecap ? (cloud.recapAt ?? phone.recapAt) : phone.recapAt,
    recapLevel: phone.recapLevel,
    recapModel: phone.recapModel,
  );
}
