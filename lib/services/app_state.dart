import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/log_entry.dart';
import 'baseline.dart';
import 'chat_context.dart';
import 'companion_ai.dart';
import 'export.dart';
import 'focus.dart';
import 'cloud_sync.dart';
import 'firestore_store.dart' show CloudError;
import 'dart:async' show TimeoutException, Timer, unawaited;
import '../models/nudge_event.dart';
import 'memory.dart';
import '../models/fact.dart';
import '../models/if_then_plan.dart';
import 'plans.dart';
import '../models/trigger_label.dart';
import 'review.dart';
import '../models/context_note.dart';
import 'features.dart';
import 'risk_grid.dart';
import 'risk_model.dart';
import '../models/schedule_block.dart';
import 'schedule_service.dart';
import 'screen_time.dart';
import 'secret_store.dart';
import 'usage_snapshots.dart';

/// Mira's pet mood, shown on her face and in her lines.
enum PetMood { happy, calm, excited, worried, sleepy }

/// Data layer + glue between the four architecture layers (thesis 4.3).
/// Everything is kept on-device in a single JSON file.
class AppState extends ChangeNotifier {
  final _uuid = const Uuid();
  final ai = CompanionAI();
  final screen = ScreenTimeService();

  RiskEngine riskEngine = RiskEngine();

  /// Version of second_brain.json. Old files have no field and load with
  /// defaults; keys are only ever added, never renamed or removed.
  /// v2 (A2): adds usage_daily and usage_hourly.
  /// v3 (A3): timestamps carry their UTC offset; day rows get day_start.
  /// v4 (B1): adds install_id; apiKey moves to secure storage (kept in the
  /// file only if secure storage fails).
  /// v5 (C1): adds blocks; logs get block_id and block_type.
  /// v6 (B4): adds facts.
  /// v7 (C3): adds context_notes.
  /// v8 (D2): adds nudge_events; logs can have source and nudge_id.
  /// v9 (cloud sync): adds cloud and risk_daily.
  /// v10 (D4): adds plans.
  /// v11 (D5): adds trigger_labels; logs can have source `review`.
  static const schemaVersion = 11;

  /// True when the bundled Random Forest loaded (used with screen time on).
  bool get forestAvailable => riskEngine.forest != null;
  List<LogEntry> logs = [];
  List<ChatMessage> chat = [];
  String displayName = '';
  String? weeklySummary;
  DateTime? weeklySummaryAt;
  bool onboarded = false;
  bool loading = true;
  bool companionTyping = false;

  // Screen time (opt-in) and notifications
  bool usageGranted = false;
  bool notificationsGranted = false;
  UsageSummary? todayUsage;
  List<UsageSummary> weekUsage = [];
  NudgeSettings nudges = NudgeSettings();

  /// Saved complete days and their hourly breakdown (A2). Never overwritten.
  List<DaySnapshot> usageDaily = [];
  List<HourUsage> usageHourly = [];

  /// Schedule blocks (C1). Stored as `blocks`.
  List<ScheduleBlock> blocks = [];
  ScheduleService get schedule => ScheduleService(blocks);

  /// Set when a notification was tapped ("log" or "checkin"); the UI consumes it.
  String? pendingAction;

  late BehaviourFeatures features;
  late RiskResult risk;

  File? _file;

  final secrets = SecretStore();

  /// Random ID made on first launch (B1), sent to the proxy for its daily
  /// limit. Stored as install_id; not in the export.
  String installId = '';

  /// False only when secure storage failed, so the key stays in the JSON.
  bool _keyInSecureStorage = true;

