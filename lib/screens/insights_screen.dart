import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/log_entry.dart';
import '../services/app_state.dart';
import '../services/risk_model.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';

/// Weekly recap + simple dashboards (FR5, FR6, thesis 4.9).
class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = s.features;
    final t = Theme.of(context);

    // Episodes by hour block over the window.
    final start = DateTime.now().subtract(Duration(days: f.windowDays));
    final blocks = List<int>.filled(6, 0); // 4-hour blocks
    for (final l in s.logs) {
      if (l.kind == EntryKind.episode && l.timestamp.isAfter(start)) {
        blocks[l.timestamp.hour ~/ 4]++;
      }
    }

    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final now = DateTime.now();
    final from = now.subtract(Duration(days: f.windowDays - 1));
    final range = from.month == now.month
        ? '${from.day}–${DateFormat('d MMM').format(now)}'
        : '${DateFormat('d MMM').format(from)} – ${DateFormat('d MMM').format(now)}';
    Widget card(Widget child) => Card(
          margin: EdgeInsets.zero,
          child: Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 14), child: child),
        );
    const gap = SizedBox(height: 14);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          children: [
            Text(
              'LAST ${f.windowDays} DAYS · ${range.toUpperCase()}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.6,
                color: dark ? Sea.mist : x.label,
              ),
            ),
            const SizedBox(height: 2),
            Text('Insights', style: t.textTheme.headlineMedium?.copyWith(fontSize: 28)),
            gap,

            // Weekly recap from the LLM
            card(Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const ExcludeSemantics(child: MiraAvatar(size: 22, mood: PetMood.calm)),
                  const SizedBox(width: 8),
                  const Expanded(child: SectionLabel("Mira's weekly recap")),
                  TextButton.icon(
                    onPressed: s.companionTyping ? null : () => s.generateWeeklySummary(),
                    icon: s.companionTyping
                        ? const SizedBox(
                            width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome, size: 16),
                    label: Text(s.weeklySummary == null ? 'Generate' : 'Refresh'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      backgroundColor: dark ? const Color(0x2E8CC7D1) : x.inset,
                      foregroundColor: dark ? Sea.foam : Sea.reef,
                      textStyle: const TextStyle(fontFamily: 'Nunito', fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                if (s.weeklySummary != null) ...[
                  DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 14, height: 1.5),
                    child: RecapText(s.weeklySummary!),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Written ${DateFormat('EEE d MMM, h:mm a').format(s.weeklySummaryAt!)}',
                    style: TextStyle(fontSize: 11, color: x.muted),
                  ),
                ] else
                  Text('Ask Mira to look back on your week.',
                      style: TextStyle(fontSize: 14, color: x.muted)),
              ],
            )),
            gap,

            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, (value, label, gold)) in [
                  (f.episodesPerDay.toStringAsFixed(1), 'Episodes / day', false),
                  ('${(f.lateNightRatio * 100).round()}%', 'Late-night share', false),
                  ('${(f.resistRate * 100).round()}%', 'Urges resisted', true),
                  (f.meanStress == 0 ? '–' : f.meanStress.toStringAsFixed(1), 'Avg stress /5', false),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _MiniStat(value: value, label: label, gold: gold)),
                ],
              ]),
            ),
            gap,

            card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionLabel(
                'Episodes per day',
                trailing: Text(
                  'avg ${f.episodesPerDay.toStringAsFixed(1)}',
                  style: TextStyle(fontSize: 11, color: x.muted),
                ),
              ),
              const SizedBox(height: 12),
              _BarChart(
                values: f.dailyEpisodes,
                labels: List.generate(f.windowDays, (i) {
                  final d = now.subtract(Duration(days: f.windowDays - 1 - i));
                  return DateFormat('E').format(d).substring(0, 1);
                }),
                names: List.generate(f.windowDays, (i) {
                  final d = now.subtract(Duration(days: f.windowDays - 1 - i));
                  return DateFormat('EEEE').format(d);
                }),
                average: f.episodesPerDay,
              ),
            ])),
            gap,

            card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SectionLabel('When it happens'),
              const SizedBox(height: 12),
              _BarChart(
                values: blocks,
                labels: const ['12a', '4a', '8a', '12p', '4p', '8p'],
                names: const [
                  'Midnight to 4 am',
                  '4 to 8 am',
                  '8 am to noon',
                  'Noon to 4 pm',
                  '4 to 8 pm',
                  '8 pm to midnight',
                ],
              ),
            ])),
            gap,

            card(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SectionLabel('Top triggers'),
              const SizedBox(height: 10),
              f.triggerCounts.isEmpty
                  ? Text('No triggers logged this week.',
                      style: TextStyle(fontSize: 14, color: x.muted))
                  : _TriggerBubbles(counts: f.triggerCounts),
            ])),
            gap,

            card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionLabel('How the risk is estimated'),
              const SizedBox(height: 8),
              Text(
                'Current model: ${s.risk.modelName}. Score ${(s.risk.score * 100).round()}/100 → '
                '${s.risk.level.label}. Indicators come only from what you log '
                '(episodes per day, late-night share, urge and stress levels, '
                'notification-driven episodes, and how often you resist). '
                'This is an estimate for reflection, not a diagnosis.',
                style: TextStyle(fontSize: 13, height: 1.45, color: x.muted),
              ),
            ])),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label, this.gold = false});

  final String value;
  final String label;
  final bool gold;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? const Color(0x990F4C5C) : x.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: dark ? const Color(0x268CC7D1) : x.cardBorder),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'Fredoka',
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: gold ? (dark ? Sea.gold : const Color(0xFF9A6B1E)) : null,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10, height: 1.25, color: x.muted),
        ),
      ]),
    );
  }
}

