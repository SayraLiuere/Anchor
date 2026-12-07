import 'log_entry.dart';
import 'schedule_block.dart';

/// An if-then plan (D4, FR20-FR21, thesis 3.5.9): "If I'm bored (or: between
/// 22:00 and 00:00) [during class], then I'll (action)". Stored as `plans`.
class IfThenPlan {
  IfThenPlan({
    required this.id,
    this.trigger,
    this.fromHour,
    this.toHour,
    this.blockType,
    required this.action,
    this.active = true,
    this.timesOffered = 0,
    this.timesHelped = 0,
    DateTime? createdAt,
  })  : assert(trigger != null || (fromHour != null && toHour != null)),
        createdAt = createdAt ?? DateTime.now();

  final String id;

  /// Either a trigger, or a time window [fromHour, toHour) that may cross
  /// midnight (22 to 1 means 22:00-01:00).
  final Trigger? trigger;
  final int? fromHour, toHour;

  /// Only during this kind of block (class, study, ...); null for any time.
  final BlockType? blockType;

  /// What the user will do instead, in their own words.
  final String action;
  final bool active;

  /// How often a matching log came in (the plan was brought up), and how
  /// often that log was a resisted urge.
  final int timesOffered, timesHelped;
  final DateTime createdAt;

  bool get isTimeWindow => trigger == null;

  /// True when [hour] is inside the window (crossing midnight is fine).
  bool coversHour(int hour) {
    if (fromHour == null || toHour == null) return false;
    if (fromHour == toHour) return true; // a whole day
    return fromHour! < toHour! ? hour >= fromHour! && hour < toHour! : hour >= fromHour! || hour < toHour!;
  }

  IfThenPlan copyWith({
    Trigger? trigger,
    int? fromHour,
    int? toHour,
    BlockType? blockType,
    bool clearBlockType = false,
    String? action,
    bool? active,
    int? timesOffered,
    int? timesHelped,
  }) {
    final toTrigger = trigger != null;
    final toWindow = fromHour != null || toHour != null;
    return IfThenPlan(
      id: id,
      trigger: toWindow ? null : (trigger ?? this.trigger),
      fromHour: toTrigger ? null : (fromHour ?? this.fromHour),
      toHour: toTrigger ? null : (toHour ?? this.toHour),
      blockType: clearBlockType ? null : (blockType ?? this.blockType),
      action: action ?? this.action,
      active: active ?? this.active,
      timesOffered: timesOffered ?? this.timesOffered,
      timesHelped: timesHelped ?? this.timesHelped,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (trigger != null) 'trigger': trigger!.name,
        if (fromHour != null) 'from_hour': fromHour,
        if (toHour != null) 'to_hour': toHour,
        if (blockType != null) 'block_type': blockType!.id,
        'action': action,
        'active': active,
        'times_offered': timesOffered,
        'times_helped': timesHelped,
        'created_at': toOffsetIso(createdAt),
      };

  /// Null for a record that names neither a known trigger nor a window.
  static IfThenPlan? fromJson(Map<String, dynamic> j) {
    final trigger = Trigger.values.asNameMap()[j['trigger']];
    final from = (j['from_hour'] as num?)?.toInt();
    final to = (j['to_hour'] as num?)?.toInt();
    if (trigger == null && (from == null || to == null)) return null;
    return IfThenPlan(
      id: j['id'] as String,
      trigger: trigger,
      fromHour: trigger == null ? from : null,
      toHour: trigger == null ? to : null,
      blockType: j['block_type'] == null ? null : BlockType.fromId(j['block_type'] as String),
      action: j['action'] as String? ?? '',
      active: j['active'] as bool? ?? true,
      timesOffered: (j['times_offered'] as num?)?.toInt() ?? 0,
      timesHelped: (j['times_helped'] as num?)?.toInt() ?? 0,
      createdAt: j['created_at'] == null ? null : parseTimestamp(j['created_at'] as String),
    );
  }
}