  Future<void> init() async {
    riskEngine = await RiskEngine.load();
    String? savedProvider, savedModel;
    var jsonKey = '';
    try {
      final dir = await getApplicationDocumentsDirectory();
      _file = File('${dir.path}/second_brain.json');
      if (await _file!.exists()) {
        final j = jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
        logs = (j['logs'] as List)
            .map((e) => LogEntry.fromJson(e as Map<String, dynamic>))
            .toList();
        chat = (j['chat'] as List? ?? [])
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList();
        displayName = j['displayName'] as String? ?? '';
        savedProvider = j['provider'] as String?;
        savedModel = j['model'] as String?;
        jsonKey = j['apiKey'] as String? ?? '';
        installId = j['install_id'] as String? ?? '';
        weeklySummary = j['weeklySummary'] as String?;
        final at = j['weeklySummaryAt'] as String?;
        weeklySummaryAt = at == null ? null : parseTimestamp(at);
        onboarded = j['onboarded'] as bool? ?? false;
        if (j['nudges'] != null) {
          nudges = NudgeSettings.fromJson(j['nudges'] as Map<String, dynamic>);
        }
        if (j['dismissedDrafts'] != null) {
          dismissedDrafts = (j['dismissedDrafts'] as List).cast<String>().toSet();
        }
        usageDaily = (j['usage_daily'] as List? ?? [])
            .map((e) => DaySnapshot.fromJson(e as Map<String, dynamic>))
            .toList();
        final dismissedAt = j['limit_suggestion_dismissed_at'] as String?;
        limitSuggestionDismissedAt = dismissedAt == null ? null : parseTimestamp(dismissedAt);
        riskDaily = (j['risk_daily'] as List? ?? [])
            .map((e) => RiskDay.fromJson(e as Map<String, dynamic>))
            .toList();
        final cloudJ = j['cloud'] as Map<String, dynamic>?;
        if (cloudJ != null) {
          cloudCode = cloudJ['code'] as String?;
          cloudUid = cloudJ['uid'] as String?;
          final c = cloudJ['consent_at'] as String?;
          cloudConsentAt = c == null ? null : parseTimestamp(c);
          final l = cloudJ['last_sync_at'] as String?;
          cloudLastSync = l == null ? null : parseTimestamp(l);
          cloudSynced = Map<String, String>.from(cloudJ['synced'] as Map? ?? {});
        }
        nudgeEvents = (j['nudge_events'] as List? ?? [])
            .map((e) => NudgeEvent.fromJson(e as Map<String, dynamic>))
            .toList();
        notes = (j['context_notes'] as List? ?? [])
            .map((e) => ContextNote.fromJson(e as Map<String, dynamic>))
            .toList();
        facts = (j['facts'] as List? ?? [])
            .map((e) => Fact.fromJson(e as Map<String, dynamic>))
            .toList();
        plans = (j['plans'] as List? ?? [])
            .map((e) => IfThenPlan.fromJson(e as Map<String, dynamic>))
            .whereType<IfThenPlan>()
            .toList();
        labels = (j['trigger_labels'] as List? ?? [])
            .map((e) => TriggerLabel.fromJson(e as Map<String, dynamic>))
            .whereType<TriggerLabel>()
            .toList();
        blocks = (j['blocks'] as List? ?? [])
            .map((e) => ScheduleBlock.fromJson(e as Map<String, dynamic>))
            .toList();
        usageHourly = (j['usage_hourly'] as List? ?? [])
            .map((e) => HourUsage.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('Failed to load data: $e');
    }
    final needsSave = await _loadAiSettings(savedProvider, savedModel, jsonKey);
    screen.onLaunchAction = (a) {
      pendingAction = a;
      notifyListeners();
    };
    pendingAction = await screen.takeLaunchAction();
    _recompute();
    loading = false;
    notifyListeners();
    if (needsSave) await _save();
    await screen.pushSettings(nudges);
    await screen.pushSchedule(blocks);
    _pushGentleEvening();
    await refreshDevice();
  }

  /// B1: the Anchor proxy is the default; a developer key moves from the
  /// JSON into secure storage (it stays in the JSON only if that fails);
  /// a random install ID is made once. Returns true when the file must be
  /// saved again (new ID, or a key to drop from the JSON).
  Future<bool> _loadAiSettings(String? savedProvider, String? savedModel, String jsonKey) async {
    var changed = false;
    if (jsonKey.isNotEmpty) {
      ai.apiKey = jsonKey;
      _keyInSecureStorage = await secrets.writeApiKey(jsonKey);
      changed = _keyInSecureStorage;
    } else {
      ai.apiKey = await secrets.readApiKey() ?? '';
    }
    ai.provider = providerAfterLoad(savedProvider, hasKey: ai.apiKey.isNotEmpty);
    ai.model = ai.provider == LlmProvider.proxy
        ? ai.provider.defaultModel
        : savedModel ?? ai.provider.defaultModel;
    if (installId.isEmpty) {
      installId = _uuid.v4();
      changed = true;
    }
    ai.installId = installId;
    return changed;
  }

  /// Re-reads permissions and screen time. Called on start and app resume.
  Future<void> refreshDevice() async {
    await _mergePending();
    usageGranted = await screen.hasUsagePermission();
    notificationsGranted = await screen.hasNotificationPermission();
    if (usageGranted) {
      try {
        todayUsage = await screen.today();
        await _backfillSnapshots();
        weekUsage = usageDaily.isEmpty
            ? await screen.daily(days: 7)
            : weekFromSnapshots(usageDaily, todayUsage, DateTime.now());
        await _refreshDrafts();
        _pushHeadsUpPlan();
      } catch (e) {
        debugPrint('Usage read failed: $e');
      }
    } else {
      todayUsage = null;
      weekUsage = [];
      await _refreshDrafts();
    }
    _recompute();
    notifyListeners();
    _recordRiskDay();
    cloudSyncNow();
  }

  bool _backfilling = false;

  /// Saves any of the last 7 complete days that have no row yet (A2). One read
  /// covers them all, starting 3 h early to catch sessions that cross
  /// midnight. Days with no usage at all are skipped (likely outside Android's
  /// event history) and retried next time. Today is saved once it is complete.
  Future<void> _backfillSnapshots() async {
    if (_backfilling) return; // a refresh on resume can overlap the one in init
    _backfilling = true;
    try {
      final now = DateTime.now();
      final missing = missingDays(usageDaily.map((d) => d.date), now);
      if (missing.isEmpty) return;
      final read = await screen.sessions(
          DateTime.parse(missing.first).subtract(const Duration(hours: 3)),
          dayOf(now));
      if (read == null) return;
      final built = buildSnapshots(read.sessions, read.unlocks, missing);
      final have = usageDaily.map((d) => d.date).toSet();
      final add = built.days
          .where((d) => !have.contains(d.date) && (d.totalMinutes > 0 || d.unlocks > 0))
          .toList();
      if (add.isEmpty) return;
      final added = add.map((d) => d.date).toSet();
      usageDaily = [...usageDaily, ...add]..sort((a, b) => a.date.compareTo(b.date));
      usageHourly.addAll(built.hours.where((h) => added.contains(h.date)));
      await _save();
    } finally {
      _backfilling = false;
    }
  }

  void _recompute() {
    logs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    features = BehaviourFeatures.fromLogs(logs,
        screen: usageGranted ? ScreenTimeFeatures.fromDaily(weekUsage) : null);
    final predicted = riskEngine.predict(features);
    // C2: compare today with the user's usual; big rises become reasons.
    baseline = Baseline.from(usageDaily, usageHourly);
    deviationsToday = baseline != null && usageGranted && todayUsage != null
        ? baseline!.compareToday(todayUsage!, DateTime.now())
        : const [];
    final extra = deviationReasons(deviationsToday);
    risk = extra.isEmpty
        ? predicted
        : RiskResult(predicted.level, predicted.score, [...predicted.reasons, ...extra],
            predicted.modelName);
  }

  // ---------- Personal baseline (C2) ----------

  /// Null until there are 7 saved days.
  Baseline? baseline;

  /// Today so far against the usual by the same time of day.
  List<Deviation> deviationsToday = const [];

  /// When the user last said "Not now" to suggested limits (hidden 7 days).
  DateTime? limitSuggestionDismissedAt;

  /// Suggested limits that differ from the current ones by 5+ minutes;
  /// empty when there is nothing to offer.
  Map<String, int> get limitSuggestions {
    final b = baseline;
    final dismissed = limitSuggestionDismissedAt;
    if (b == null ||
        (dismissed != null && DateTime.now().difference(dismissed).inDays < 7)) {
      return const {};
    }
    return {
      for (final e in b.suggestedLimits().entries)
        if (((nudges.limits[e.key] ?? 0) - e.value).abs() >= 5) e.key: e.value,
    };
  }

  void acceptSuggestedLimits(Map<String, int> limits) =>
      updateNudges((n) => n.limits.addAll(limits));

  void dismissSuggestedLimits() {
    limitSuggestionDismissedAt = DateTime.now();
    _changed();
  }

  Future<void> _saving = Future.value();

  /// Saves are queued so two writes never interleave, and each one goes to a
  /// temp file that atomically replaces the real file (no torn JSON).
  Future<void> _save() => _saving = _saving.then((_) => _write()).catchError(
      (Object e) => debugPrint('Save failed: $e'));

  Future<void> _write() async {
    if (_file == null) return;
    final tmp = File('${_file!.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      'logs': logs.map((e) => e.toJson()).toList(),
      'chat': chat.map((e) => e.toJson()).toList(),
      'displayName': displayName,
      'provider': ai.provider.name,
      // B1: the key lives in secure storage; here only if that failed.
      if (!_keyInSecureStorage && ai.apiKey.isNotEmpty) 'apiKey': ai.apiKey,
      'install_id': installId,
      'model': ai.model,
      'weeklySummary': weeklySummary,
      'weeklySummaryAt': weeklySummaryAt == null ? null : toOffsetIso(weeklySummaryAt!),
      'schema_version': schemaVersion,
      'onboarded': onboarded,
      'nudges': nudges.toJson(),
      'dismissedDrafts': dismissedDrafts.toList(),
      'usage_daily': usageDaily.map((e) => e.toJson()).toList(),
      'usage_hourly': usageHourly.map((e) => e.toJson()).toList(),
      'blocks': blocks.map((b) => b.toJson()).toList(),
      'facts': facts.map((f) => f.toJson()).toList(),
      'plans': plans.map((p) => p.toJson()).toList(),
      'trigger_labels': labels.map((l) => l.toJson()).toList(),
      'context_notes': notes.map((n) => n.toJson()).toList(),
      'nudge_events': nudgeEvents.map((n) => n.toJson()).toList(),
      'risk_daily': riskDaily.map((r) => r.toJson()).toList(),
      if (cloudCode != null)
        'cloud': {
          'code': cloudCode,
          'uid': cloudUid,
          if (cloudConsentAt != null) 'consent_at': toOffsetIso(cloudConsentAt!),
          if (cloudLastSync != null) 'last_sync_at': toOffsetIso(cloudLastSync!),
          'synced': cloudSynced,
        },
      if (limitSuggestionDismissedAt != null)
        'limit_suggestion_dismissed_at': toOffsetIso(limitSuggestionDismissedAt!),
    }), flush: true);
    await tmp.rename(_file!.path);
  }

