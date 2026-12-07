import 'timestamps.dart';

/// A nudge the phone showed, and what the user did with it (D2; D3 adds
/// the one-tap answers and fills the follow-up numbers). Stored as
/// `nudges` and exported in Export v2's nudges[].
class NudgeEvent {
  NudgeEvent({
    required this.id,
    required this.firedAt,
    required this.type,
    this.group,
    this.blockType,
    this.response,
    this.respondedAt,
    this.leftWithin5min,
    this.leftWithin10min,
    this.minutesNext30,
  });

  final String id;
  final DateTime firedAt;

  /// `calendar`, `calendar_followup` (D2); `limit`, `session`, `heads_up` (D3).
  final String type;

  /// App group being used (social, video, games); never the app's name.
  final String? group;
  final String? blockType;

  /// `no_class`, `in_class`, `on_break` (D2); `stopped`, `kept_going` (D3);
  /// null when not answered.
  final String? response;
  final DateTime? respondedAt;

  /// After "I'm in class": had the user left the app 5 minutes later?
  final bool? leftWithin5min;

  /// D3 follow-up, filled 30 minutes later: had the user left the app in
  /// front within 10 minutes (null when no app was in front), and minutes
  /// of social, video and games in the 30 minutes after the nudge.
  final bool? leftWithin10min;
  final double? minutesNext30;

  NudgeEvent copyWith({
    String? response,
    DateTime? respondedAt,
    bool? leftWithin5min,
    bool? leftWithin10min,
    double? minutesNext30,
  }) =>
      NudgeEvent(
        id: id,
        firedAt: firedAt,
        type: type,
        group: group,
        blockType: blockType,
        response: response ?? this.response,
        respondedAt: respondedAt ?? this.respondedAt,
        leftWithin5min: leftWithin5min ?? this.leftWithin5min,
        leftWithin10min: leftWithin10min ?? this.leftWithin10min,
        minutesNext30: minutesNext30 ?? this.minutesNext30,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'fired_at': toOffsetIso(firedAt),
        'type': type,
        if (group != null) 'group': group,
        if (blockType != null) 'block_type': blockType,
        'response': response,
        if (respondedAt != null) 'responded_at': toOffsetIso(respondedAt!),
        if (leftWithin5min != null) 'left_within_5min': leftWithin5min,
        if (leftWithin10min != null) 'left_within_10min': leftWithin10min,
        if (minutesNext30 != null) 'minutes_next_30': minutesNext30,
      };

  factory NudgeEvent.fromJson(Map<String, dynamic> j) => NudgeEvent(
        id: j['id'] as String,
        firedAt: parseTimestamp(j['fired_at'] as String),
        type: j['type'] as String? ?? 'unknown',
        group: j['group'] as String?,
        blockType: j['block_type'] as String?,
        response: j['response'] as String?,
        respondedAt: j['responded_at'] == null ? null : parseTimestamp(j['responded_at'] as String),
        leftWithin5min: j['left_within_5min'] as bool?,
        leftWithin10min: j['left_within_10min'] as bool?,
        minutesNext30: (j['minutes_next_30'] as num?)?.toDouble(),
      );
}
