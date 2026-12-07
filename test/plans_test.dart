import 'package:flutter_test/flutter_test.dart';
import 'package:psu_second_brain/models/if_then_plan.dart';
import 'package:psu_second_brain/models/log_entry.dart';
import 'package:psu_second_brain/models/schedule_block.dart';
import 'package:psu_second_brain/services/chat_context.dart';
import 'package:psu_second_brain/services/companion_ai.dart';
import 'package:psu_second_brain/services/features.dart';
import 'package:psu_second_brain/services/plans.dart';
import 'package:psu_second_brain/services/risk_model.dart';

final bored = IfThenPlan(id: 'b', trigger: Trigger.boredom, action: 'Take a short walk with Aisyah');
final night = IfThenPlan(id: 'n', fromHour: 22, toHour: 1, action: 'put the phone on the charger');
final classStress =
    IfThenPlan(id: 'c', trigger: Trigger.stress, blockType: BlockType.classBlock, action: 'breathe for a minute');
final paused = IfThenPlan(id: 'p', trigger: Trigger.boredom, action: 'read', active: false);
final all = [bored, night, classStress, paused];

LogEntry log({List<Trigger> triggers = const [], DateTime? at, String? block, bool resisted = false,
        EntryKind kind = EntryKind.episode}) =>
    LogEntry(id: 'l', timestamp: at ?? DateTime(2026, 12, 7, 15), kind: kind, mood: 3, stress: 3, craving: 3,
        triggers: triggers, resisted: resisted, blockType: block);

void main() {
  group('matching', () {
    test('a logged trigger brings up its plan; paused plans never come up', () {
      expect(plansForLog(all, log(triggers: [Trigger.boredom])).map((p) => p.id), ['b']);
    });

    test('time windows can cross midnight', () {
      expect(night.coversHour(23), isTrue);
      expect(night.coversHour(0), isTrue);
      expect(night.coversHour(1), isFalse);
      expect(night.coversHour(21), isFalse);
      expect(plansForLog(all, log(at: DateTime(2026, 12, 7, 23, 30))).map((p) => p.id), ['n']);
    });

    test('a plan tied to class only counts for a log made in class', () {
      expect(plansForLog(all, log(triggers: [Trigger.stress])), isEmpty);
      expect(plansForLog(all, log(triggers: [Trigger.stress], block: 'class')).map((p) => p.id), ['c']);
      expect(plansForLog(all, log(triggers: [Trigger.stress], block: 'study')), isEmpty);
    });

    test('trigger plans come before time plans, at most two', () {
      final more = [night, bored, IfThenPlan(id: 'b2', trigger: Trigger.boredom, action: 'stretch')];
      final m = plansForLog(more, log(triggers: [Trigger.boredom], at: DateTime(2026, 12, 7, 23)));
      expect(m.map((p) => p.id), ['b', 'b2']);
    });

    test('in chat, plans for the current hour and block', () {
      expect(matchingPlans(all, now: DateTime(2026, 12, 7, 22, 15)).map((p) => p.id), ['n']);
      expect(matchingPlans(all, now: DateTime(2026, 12, 7, 15), blockType: BlockType.classBlock), isEmpty);
    });
  });

  group('counts', () {
    test('a matching log is "brought up"; a resisted one also "helped"', () {
      var plans = countPlansForLog(all, log(triggers: [Trigger.boredom]));
      plans = countPlansForLog(plans, log(triggers: [Trigger.boredom], resisted: true));
      plans = countPlansForLog(plans, log(triggers: [Trigger.avoidance]));
      final b = plans.firstWhere((p) => p.id == 'b');
      expect((b.timesOffered, b.timesHelped), (2, 1));
      expect(plans.firstWhere((p) => p.id == 'p').timesOffered, 0);
      expect(plans.firstWhere((p) => p.id == 'n').timesOffered, 0);
    });

    test('a check-in is never counted as resisting', () {
      final plans = countPlansForLog(all, log(triggers: [Trigger.boredom], kind: EntryKind.checkIn, resisted: true));
      final b = plans.firstWhere((p) => p.id == 'b');
      expect((b.timesOffered, b.timesHelped), (1, 0));
    });
  });

  group('storage', () {
    test('plans round-trip through JSON', () {
      for (final p in all) {
        expect(IfThenPlan.fromJson(p.toJson())!.toJson(), p.toJson());
      }
      expect(classStress.toJson()['block_type'], 'class');
      expect(night.toJson().containsKey('trigger'), isFalse);
    });

    test('records with neither a known trigger nor a window are skipped', () {
      expect(IfThenPlan.fromJson({'id': 'x', 'trigger': 'something_new', 'action': 'a'}), isNull);
      expect(IfThenPlan.fromJson({'id': 'x', 'action': 'a'}), isNull);
    });

    test('switching a plan from a trigger to a time clears the trigger', () {
      final p = bored.copyWith(fromHour: 20, toHour: 21);
      expect((p.trigger, p.fromHour, p.toHour, p.isTimeWindow), (null, 20, 21, true));
      final q = p.copyWith(trigger: Trigger.stress);
      expect((q.trigger, q.fromHour, q.isTimeWindow), (Trigger.stress, null, false));
    });
  });

  group('what Mira is told', () {
    test('fixed wording for the condition, the action scrubbed of names', () {
      final sent = plansForPrompt([bored, classStress, night], PromptScrubber(displayName: 'Aisyah'));
      expect(sent[0], {'if': 'If I feel bored', 'then': 'Take a short walk with the user'});
      expect(sent[1]['if'], 'If I feel stressed during class');
      expect(sent[2]['if'], "If it's between 22:00 and 01:00");
    });

    test('the plan reaches the prompt', () {
      final (system, _) = CompanionAI.chatPrompt(
        userText: 'I just logged a phone episode (boredom), about 20 min.',
        context: {'my_plans_for_now': plansForPrompt([bored], PromptScrubber())},
        history: const [],
      );
      expect(system, contains('my_plans_for_now'));
      expect(system, contains('Take a short walk'));
    });

    test('offline, Mira recalls the plan in her own words', () async {
      final ai = CompanionAI(proxyUrl: '');
      final r = await ai.reply(
        userText: 'I just logged a phone episode (boredom), about 20 min. Mood 3/5, stress 3/5, urge 3/5.',
        features: BehaviourFeatures.fromLogs(const <LogEntry>[], now: DateTime(2026, 12, 7)),
        risk: RiskResult(RiskLevel.low, 0.1, [], 'h'),
        history: const [],
        context: {'my_plans_for_now': plansForPrompt([bored], PromptScrubber())},
      );
      expect(r.text, contains("Remember your plan? You said if you feel bored, you'd take a short walk"));
    });
  });
}