  void _changed() {
    _recompute();
    notifyListeners();
    _save();
    _scheduleCloudSync();
  }

  String? takePendingAction() {
    final a = pendingAction;
    pendingAction = null;
    return a;
  }

  // ---------- Pet ----------

  PetMood get petMood {
    final h = DateTime.now().hour;
    final lastChat = chat.isEmpty ? null : chat.last.at;
    if (lastChat != null && DateTime.now().difference(lastChat).inMinutes < 3) {
      return PetMood.excited;
    }
    if (h >= 23 || h < 5) return PetMood.sleepy;
    return switch (risk.level) {
      RiskLevel.high => PetMood.worried,
      RiskLevel.medium => PetMood.calm,
      RiskLevel.low => PetMood.happy,
    };
  }

  /// Days in the last 30 with at least one log or chat: Mira's "bond" with you.
  int get bondDays {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final days = <String>{
      for (final l in logs)
        if (l.timestamp.isAfter(cutoff) && !l.synthetic)
          '${l.timestamp.year}-${l.timestamp.month}-${l.timestamp.day}',
      for (final m in chat)
        if (m.fromUser && m.at.isAfter(cutoff)) '${m.at.year}-${m.at.month}-${m.at.day}',
    };
    return days.length;
  }

  // ---------- Logging ----------

