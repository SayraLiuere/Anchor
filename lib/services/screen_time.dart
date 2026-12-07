import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/schedule_block.dart';
import 'usage_snapshots.dart';

/// One app's foreground time in a period.
class AppUsageInfo {
  AppUsageInfo(this.package, this.label, this.group, this.minutes, this.opens);

  final String package, label, group;
  final double minutes;
  final int opens;
}

/// Screen-time summary for one period (usually one day), read from Android's
/// UsageStatsManager after the user grants "Usage access".
class UsageSummary {
  UsageSummary.fromMap(Map<dynamic, dynamic> m)
      : totalMinutes = (m['totalMinutes'] as num).toDouble(),
        socialMinutes = (m['socialMinutes'] as num).toDouble(),
        videoMinutes = (m['videoMinutes'] as num).toDouble(),
        gamesMinutes = (m['gamesMinutes'] as num).toDouble(),
        chatMinutes = (m['chatMinutes'] as num).toDouble(),
        audioMinutes = (m['audioMinutes'] as num?)?.toDouble() ?? 0,
        unlocks = m['unlocks'] as int,
        opens = m['opens'] as int,
        lateNightMinutes = (m['lateNightMinutes'] as num).toDouble(),
        longestSessionMinutes = (m['longestSessionMinutes'] as num).toDouble(),
        longestSessionApp = m['longestSessionApp'] as String?,
        dayStart = m['dayStart'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['dayStart'] as int),
        apps = (m['apps'] as List)
            .map((a) => AppUsageInfo(
                  a['package'] as String,
                  a['label'] as String,
                  a['group'] as String,
                  (a['minutes'] as num).toDouble(),
                  a['opens'] as int,
                ))
            .toList();

  final double totalMinutes, socialMinutes, videoMinutes, gamesMinutes, chatMinutes;

  /// Music and podcasts (A5). Part of [totalMinutes], but not screen time.
  final double audioMinutes;

  /// Screen time used for risk and the total limit: everything but audio.
  double get screenMinutes => totalMinutes - audioMinutes;
  final int unlocks, opens;
  final double lateNightMinutes, longestSessionMinutes;
  final String? longestSessionApp;
  final DateTime? dayStart;
  final List<AppUsageInfo> apps;
}

/// A long social/video/game session found in usage data. It becomes a draft
/// episode the user can confirm with a reason, or skip.
class DetectedSession {
  DetectedSession({
    required this.id,
    required this.package,
    required this.label,
    required this.group,
    required this.start,
    required this.end,
    required this.minutes,
    this.ongoing = false,
  });

  DetectedSession.fromMap(Map<dynamic, dynamic> m)
      : id = m['id'] as String,
        package = m['package'] as String,
        label = m['label'] as String,
        group = m['group'] as String,
        start = DateTime.fromMillisecondsSinceEpoch(m['start'] as int),
        end = DateTime.fromMillisecondsSinceEpoch(m['end'] as int),
        minutes = (m['minutes'] as num).toDouble(),
        ongoing = m['ongoing'] as bool? ?? false;

  /// "package@startMillis", the same id the background watcher uses.
  final String id;
  final String package, label, group;
  final DateTime start, end;
  final double minutes;
  final bool ongoing;

  /// Start time encoded in a draft id, used to prune old dismissals.
  static DateTime? startOf(String id) {
    final ms = int.tryParse(id.split('@').last);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }
}

/// Sessions still waiting for a reason: finished, not skipped, not logged yet.
/// Newest first.
List<DetectedSession> pendingDrafts(
  List<DetectedSession> sessions, {
  required Set<String> dismissed,
  required Set<String> logged,
}) =>
    sessions
        .where((s) => !s.ongoing && !dismissed.contains(s.id) && !logged.contains(s.id))
        .toList()
      ..sort((a, b) => b.start.compareTo(a.start));

