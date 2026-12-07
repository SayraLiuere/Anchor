import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/if_then_plan.dart';
import '../models/log_entry.dart';
import '../models/schedule_block.dart';
import '../services/app_state.dart';
import '../services/plans.dart';

/// If-then plans (D4, FR20-FR21): a simple list with add, edit, pause and
/// delete. Mira brings a plan up when its trigger is logged or its time
/// comes round.
class PlansScreen extends StatelessWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('If-then plans')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add),
        label: const Text('New plan'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Text(
            'Decide now what you will do when the urge comes. When you log that trigger, '
            'or the time comes round, Mira reminds you of your own plan.',
            style: t.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (s.plans.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.alt_route),
                title: Text('No plans yet'),
                subtitle: Text('For example: if I feel bored after class, then I\'ll take a short walk.'),
              ),
            ),
          for (final p in s.plans)
            Card(
              child: ListTile(
                leading: Icon(p.trigger?.icon ?? Icons.schedule),
                title: Text('${planCondition(p)},'),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('then I\'ll ${p.action}', style: t.textTheme.bodyMedium),
                    const SizedBox(height: 4),
                    Text(
                      p.timesOffered == 0
                          ? 'Not brought up yet'
                          : 'Brought up ${p.timesOffered}× · resisted ${p.timesHelped}×',
                      style: t.textTheme.bodySmall,
                    ),
                  ]),
                ),
                isThreeLine: true,
                trailing: Switch(
                  value: p.active,
                  onChanged: (v) => s.updatePlan(p.copyWith(active: v)),
                ),
                onTap: () => _edit(context, plan: p),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _edit(BuildContext context, {IfThenPlan? plan}) =>
    showDialog(context: context, builder: (_) => _PlanDialog(plan: plan));

class _PlanDialog extends StatefulWidget {
  const _PlanDialog({this.plan});

  final IfThenPlan? plan;

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  late bool _byTime = widget.plan?.isTimeWindow ?? false;
  late Trigger _trigger = widget.plan?.trigger ?? Trigger.boredom;
  late int _from = widget.plan?.fromHour ?? 22;
  late int _to = widget.plan?.toHour ?? 0;
  late BlockType? _block = widget.plan?.blockType;
  late final _action = TextEditingController(text: widget.plan?.action ?? '');

  static const _blockTypes = [BlockType.classBlock, BlockType.study, BlockType.work, BlockType.breakBlock];

  @override
  void dispose() {
    _action.dispose();
    super.dispose();
  }

  void _save() {
    final s = context.read<AppState>();
    final action = _action.text.trim();
    if (action.isEmpty) return;
    final p = widget.plan;
    if (p == null) {
      s.addPlan(
        trigger: _byTime ? null : _trigger,
        fromHour: _from,
        toHour: _to,
        blockType: _block,
        action: action,
      );
    } else {
      s.updatePlan(_byTime
          ? p.copyWith(fromHour: _from, toHour: _to, blockType: _block, clearBlockType: _block == null, action: action)
          : p.copyWith(trigger: _trigger, blockType: _block, clearBlockType: _block == null, action: action));
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    String hh(int h) => '${h.toString().padLeft(2, '0')}:00';
    Widget hourPicker(int value, ValueChanged<int> set) => DropdownButton<int>(
          value: value,
          items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text(hh(h)))],
          onChanged: (v) => setState(() => set(v!)),
        );
    return AlertDialog(
      title: Text(widget.plan == null ? 'New plan' : 'Edit plan'),
      scrollable: true,
      content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('If…', style: t.textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('A feeling'), icon: Icon(Icons.bolt)),
            ButtonSegment(value: true, label: Text('A time'), icon: Icon(Icons.schedule)),
          ],
          selected: {_byTime},
          onSelectionChanged: (v) => setState(() => _byTime = v.first),
        ),
        const SizedBox(height: 12),
        if (!_byTime)
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final tr in Trigger.values.where((x) => x != Trigger.other))
              ChoiceChip(
                avatar: Icon(tr.icon, size: 18),
                label: Text(tr.label),
                selected: _trigger == tr,
                onSelected: (_) => setState(() => _trigger = tr),
              ),
          ])
        else
          Row(children: [
            const Text('From '),
            hourPicker(_from, (v) => _from = v),
            const Text('  to '),
            hourPicker(_to, (v) => _to = v),
          ]),
        const SizedBox(height: 12),
        DropdownButtonFormField<BlockType?>(
          value: _block,
          decoration: const InputDecoration(labelText: 'Only during'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Any time')),
            for (final b in _blockTypes) DropdownMenuItem(value: b, child: Text(b.label)),
          ],
          onChanged: (v) => setState(() => _block = v),
        ),
        const SizedBox(height: 16),
        Text('…then I\'ll', style: t.textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('plan-action'),
          controller: _action,
          maxLength: 80,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(hintText: 'take a short walk'),
          onChanged: (_) => setState(() {}),
        ),
      ]),
      actions: [
        if (widget.plan != null)
          TextButton(
            onPressed: () {
              context.read<AppState>().deletePlan(widget.plan!.id);
              Navigator.pop(context);
            },
            child: const Text('Delete'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _action.text.trim().isEmpty ? null : _save, child: const Text('Save')),
      ],
    );
  }
}