  LogEntry addLog({
    required EntryKind kind,
    required int mood,
    required int stress,
    required int craving,
    List<Trigger> triggers = const [],
    int durationMinutes = 0,
    bool resisted = false,
    String note = '',
    DateTime? at,
    DetectedSession? draft,
    String? source,
  }) {
    final when = at ?? DateTime.now();
    // C1: label the log with the block running at that time. A drafted
    // session is labelled by when it started, not when it was confirmed.
    final tag = schedule.tagFor(draft?.start ?? when);
    final entry = LogEntry(
      id: _uuid.v4(),
      timestamp: when,
      kind: kind,
      mood: mood,
      stress: stress,
      craving: craving,
      triggers: triggers,
      durationMinutes: durationMinutes,
      resisted: resisted,
      note: note,
      appPackage: draft?.package,
      appLabel: draft?.label,
      appGroup: draft?.group,
      draftId: draft?.id,
      blockId: tag?.$1,
      blockType: tag?.$2,
      source: source,
    );
    logs.add(entry);
    plans = countPlansForLog(plans, entry); // D4
    screen.markLogged(DateTime.now());
    _updateDrafts();
    _changed();
    return entry;
  }

  void deleteLog(String id) {
    logs.removeWhere((l) => l.id == id);
    _updateDrafts();
    _changed();
  }

  // ---------- Auto-drafted episodes ----------

  /// Long sessions from the last 48 h, before filtering.
  List<DetectedSession> _sessions = [];

  /// Sessions waiting for the user to say why (or skip). Newest first.
  List<DetectedSession> drafts = [];

  /// Draft ids the user chose to skip ("not a problem").
  Set<String> dismissedDrafts = {};

  void _updateDrafts() {
    drafts = pendingDrafts(
      _sessions,
      dismissed: dismissedDrafts,
      logged: {for (final l in logs) if (l.draftId != null) l.draftId!},
    );
  }

  Future<void> _refreshDrafts() async {
    if (!usageGranted) {
      _sessions = [];
    } else {
      final now = DateTime.now();
      _sessions = await screen.episodes(
          now.subtract(const Duration(hours: 48)), now,
          minMinutes: nudges.draftMinutes);
    }
    _updateDrafts();
  }

  DetectedSession? draftById(String id) =>
      drafts.where((d) => d.id == id).firstOrNull;

  void dismissDraft(String id) {
    dismissedDrafts.add(id);
    // Keep the set small: skipped sessions older than 3 days can't come back.
    final cutoff = DateTime.now().subtract(const Duration(days: 3));
    dismissedDrafts.removeWhere(
        (d) => DetectedSession.startOf(d)?.isBefore(cutoff) ?? true);
    _updateDrafts();
    _changed();
  }

  // ---------- Companion ----------

  /// [plansFor] overrides which if-then plans Mira is reminded of (D4); by
  /// default those for the current hour and block.
  Future<void> sendToCompanion(String text, {List<IfThenPlan>? plansFor}) async {
    chat.add(ChatMessage(fromUser: true, text: text));
    companionTyping = true;
    notifyListeners();
    final now = DateTime.now();
    final scrubber = promptScrubber;
    final myPlans = plansFor ?? plansNow(now);
    final answer = await ai.reply(
      userText: text,
      features: features,
      risk: risk,
      history: chat.sublist(0, chat.length - 1),
      context: {
        ...buildChatContext(
          now: now,
          features: features,
          risk: risk,
          logs: logs,
          today: usageGranted ? todayUsage : null,
          schedule: schedule,
          deviations: deviationsToday,
        ),
        'remembered': factsForPrompt(relevantFacts(now), scrubber),
        'today_notes': notesForPrompt(notesOn(now), scrubber),
        if (myPlans.isNotEmpty) 'my_plans_for_now': plansForPrompt(myPlans, scrubber),
      },
      scrubber: scrubber,
    );
    chat.add(ChatMessage(fromUser: false, text: answer.text));
    // B4/C3: suggestions wait for a tap; nothing is saved here.
    final known = facts.map((f) => f.text.toLowerCase()).toSet();
    pendingFacts = answer.facts.where((f) => !known.contains(f.text.toLowerCase())).toList();
    final todayLabels = notesOn(now).map((n) => n.label.toLowerCase()).toSet();
    pendingNotes = answer.notes.where((n) => !todayLabels.contains(n.label.toLowerCase())).toList();
    companionTyping = false;
    notifyListeners();
    _save();
  }

  // ---------- Context notes (C3) ----------

  /// Notes about a day or a block. Stored as `context_notes`.
  List<ContextNote> notes = [];

  /// Notes Mira suggested in her last reply; saved only via [addNotes].
  List<SuggestedNote> pendingNotes = [];

  List<ContextNote> notesOn(DateTime day) =>
      notes.where((n) => n.date == dateKey(day)).toList();

  /// Saves the notes the user ticked on the "Add to today?" card. A
  /// block-scoped note is attached to the block running now, if any.
  void addNotes(List<SuggestedNote> chosen) {
    final now = DateTime.now();
    final block = schedule.currentBlock(now);
    for (final s in chosen) {
      final note = ContextNote(
        id: _uuid.v4(),
        date: dateKey(now),
        type: s.type,
        label: s.label,
        blockId: s.forBlock ? block?.id : null,
      );
      notes.add(note.isGentleEvening
          ? ContextNote(
              id: note.id, date: note.date, type: note.type, label: note.label,
              blockId: note.blockId, until: gentleEveningEnds(now))
          : note);
    }
    pendingNotes = [];
    _pushGentleEvening();
    _changed();
  }