/// Limits and reminders, enforced by the native background watcher.
class NudgeSettings {
  NudgeSettings({
    this.warningsEnabled = true,
    Map<String, int>? limits,
    this.sessionMinutes = 30,
    this.logReminder = true,
    this.reminderHour = 21,
    this.askAfterSession = true,
    this.draftMinutes = 15,
    this.headsUp = true,
    this.classNudge = true,
  }) : limits = limits ?? {'social': 60, 'games': 60, 'video': 90, 'total': 300};

  bool warningsEnabled;
  Map<String, int> limits;
  int sessionMinutes;
  bool logReminder;
  int reminderHour;

  /// Notify after a long session ends, asking what pulled the user in.
  bool askAfterSession;

  /// Minimum length for a session to become a draft episode.
  int draftMinutes;

  /// Heads-up 10-25 min before a usually heavy hour (D1).
  bool headsUp;

  /// Silent nudge when scrolling during class, study or work (D2).
  bool classNudge;

  Map<String, dynamic> toJson() => {
        'warningsEnabled': warningsEnabled,
        'limits': limits,
        'sessionMinutes': sessionMinutes,
        'logReminder': logReminder,
        'reminderHour': reminderHour,
        'askAfterSession': askAfterSession,
        'draftMinutes': draftMinutes,
        'headsUp': headsUp,
        'classNudge': classNudge,
      };

  factory NudgeSettings.fromJson(Map<String, dynamic> j) => NudgeSettings(
        warningsEnabled: j['warningsEnabled'] as bool? ?? true,
        limits: (j['limits'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v as int)),
        sessionMinutes: j['sessionMinutes'] as int? ?? 30,
        logReminder: j['logReminder'] as bool? ?? true,
        reminderHour: j['reminderHour'] as int? ?? 21,
        askAfterSession: j['askAfterSession'] as bool? ?? true,
        draftMinutes: j['draftMinutes'] as int? ?? 15,
        headsUp: j['headsUp'] as bool? ?? true,
        classNudge: j['classNudge'] as bool? ?? true,
      );
}

/// Bridge to the Kotlin side (MainActivity / UsageReader / MiraWorker).
/// Every call degrades gracefully when the platform code is missing
/// (e.g. in tests or on non-Android builds).
class ScreenTimeService {
  static const _ch = MethodChannel('mira/native');

  void Function(String action)? onLaunchAction;

