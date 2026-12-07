import '../models/if_then_plan.dart';
import '../models/log_entry.dart';
import '../models/schedule_block.dart';
import 'chat_context.dart' show PromptScrubber;

/// If-then plans (D4, FR20-FR21, thesis 3.5.9).

/// At most this many plans go into one prompt.
const maxPlansInPrompt = 2;

/// Active plans that fit this moment: a trigger plan when one of [triggers]
/// was just logged, a time plan when [now]'s hour is in its window; a
/// plan tied to a block type only during (or for a log made in) that kind
/// of block. Trigger plans come first, as the closer match.
List<IfThenPlan> matchingPlans(
  List<IfThenPlan> plans, {
  required DateTime now,
  Iterable<Trigger> triggers = const [],
  BlockType? blockType,
}) {
  final t = triggers.toSet();
  bool blockOk(IfThenPlan p) => p.blockType == null || p.blockType == blockType;
  return [
    ...plans.where((p) => p.active && blockOk(p) && p.trigger != null && t.contains(p.trigger)),
    ...plans.where((p) => p.active && blockOk(p) && p.isTimeWindow && p.coversHour(now.hour)),
  ].take(maxPlansInPrompt).toList();
}

/// Plans for a log: matched on its triggers, the hour it happened and the
/// block it was in.
List<IfThenPlan> plansForLog(List<IfThenPlan> plans, LogEntry e) => matchingPlans(
      plans,
      now: e.timestamp,
      triggers: e.triggers,
      blockType: e.blockType == null ? null : BlockType.fromId(e.blockType),
    );

/// "If I feel bored during class" / "If it's between 22:00 and 01:00".
String planCondition(IfThenPlan p) {
  final when = p.trigger != null
      ? switch (p.trigger!) {
          Trigger.boredom => 'I feel bored',
          Trigger.stress => 'I feel stressed',
          Trigger.avoidance => "I'm avoiding something",
          Trigger.reward => 'I want a little reward',
          Trigger.lateNight => "it's late at night",
          Trigger.urge => 'a notification pulls me in',
          Trigger.other => 'the urge hits',
        }
      : "it's between ${_hh(p.fromHour!)} and ${_hh(p.toHour!)}";
  final during = p.blockType == null ? '' : ' during ${p.blockType!.label.toLowerCase()}';
  return 'If $when$during';
}

String _hh(int h) => '${h.toString().padLeft(2, '0')}:00';

/// What Mira is told (ground rule 3): the condition in fixed words and the
/// user's action passed through the scrubber, so names typed in it are
/// replaced.
List<Map<String, String>> plansForPrompt(List<IfThenPlan> plans, PromptScrubber scrubber) => [
      for (final p in plans) {'if': planCondition(p), 'then': scrubber.scrub(p.action)},
    ];

/// Counts for a saved log: every matching plan was offered once; it helped
/// when the urge was resisted. Unmatched plans are returned unchanged.
List<IfThenPlan> countPlansForLog(List<IfThenPlan> plans, LogEntry e) {
  final hit = plansForLog(plans, e).map((p) => p.id).toSet();
  final helped = e.kind == EntryKind.episode && e.resisted;
  return [
    for (final p in plans)
      hit.contains(p.id)
          ? p.copyWith(timesOffered: p.timesOffered + 1, timesHelped: p.timesHelped + (helped ? 1 : 0))
          : p,
  ];
}