  void skipNotes() {
    pendingNotes = [];
    notifyListeners();
  }

  void deleteNote(String id) {
    notes.removeWhere((n) => n.id == id);
    _pushGentleEvening();
    _changed();
  }

  /// A "Gentle evening" plan pauses limit warnings until the next 06:00
  /// (C3), also across midnight; removing it lifts the pause.
  void _pushGentleEvening() =>
      screen.pauseLimitWarningsUntil(warningsPausedUntil(notes, DateTime.now()));

  // ---------- Long-term memory (B4) ----------

  /// Facts the user confirmed. Stored as `facts`.
  List<Fact> facts = [];

  /// Facts Mira suggested in her last reply, waiting for a tap. Not saved.
  List<SuggestedFact> pendingFacts = [];

  /// The facts sent with a chat message: matching the latest trigger (if
  /// logged in the last 3 hours, else the week's top trigger), the current
  /// block or the time of day, then newest.
  List<Fact> relevantFacts(DateTime now) {
    final recent = logs
        .where((l) => l.triggers.isNotEmpty && now.difference(l.timestamp).inHours < 3)
        .firstOrNull;
    return selectFacts(
      facts,
      now: now,
      trigger: recent?.triggers.first ?? features.topTrigger,
      blockType: schedule.currentBlock(now)?.type.id,
    );
  }

  void confirmFact(SuggestedFact s) {
    final now = DateTime.now();
    facts.add(Fact(
      id: _uuid.v4(),
      text: s.text,
      category: s.category,
      private: s.private,
      createdAt: now,
    ));
    pendingFacts.remove(s);
    _changed();
  }

  void dismissSuggestion(SuggestedFact s) {
    pendingFacts.remove(s);
    notifyListeners();
  }

  void addFact(String text, FactCategory category, {bool private = false}) {
    facts.add(Fact(
      id: _uuid.v4(),
      text: text.trim(),
      category: category,
      private: private,
      source: FactSource.manual,
      createdAt: DateTime.now(),
    ));
    _changed();
  }

  void updateFact(Fact f) {
    final i = facts.indexWhere((x) => x.id == f.id);
    if (i >= 0) facts[i] = f.copyWith(lastConfirmed: DateTime.now());
    _changed();
  }

  /// Deleting a fact removes it from every later prompt.
  void deleteFact(String id) {
    facts.removeWhere((f) => f.id == id);
    _changed();
  }

  // ---------- If-then plans (D4) ----------

  /// The user's if-then plans. Stored as `plans`.
  List<IfThenPlan> plans = [];

  /// Plans for this moment in chat: the current hour and block.
  List<IfThenPlan> plansNow(DateTime now) =>
      matchingPlans(plans, now: now, blockType: schedule.currentBlock(now)?.type);

  void addPlan({
    Trigger? trigger,
    int? fromHour,
    int? toHour,
    BlockType? blockType,
    required String action,
  }) {
    plans.add(IfThenPlan(
      id: _uuid.v4(),
      trigger: trigger,
      fromHour: trigger == null ? fromHour : null,
      toHour: trigger == null ? toHour : null,
      blockType: blockType,
      action: action.trim(),
    ));
    _changed();
  }

  void updatePlan(IfThenPlan p) {
    final i = plans.indexWhere((x) => x.id == p.id);
    if (i >= 0) plans[i] = p;
    _changed();
  }

  void deletePlan(String id) {
    plans.removeWhere((p) => p.id == id);
    _changed();
  }

  /// Every app name and the display name Mira's AI must not see (B2):
  /// apps used today, apps of drafted sessions and logged episodes.
  PromptScrubber get promptScrubber => PromptScrubber(
        displayName: displayName,
        appGroups: {
          for (final l in logs)
            if (l.appLabel != null) l.appLabel!: l.appGroup,
          for (final d in _sessions) d.label: d.group,
          for (final a in todayUsage?.apps ?? const <AppUsageInfo>[]) a.label: a.group,
        },
      );

  /// Short companion acknowledgement after a log is saved (thesis 4.7).
  /// Says the app's group, not its name, and never includes the note (B2).
  Future<void> reactToLog(LogEntry e) async {
    final desc = StringBuffer(e.kind != EntryKind.episode
        ? 'Quick check-in'
        : e.autoDetected
            ? 'You noticed I spent ${e.durationMinutes} min on ${groupPhrase(e.appGroup)}'
            : 'I just logged a phone episode');
    if (e.triggers.isNotEmpty) {
      desc.write(' (${e.triggers.map((t) => t.label.toLowerCase()).join(', ')})');
    }
    if (e.kind == EntryKind.episode) {
      desc.write(e.resisted ? ' and I managed to resist.' : ', about ${e.durationMinutes} min.');
    }
    desc.write(' Mood ${e.mood}/5, stress ${e.stress}/5, urge ${e.craving}/5.');
    // D4: remind of the plans made for this trigger, hour or block.
    await sendToCompanion(desc.toString(), plansFor: plansForLog(plans, e));
  }

  void clearChat() {
    chat.clear();
    _changed();
  }

