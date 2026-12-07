import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/log_entry.dart';
import '../services/app_state.dart';
import '../services/risk_model.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';

/// Memory-style timeline of all logs (FR3, FR6, thesis 4.9).
class MemoryScreen extends StatefulWidget {
  const MemoryScreen({super.key});

  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen> {
  Trigger? _filter;

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('EEEE, d MMM').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final logs = _filter == null
        ? s.logs
        : s.logs.where((l) => l.triggers.contains(_filter)).toList();

    final groups = <String, List<LogEntry>>{};
    for (final l in logs) {
      groups.putIfAbsent(_dayLabel(l.timestamp), () => []).add(l);
    }

    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  '${s.logs.length} ${s.logs.length == 1 ? 'THING' : 'THINGS'} REMEMBERED',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                    color: dark ? Sea.mist : x.label,
                  ),
                ),
                const SizedBox(height: 2),
                Text('Memory', style: t.textTheme.headlineMedium?.copyWith(fontSize: 28)),
              ]),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                children: [
                  for (final (tr, label) in [
                    (null, 'All'),
                    for (final tr in Trigger.values) (tr, tr.label),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        showCheckmark: false,
                        selected: _filter == tr,
                        onSelected: (_) => setState(() => _filter = tr),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: logs.isEmpty
                  ? Center(
                      child: Text('Nothing remembered yet.',
                          style: t.textTheme.bodyMedium?.copyWith(color: x.muted)),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        for (final g in groups.entries) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Expanded(child: SectionLabel(g.key)),
                                Text(
                                  '${g.value.length} ${g.value.length == 1 ? 'entry' : 'entries'}',
                                  style: TextStyle(fontSize: 12, color: x.muted),
                                ),
                              ],
                            ),
                          ),
                          ...g.value.map((e) => _MemoryTile(entry: e)),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemoryTile extends StatelessWidget {
  const _MemoryTile({required this.entry});

  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final e = entry;
    final isEp = e.kind == EntryKind.episode;
    final accent = !isEp
        ? (dark ? Sea.surface : Sea.shallows)
        : e.resisted
            ? riskColor(RiskLevel.low)
            : riskColor(e.craving >= 4 ? RiskLevel.high : RiskLevel.medium);

    return Dismissible(
      key: ValueKey(e.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: t.colorScheme.error),
      ),
      confirmDismiss: (_) => showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Forget this entry?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Forget')),
          ],
        ),
      ),
      onDismissed: (_) => context.read<AppState>().deleteLog(e.id),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: x.inset, spreadRadius: 4)],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(DateFormat('h:mm a').format(e.timestamp),
                      style: t.textTheme.titleMedium?.copyWith(
                          fontFamily: 'Fredoka', fontSize: 17, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      !isEp
                          ? 'Check-in'
                          : e.resisted
                              ? 'Resisted urge'
                              : '${e.durationMinutes} min episode',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: x.muted),
                    ),
                  ),
                  if (e.synthetic)
                    Text('demo', style: TextStyle(fontSize: 11, color: x.muted)),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if (e.appLabel != null)
                    _Tag(icon: Icons.auto_awesome, text: e.appLabel!),
                  ...e.triggers.map((tr) => _Tag(text: tr.label)),
                  // Answered on a notification (D2, D3) or in the evening
                  // review (D5): no ratings were asked.
                  if (e.nudgeId != null)
                    const _Tag(icon: Icons.notifications_outlined, text: 'from a nudge')
                  else if (e.source == 'review')
                    const _Tag(icon: Icons.nights_stay_outlined, text: 'evening review')
                  else ...[
                    _Tag(text: 'mood ${e.mood}'),
                    _Tag(text: 'stress ${e.stress}'),
                    _Tag(text: 'urge ${e.craving}'),
                  ],
                ]),
                if (e.note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('"${e.note}"',
                      style: TextStyle(
                          fontSize: 13,
                          fontStyle: FontStyle.italic,
                          color: dark ? const Color(0xFFE3F2F4) : t.colorScheme.onSurface)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({this.icon, required this.text});

  final IconData? icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Sea.mist : Sea.reef;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: dark ? const Color(0x73061A24) : x.inset,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: ink), const SizedBox(width: 4)],
        Flexible(
          child: Text(text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ink)),
        ),
      ]),
    );
  }
}