  ScreenTimeService() {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'launchAction') onLaunchAction?.call(call.arguments as String);
    });
  }

  Future<T?> _call<T>(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> hasUsagePermission() async =>
      await _call<bool>('hasUsagePermission') ?? false;

  Future<void> openUsageSettings() => _call('openUsageSettings');

  Future<bool> hasNotificationPermission() async =>
      await _call<bool>('hasNotificationPermission') ?? false;

  Future<void> requestNotificationPermission() =>
      _call('requestNotificationPermission');

  Future<UsageSummary?> today() {
    final now = DateTime.now();
    return usage(DateTime(now.year, now.month, now.day), now);
  }

  /// Yesterday, midnight to midnight: for comparing with Digital Wellbeing (A4).
  Future<UsageSummary?> yesterday() {
    final now = DateTime.now();
    return usage(DateTime(now.year, now.month, now.day - 1),
        DateTime(now.year, now.month, now.day));
  }

  /// Foreground use between [start] and [end], with per-app minutes.
  Future<UsageSummary?> usage(DateTime start, DateTime end) async {
    final m = await _call<Map>('getUsage', {
      'start': start.millisecondsSinceEpoch,
      'end': end.millisecondsSinceEpoch,
    });
    return m == null
        ? null
        : UsageSummary.fromMap({...m, 'dayStart': start.millisecondsSinceEpoch});
  }

  /// Raw sessions (group and times only) and unlock times between [start] and
  /// [end], for daily and hourly snapshots. Null when unavailable.
  Future<({List<RawSession> sessions, List<DateTime> unlocks})?> sessions(
      DateTime start, DateTime end) async {
    final m = await _call<Map>('getSessions', {
      'start': start.millisecondsSinceEpoch,
      'end': end.millisecondsSinceEpoch,
    });
    if (m == null) return null;
    return (
      sessions: (m['sessions'] as List)
          .map((s) => RawSession.fromMap(s as Map))
          .toList(),
      unlocks: (m['unlocks'] as List)
          .map((t) => DateTime.fromMillisecondsSinceEpoch(t as int))
          .toList(),
    );
  }

  /// Long social/video/game sessions between [start] and [end].
  Future<List<DetectedSession>> episodes(DateTime start, DateTime end,
      {int minMinutes = 15}) async {
    final l = await _call<List>('getEpisodes', {
      'start': start.millisecondsSinceEpoch,
      'end': end.millisecondsSinceEpoch,
      'minMinutes': minMinutes,
    });
    return l == null ? [] : l.map((m) => DetectedSession.fromMap(m as Map)).toList();
  }

  /// One summary per day, oldest first, ending today.
  Future<List<UsageSummary>> daily({int days = 7}) async {
    final l = await _call<List>('getDailyUsage', {'days': days});
    return l == null ? [] : l.map((m) => UsageSummary.fromMap(m as Map)).toList();
  }

  Future<void> pushSettings(NudgeSettings s) =>
      _call('setConfig', {'json': jsonEncode({...s.toJson(), 'petName': 'Mira'})});

  /// Gives the background worker the schedule for D1/D2 (C1): times, types,
  /// weekdays, folders, quiet flags and skipped dates. Titles stay in the app.
  Future<void> pushSchedule(List<ScheduleBlock> blocks) => _call('setSchedule', {
        'json': jsonEncode([
          for (final b in blocks) Map.of(b.toJson())..remove('title'),
        ]),
      });

  /// Pauses the worker's limit warnings until [until] (C3 gentle evening);
  /// null lifts the pause.
  Future<void> pauseLimitWarningsUntil(DateTime? until) =>
      _call('pauseLimitWarnings', {'until': until?.millisecondsSinceEpoch ?? 0});

  /// Class, study and work ranges for the worker (D2).
  Future<void> pushFocusPlan(Map<String, dynamic> plan) =>
      _call('setFocusPlan', {'json': jsonEncode(plan)});

  /// Answers given from notifications while the app was closed (D2).
  Future<List<Map<String, dynamic>>> takePending() async {
    final s = await _call<String>('takePending');
    if (s == null || s.isEmpty) return const [];
    return [for (final e in jsonDecode(s) as List) Map<String, dynamic>.from(e as Map)];
  }

  /// Upcoming risky slot starts and quiet ranges for the worker (D1).
  Future<void> pushHeadsUpPlan(Map<String, dynamic> plan) =>
      _call('setHeadsUpPlan', {'json': jsonEncode(plan)});

  /// When to send the evening review on the coming days (D5), epoch ms.
  Future<void> pushReviewPlan(List<int> times) =>
      _call('setReviewPlan', {'json': jsonEncode({'times': times})});

  Future<void> markLogged(DateTime day) =>
      _call('markLogged', {'day': DateFormat('yyyy-MM-dd').format(day)});

  Future<String?> takeLaunchAction() => _call<String>('takeLaunchAction');

  /// Posts a sample warning, for demos and checking notification settings.
  Future<void> testNudge() => _call('testNudge');

  /// Runs the background check once right now instead of waiting ~15 min.
  Future<void> checkNow() => _call('checkNow');

  /// Installed version, e.g. "1.0.0+1"; "unknown" off Android.
  Future<String> appVersion() async => await _call<String>('appVersion') ?? 'unknown';
}

String formatMinutes(num minutes) {
  final m = minutes.round();
  if (m < 60) return '${m}m';
  return '${m ~/ 60}h ${m % 60}m';
}

/// Time used against a limit, e.g. "1h 27m / 1h" (E1 label fix): spaces
/// around the slash and whole hours without "0m", so it stays short.
String usedOfLimit(num used, int limit) {
  String short(int m) => m >= 60 && m % 60 == 0 ? '${m ~/ 60}h' : formatMinutes(m);
  return limit <= 0 ? formatMinutes(used) : '${formatMinutes(used)} / ${short(limit)}';
}