  Future<void> generateWeeklySummary() async {
    companionTyping = true;
    notifyListeners();
    weeklySummary = await ai.weeklySummary(features, risk,
        context: buildRecapContext(
          now: DateTime.now(),
          features: features,
          risk: risk,
          week: usageGranted ? weekUsage : const [],
          baseline: baseline,
        ));
    weeklySummaryAt = DateTime.now();
    companionTyping = false;
    _changed();
  }

  // ---------- Settings ----------

  void updateSettings(
      {String? name, String? apiKey, String? model, LlmProvider? provider}) {
    if (name != null) displayName = name.trim();
    if (apiKey != null && apiKey.trim() != ai.apiKey) {
      ai.apiKey = apiKey.trim();
      secrets.writeApiKey(ai.apiKey).then((ok) {
        if (ok != _keyInSecureStorage) {
          _keyInSecureStorage = ok;
          _save();
        }
      });
    }
    if (provider != null && provider != ai.provider) {
      ai.provider = provider;
      ai.model = provider.defaultModel;
    }
    if (model != null && model.trim().isNotEmpty) ai.model = model.trim();
    _changed();
  }

  // ---------- Schedule (C1) ----------

  /// Adds or replaces a block (matched by id).
  void saveBlock(ScheduleBlock b) {
    final i = blocks.indexWhere((x) => x.id == b.id);
    if (i >= 0) {
      blocks[i] = b;
    } else {
      blocks.add(b);
    }
    _scheduleChanged();
  }

  /// Deletes a block; blocks inside a deleted folder stay, moved out of it.
  void deleteBlock(String id) {
    blocks = [
      for (final b in blocks)
        if (b.id != id) b.parentId == id ? b.copyWith(clearParent: true) : b,
    ];
    _scheduleChanged();
  }

  /// Skips a block just for [day] ("Not today").
  void cancelBlockOn(String id, DateTime day) {
    final i = blocks.indexWhere((x) => x.id == id);
    if (i < 0) return;
    blocks[i] = blocks[i].copyWith(
        cancelledDates: {...blocks[i].cancelledDates, dateKey(day)});
    _scheduleChanged();
  }

  String newBlockId() => _uuid.v4();

  void _scheduleChanged() {
    screen.pushSchedule(blocks);
    _pushHeadsUpPlan();
    _changed();
  }

  // ---------- Time-risk grid (D1) ----------

  /// Usually heavy weekday x hour slots; null before 14 saved days.
  RiskGrid? riskGrid;

  /// Recomputes the grid (on every refresh, so at least daily when the app
  /// is opened) and gives the worker the next week's flagged slot starts
  /// and quiet ranges. With no grid the plan is empty.
  void _pushHeadsUpPlan() {
    final now = DateTime.now();
    riskGrid = RiskGrid.compute(usageDaily, usageHourly, now);
    screen.pushHeadsUpPlan(headsUpPlanJson(
      riskGrid == null ? const [] : upcomingSlotStarts(riskGrid!, now),
      quietRanges(schedule, now),
    ));
    // D2: class, study and work ranges for the calendar-aware nudge.
    screen.pushFocusPlan(focusPlanJson(focusRanges(schedule, now)));
    // D5: when each day's last block ends, for the evening review.
    screen.pushReviewPlan(reviewTimes(schedule, now));
  }

  // ---------- Evening review (D5) ----------

  /// Session triggers from the evening review, the user's and inferred ones.
  /// Stored as `trigger_labels`.
  List<TriggerLabel> labels = [];

  final _random = Random();

  /// Today's finished sessions of 15+ minutes, fresh from usage data. Asks
  /// for the permission itself: opened from the notification on a cold
  /// start, the first refresh may not have run yet.
  Future<List<DetectedSession>> todaysLongSessions() async {
    usageGranted = await screen.hasUsagePermission();
    if (!usageGranted) return [];
    final now = DateTime.now();
    final read = await screen.episodes(DateTime(now.year, now.month, now.day), now,
        minMinutes: reviewMinMinutes);
    return reviewSessions(read, now);
  }

  /// The log already saved for a session, if any.
  LogEntry? logForSession(String sessionId) =>
      logs.where((l) => l.draftId == sessionId).lastOrNull;

  TriggerLabel? labelForSession(String sessionId) =>
      labels.where((l) => l.sessionId == sessionId).lastOrNull;

  /// What to ask about [s]: the history's suggestion, and whether to show it
  /// (about 1 in 5 times it is hidden, to measure agreement).
  (Suggestion?, bool shown) reviewQuestion(DetectedSession s) {
    final sug = suggestTrigger(confirmations(logs), s.group, s.start.hour);
    return (sug, sug != null && !askBlind(_random));
  }