/// Round-topped bars; the busiest one is gold. An optional dashed line
/// marks the average.
class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.values,
    required this.labels,
    required this.names,
    this.average,
  });

  final List<int> values;
  final List<String> labels;
  final List<String> names;
  final double? average;

  static const _barMax = 84.0;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final maxV = values.fold(1, (a, b) => a > b ? a : b);
    final top = values.every((v) => v == 0) ? -1 : values.indexOf(maxV);
    final hi = dark ? Sea.gold : const Color(0xFFC98F35);
    final avg = average;
    final bars = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(values.length, (i) {
        final frac = values[i] / maxV;
        final isTop = i == top;
        return Expanded(
          child: Semantics(
            label: '${names[i]}: ${values[i]}',
            excludeSemantics: true,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: frac),
                duration: const Duration(milliseconds: 600),
                builder: (_, v, __) => Container(
                  width: 22,
                  height: 6 + (_barMax - 6) * v,
                  decoration: BoxDecoration(
                    color: values[i] == 0 ? x.inset : (isTop ? hi : Sea.shallows),
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                labels[i],
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isTop ? FontWeight.w800 : FontWeight.w400,
                  color: isTop ? hi : x.muted,
                ),
              ),
            ]),
          ),
        );
      }),
    );
    if (avg == null || avg <= 0) return bars;
    return Stack(children: [
      bars,
      Positioned(
        left: 0,
        right: 0,
        top: _barMax - (6 + (_barMax - 6) * (avg / maxV).clamp(0, 1)),
        child: CustomPaint(
          size: const Size.fromHeight(1.5),
          painter: _DashPainter(dark ? const Color(0x598CC7D1) : const Color(0x591A6676)),
        ),
      ),
    ]);
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, 0), Offset(x + 5, 0), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// The top three triggers as bubbles sized by their share; any others are
/// listed underneath.
class _TriggerBubbles extends StatelessWidget {
  const _TriggerBubbles({required this.counts});

  final Map<Trigger, int> counts;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = sorted.fold(0, (a, e) => a + e.value);
    final top = sorted.take(3).toList();
    final rest = sorted.skip(3).toList();
    final styles = [
      (fill: Sea.shallows, ink: dark ? Sea.abyss : Colors.white, ring: null),
      (fill: Sea.reef, ink: Sea.sand, ring: null),
      (fill: Colors.transparent, ink: dark ? Sea.sand : Sea.reef, ring: dark ? Sea.surface : Sea.reef),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, c) {
        // Biggest bubble fills about a third of the row.
        final big = (c.maxWidth / 3).clamp(72.0, 112.0);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (final (i, e) in top.indexed)
              Builder(builder: (_) {
                final share = e.value / total;
                final d = big * (0.62 + 0.38 * (e.value / top.first.value));
                final st = styles[i];
                return Semantics(
                  label: '${e.key.label} ${(share * 100).round()} percent',
                  excludeSemantics: true,
                  child: Container(
                    width: d,
                    height: d,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: st.fill,
                      border: st.ring == null ? null : Border.all(color: st.ring!, width: 2),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('${(share * 100).round()}%',
                            style: TextStyle(
                                fontFamily: 'Fredoka',
                                fontSize: i == 0 ? 24 : 20,
                                fontWeight: FontWeight.w600,
                                color: st.ink)),
                        Text(e.key.label,
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w800, color: st.ink)),
                      ]),
                    ),
                  ),
                );
              }),
          ],
        );
      }),
      if (rest.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(
          'Also: ${rest.map((e) => '${e.key.label} ${(e.value / total * 100).round()}%').join(' · ')}',
          style: TextStyle(fontSize: 12, color: x.muted),
        ),
      ],
    ]);
  }
}

/// Renders the professional recap, bolding its section headings.
class RecapText extends StatelessWidget {
  const RecapText(this.text, {super.key});

  final String text;

  static final _heading =
      RegExp(r'^\**#*\s*(Overview|Patterns|Suggestions)\s*:?\**\s*$', caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in text.split('\n'))
          if (_heading.hasMatch(line.trim()))
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 2),
              child: Text(_heading.firstMatch(line.trim())!.group(1)!,
                  style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            )
          else if (line.trim().isNotEmpty)
            Text(line.replaceAll('**', '').replaceFirst(RegExp(r'^\s*[-*]\s+'), '•  ')),
      ],
    );
  }
}
