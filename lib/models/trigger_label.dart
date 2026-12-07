import 'log_entry.dart';

/// Who decided a session's trigger (D5).
enum LabelSource {
  /// The user picked it in the evening review.
  user,

  /// Saved automatically: the user had confirmed the same trigger for this
  /// app group and hour (±1) at least 3 times before.
  inferred,
}

/// The trigger for one long session, from the evening review (D5, FR28-FR29).
/// Stored as `trigger_labels`. Only ever a trigger: never mood or stress.
///
/// [suggested] is what the history suggested (null when there was no history
/// to go on) and [suggestionShown] whether the user saw it. Sessions asked
/// without the suggestion (about 1 in 5) measure agreement: did the user pick
/// the same trigger on their own?
class TriggerLabel {
  TriggerLabel({
    required this.id,
    required this.sessionId,
    required this.group,
    required this.start,
    required this.minutes,
    required this.source,
    required this.answer,
    this.suggested,
    this.suggestionShown = false,
    this.worst = false,
    this.logId,
    DateTime? at,
  }) : at = at ?? DateTime.now();

  final String id;

  /// "package@startMillis", the same id as the drafted session.
  final String sessionId;

  /// App group (social, video, games); never the app's name.
  final String group;
  final DateTime start;
  final double minutes;
  final LabelSource source;
  final Trigger answer;
  final Trigger? suggested;
  final bool suggestionShown;

  /// The session the user tapped as the worst of the day.
  final bool worst;

  /// The episode log saved for this session, if any.
  final String? logId;
  final DateTime at;

  /// True when there was a suggestion and the final answer matches it.
  bool? get agreed => suggested == null ? null : suggested == answer;

  Map<String, dynamic> toJson() => {
        'id': id,
        'session_id': sessionId,
        'group': group,
        'start': toOffsetIso(start),
        'minutes': minutes,
        'source': source.name,
        'answer': answer.name,
        if (suggested != null) 'suggested': suggested!.name,
        'suggestion_shown': suggestionShown,
        'worst': worst,
        if (logId != null) 'log_id': logId,
        'at': toOffsetIso(at),
      };

  /// Null for a record with an unknown trigger or source.
  static TriggerLabel? fromJson(Map<String, dynamic> j) {
    final answer = Trigger.values.asNameMap()[j['answer']];
    final source = LabelSource.values.asNameMap()[j['source']];
    if (answer == null || source == null) return null;
    return TriggerLabel(
      id: j['id'] as String,
      sessionId: j['session_id'] as String,
      group: j['group'] as String,
      start: parseTimestamp(j['start'] as String),
      minutes: (j['minutes'] as num).toDouble(),
      source: source,
      answer: answer,
      suggested: Trigger.values.asNameMap()[j['suggested']],
      suggestionShown: j['suggestion_shown'] as bool? ?? false,
      worst: j['worst'] as bool? ?? false,
      logId: j['log_id'] as String?,
      at: j['at'] == null ? null : parseTimestamp(j['at'] as String),
    );
  }
}