  /// Saves the user's answer for the worst session of the day: an episode
  /// log (no ratings asked) and its label. Then labels the rest of
  /// [today]'s sessions where the history is strong enough. Returns those
  /// inferred labels.
  List<TriggerLabel> answerReview({
    required DetectedSession worst,
    required Trigger answer,
    required Suggestion? suggestion,
    required bool shown,
    required List<DetectedSession> today,
  }) {
    final now = DateTime.now();
    final history = confirmations(logs); // before this answer is added
    final existing = logForSession(worst.id);
    final log = existing ??
        addLog(
          kind: EntryKind.episode,
          mood: 3,
          stress: 3,
          craving: 3,
          triggers: [answer],
          durationMinutes: worst.minutes.round(),
          draft: worst,
          source: 'review',
        );
    labels.add(TriggerLabel(
      id: _uuid.v4(),
      sessionId: worst.id,
      group: worst.group,
      start: worst.start,
      minutes: worst.minutes,
      source: LabelSource.user,
      answer: answer,
      suggested: existing == null ? suggestion?.trigger : null,
      suggestionShown: existing == null && shown,
      worst: true,
      logId: log.id,
      at: now,
    ));
    final inferred = inferLabels(
      sessions: today,
      history: history,
      done: {
        for (final l in labels) l.sessionId,
        for (final l in logs) if (l.draftId != null) l.draftId!,
      },
      newId: _uuid.v4,
      now: now,
    );
    labels.addAll(inferred);
    _changed();
    return inferred;
  }

  /// Agreement between the user's answers and the history's suggestions.
  AgreementStats get agreement => AgreementStats(labels);

  // ---------- Cloud database (Firestore) ----------

  /// The cloud store; null when this build has no Firebase project.
  CloudStore? cloud;
  bool get cloudAvailable => cloud != null;

  /// Signed-in participant code and account; null when not signed in.
  String? cloudCode;
  String? cloudUid;

  /// When this phone's participant agreed to uploading; nothing syncs before.
  DateTime? cloudConsentAt;
  DateTime? cloudLastSync;

  /// "collection/id" -> fingerprint of what the cloud holds.
  Map<String, String> cloudSynced = {};
  bool cloudBusy = false;
  String? cloudError;

  bool get cloudSignedIn => cloudUid != null;
  bool get cloudSyncing => cloudSignedIn && cloudConsentAt != null;

  /// One risk result per day, for history and the admin dashboard.
  List<RiskDay> riskDaily = [];

  void _recordRiskDay() {
    if (!features.hasData) return;
    final now = DateTime.now();
    final today = dateKey(now);
    riskDaily = [
      ...riskDaily.where((r) => r.date != today),
      RiskDay(
        date: today,
        level: risk.level.label,
        score: risk.score,
        model: risk.modelName,
        reasons: risk.reasons,
        computedAt: now,
      ),
    ];
    _save();
  }

  CloudData _cloudData() => CloudData(
        preferences: nudges,
        limitSuggestionDismissedAt: limitSuggestionDismissedAt,
        daily: usageDaily,
        hourly: usageHourly,
        logs: logs,
        blocks: blocks,
        facts: facts,
        notes: notes,
        nudges: nudgeEvents,
        risk: riskDaily,
        plans: plans,
        labels: labels,
        recapText: weeklySummary,
        recapAt: weeklySummaryAt,
      );

  /// Signs in with the participant code and PIN, then brings down anything
  /// the cloud has that this phone lacks (a new phone gets its history
  /// back). Nothing is uploaded until [cloudConsent]. Returns an error
  /// message, or null on success.
  Future<String?> cloudSignIn(String code, String pin) async {
    final store = cloud;
    if (store == null) return 'Cloud sync is not set up in this build.';
    if (!validCode(code)) return 'A code is 2 to 12 letters or digits, like P07.';
    cloudBusy = true;
    cloudError = null;
    notifyListeners();
    try {
      final uid = await store.signIn(code, pin);
      final restored = await CloudSync(store).pull(uid);
      final phone = _cloudData();
      final fresh = logs.where((l) => !l.synthetic).isEmpty && usageDaily.isEmpty;
      final m = mergeRestore(phone, restored.data);
      usageDaily = m.daily;
      usageHourly = m.hourly;
      logs = m.logs;
      blocks = m.blocks;
      facts = m.facts;
      notes = m.notes;
      nudgeEvents = m.nudges;
      riskDaily = m.risk;
      plans = m.plans;
      labels = m.labels;
      weeklySummary = m.recapText;
      weeklySummaryAt = m.recapAt;
      if (fresh && restored.preferences != null) {
        nudges = restored.preferences!;
        limitSuggestionDismissedAt = restored.dismissedAt ?? limitSuggestionDismissedAt;
        screen.pushSettings(nudges);
      }
      cloudSynced = fingerprintsAfterRestore(_cloudData(), restored.data);
      cloudCode = code.trim().toUpperCase();
      cloudUid = uid;
      cloudConsentAt = null;
      screen.pushSchedule(blocks);
      _pushHeadsUpPlan();
      _recompute();
      await _save();
      return null;
    } on CloudError catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not sign in: $e';
    } finally {
      cloudBusy = false;
      notifyListeners();
    }
  }

  /// The participant agreed on the consent screen: start syncing.
  Future<void> cloudConsent() async {
    cloudConsentAt = DateTime.now();
    await _save();
    notifyListeners();
    await cloudSyncNow();
  }

  /// Uploads what changed (no-op unless signed in and consented). Errors are
  /// kept for Settings; the phone copy is never affected.
  Future<void> cloudSyncNow() async {
    final store = cloud;
    if (store == null || !cloudSyncing || cloudBusy) return;
    cloudBusy = true;
    notifyListeners();
    try {
      final now = DateTime.now();
      final data = _cloudData();
      final r = await CloudSync(store).push(
        uid: cloudUid!,
        user: userDoc(
          code: cloudCode!,
          consentAt: cloudConsentAt!,
          appVersion: await screen.appVersion(),
          dataSchema: schemaVersion,
          data: data,
          now: now,
        ),
        data: data,
        synced: cloudSynced,
      ).timeout(const Duration(minutes: 1)); // offline: Firestore keeps the writes queued
      cloudSynced = r.fingerprints;
      cloudLastSync = now;
      cloudError = null;
      await _save();
    } catch (e) {
      cloudError = e is CloudError
          ? e.message
          : e is TimeoutException
              ? 'Waiting for internet. Changes will upload when you are online.'
              : 'Last sync failed: $e';
    } finally {
      cloudBusy = false;
      notifyListeners();
    }
  }

  Timer? _syncTimer;

  /// Uploads a little after changes settle, so typing a log is one upload.
  void _scheduleCloudSync() {
    if (!cloudSyncing) return;
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 10), () => unawaited(cloudSyncNow()));
  }

  /// Stops syncing. Data on the phone stays; data in the cloud stays until
  /// the researcher deletes it on request.
  Future<void> cloudSignOut() async {
    _syncTimer?.cancel();
    try {
      await cloud?.signOut();
    } catch (_) {}
    cloudCode = null;
    cloudUid = null;
    cloudConsentAt = null;
    cloudSynced = {};
    cloudError = null;
    await _save();
    notifyListeners();
  }

  // ---------- Calendar-aware nudge (D2) ----------

  /// Nudges shown and how they were answered. Stored as `nudge_events`
  /// (`nudges` already holds the warning settings).
  List<NudgeEvent> nudgeEvents = [];

  /// Merges what the notification buttons saved while the app was closed:
  /// nudges, answers, episodes, skipped classes, the 5-minute check.
  Future<void> _mergePending() async {
    final queue = await screen.takePending();
    if (queue.isEmpty) return;
    final m = applyPending(queue, logs: logs, nudges: nudgeEvents, blocks: blocks);
    // D4: answers tapped on a notification count for matching time plans.
    final known = logs.map((l) => l.id).toSet();
    for (final e in m.logs.where((l) => !known.contains(l.id))) {
      plans = countPlansForLog(plans, e);
    }
    logs = m.logs;
    nudgeEvents = m.nudges;
    final scheduleChanged = m.blocks.length != blocks.length ||
        [for (var i = 0; i < blocks.length; i++) i].any((i) => !identical(m.blocks[i], blocks[i]));
    blocks = m.blocks;
    if (scheduleChanged) screen.pushSchedule(blocks);
    _changed();
  }

  void updateNudges(void Function(NudgeSettings n) edit) {
    edit(nudges);
    screen.pushSettings(nudges);
    _changed();
  }

  void completeOnboarding(String name) {
    displayName = name.trim();
    onboarded = true;
    _changed();
  }

  void clearAll() {
    logs.clear();
    chat.clear();
    weeklySummary = null;
    weeklySummaryAt = null;
    facts.clear();
    pendingFacts.clear();
    plans.clear();
    labels.clear();
    notes.clear();
    pendingNotes.clear();
    riskDaily.clear();
    _changed();
  }

  /// Export v2 for analysis (E2, thesis 3.8): saved daily and hourly screen
  /// time, logs and nudges. No name, chat or API key.
  Future<String> exportJson() async => encodeExport(buildExport(
        now: DateTime.now(),
        appVersion: await screen.appVersion(),
        daily: usageDaily,
        hourly: usageHourly,
        logs: logs,
        nudges: [for (final n in nudgeEvents) n.toJson()],
        triggerLabels: [for (final l in labels) l.toJson()],
      ));

  /// Writes the export to a temporary file for the share sheet.
  Future<File> writeExportFile() async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${exportFileName(DateTime.now())}');
    return f.writeAsString(await exportJson(), flush: true);
  }

  /// Simulated records for prototyping/demos (thesis 3.4.6), flagged synthetic.
  void seedDemoData() {
    final rnd = Random(42);
    final now = DateTime.now();
    final profiles = [
      (Trigger.boredom, 14, 3, 2),
      (Trigger.stress, 21, 4, 4),
      (Trigger.lateNight, 0, 4, 3),
      (Trigger.avoidance, 16, 3, 4),
      (Trigger.urge, 10, 3, 2),
      (Trigger.reward, 22, 3, 2),
    ];
    for (var d = 13; d >= 0; d--) {
      final n = 1 + rnd.nextInt(d < 7 ? 4 : 3);
      for (var k = 0; k < n; k++) {
        final p = profiles[rnd.nextInt(profiles.length)];
        final day = now.subtract(Duration(days: d));
        var at = DateTime(day.year, day.month, day.day,
            (p.$2 + rnd.nextInt(3)) % 24, rnd.nextInt(60));
        if (p.$2 == 0) at = at.add(const Duration(days: 1));
        if (at.isAfter(now)) continue;
        logs.add(LogEntry(
          id: _uuid.v4(),
          timestamp: at,
          kind: EntryKind.episode,
          mood: (p.$3 - rnd.nextInt(2)).clamp(1, 5),
          stress: (p.$4 + rnd.nextInt(2)).clamp(1, 5),
          craving: 2 + rnd.nextInt(4),
          triggers: [p.$1],
          durationMinutes: 5 + rnd.nextInt(60),
          resisted: rnd.nextDouble() < 0.3,
          note: '',
          synthetic: true,
        ));
      }
    }
    _changed();
  }

  int get syntheticCount => logs.where((l) => l.synthetic).length;

  void removeSynthetic() {
    logs.removeWhere((l) => l.synthetic);
    _changed();
  }
}
