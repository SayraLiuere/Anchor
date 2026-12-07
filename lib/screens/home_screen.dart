import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/log_entry.dart';
import '../services/app_state.dart';
import '../services/baseline.dart';
import '../services/risk_model.dart';
import '../services/screen_time.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';
import 'log_screen.dart';
import 'screen_time_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _petLine;
  final _rnd = Random();

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return 'Still up';
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String _companionLine(AppState s) {
    if (_petLine != null) return _petLine!;
    final lastMira = s.chat.lastWhere((m) => !m.fromUser,
        orElse: () => ChatMessage(fromUser: false, text: ''));
    if (lastMira.text.isNotEmpty &&
        DateTime.now().difference(lastMira.at).inHours < 3) {
      return lastMira.text;
    }
    final t = s.todayUsage;
    if (t != null && t.socialMinutes + t.videoMinutes >= 120) {
      return "${formatMinutes(t.socialMinutes + t.videoMinutes)} of scrolling today already… wanna play with me instead? 🐾";
    }
    if (!s.features.hasData) {
      return "Hi hi! I'm Mira. Tell me whenever your phone pulls you in, or turn on screen time so I can keep watch with you.";
    }
    return switch (s.petMood) {
      PetMood.sleepy => "*yawn* It's late… phone on the charger and you in bed?",
      PetMood.worried => "This week's been heavy on the phone. Want to talk about it?",
      PetMood.calm => "I'm noticing a few patterns. A quick check-in could help!",
      PetMood.excited => 'Yay, you came back!',
      PetMood.happy => "You're keeping things balanced. I'm proud of you!",
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final now = DateTime.now();
    final today = s.logs.where((l) {
      return l.kind == EntryKind.episode &&
          l.timestamp.year == now.year &&
          l.timestamp.month == now.month &&
          l.timestamp.day == now.day;
    }).toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          children: [
            // Date, greeting and the settings gear.
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    DateFormat('EEEE · d MMM').format(now).toUpperCase(),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                        color: t.brightness == Brightness.dark ? Sea.mist : x.label),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.displayName.isEmpty ? _greeting() : '${_greeting()},\n${s.displayName}',
                    style: t.textTheme.headlineMedium?.copyWith(fontSize: 28, height: 1.15),
                  ),
                ]),
              ),
              RoundIconButton(
                icon: Icons.settings_outlined,
                tooltip: 'Settings',
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ]),
            const SizedBox(height: 14),
            // Mira and what she has to say.
            Row(children: [
              MiraPet(
                mood: s.petMood,
                size: 72,
                onPet: () {
                  final lines = petLines[s.petMood]!;
                  final line = lines[_rnd.nextInt(lines.length)];
                  setState(() => _petLine = line);
                  Future.delayed(const Duration(seconds: 6), () {
                    if (mounted && _petLine == line) setState(() => _petLine = null);
                  });
                },
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _SpeechBubble(
                  text: _companionLine(s),
                  bondDays: s.bondDays,
                  onTap: () => RootShell.goTo(context, RootShell.tabMira),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            if (s.drafts.isNotEmpty) ...[
              DraftsCard(state: s),
              const SizedBox(height: 14),
            ],
            ScreenTimeCard(state: s),
            const SizedBox(height: 14),
            if (s.baseline != null && s.usageGranted && s.todayUsage != null) ...[
              BaselineCard(state: s),
              const SizedBox(height: 14),
            ],
            RiskCard(
              risk: s.risk,
              hint: s.forestAvailable && s.features.screen == null
                  ? 'Turn on screen time to use the Random Forest'
                  : null,
            ),
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _ActionButton(
                  icon: Icons.phone_android_rounded,
                  label: 'Episode',
                  onTap: () => openLogSheet(context, EntryKind.episode)),
              _ActionButton(
                  icon: Icons.favorite_border_rounded,
                  label: 'Check-in',
                  onTap: () => openLogSheet(context, EntryKind.checkIn)),
              _ActionButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Vent',
                  onTap: () => RootShell.goTo(context, RootShell.tabMira)),
            ]),
            const SectionTitle('Logged today'),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                  child: StatTile(
                      label: 'Episodes', value: '${today.length}', icon: Icons.phone_android)),
              const SizedBox(width: 10),
              Expanded(
                  child: StatTile(
                      label: 'Urges resisted',
                      value: '${today.where((e) => e.resisted).length}',
                      icon: Icons.shield_outlined)),
              const SizedBox(width: 10),
              Expanded(
                  child: StatTile(
                      label: 'Minutes',
                      value:
                          '${today.where((e) => !e.resisted).fold(0, (a, e) => a + e.durationMinutes)}',
                      icon: Icons.timer_outlined)),
              ]),
            ),
            if (s.weeklySummary != null) ...[
              const SectionTitle('Your latest weekly recap'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => RootShell.goTo(context, RootShell.tabInsights),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(s.weeklySummary!, maxLines: 4, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Mira's speech bubble with the bond dots underneath.
class _SpeechBubble extends StatelessWidget {
  const _SpeechBubble({required this.text, required this.bondDays, required this.onTap});

  final String text;
  final int bondDays;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    const shape = BorderRadius.only(
      topLeft: Radius.circular(22),
      topRight: Radius.circular(22),
      bottomRight: Radius.circular(22),
      bottomLeft: Radius.circular(6),
    );
    final filled = (bondDays / 4).ceil().clamp(0, 5);
    return Material(
      color: dark ? const Color(0x731A6676) : x.card,
      shape: RoundedRectangleBorder(borderRadius: shape, side: BorderSide(color: x.cardBorder)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(text,
                  key: ValueKey(text),
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.bodyMedium?.copyWith(height: 1.45)),
            ),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 0; i < 5; i++)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < filled ? Sea.gold : null,
                    border: i < filled ? null : Border.all(color: Sea.gold, width: 1.5),
                  ),
                ),
              const SizedBox(width: 4),
              Flexible(
                child: Text('$bondDays-day bond',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: x.label)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Today's measured screen time against the user's limits, or an invitation
/// to turn it on.
class ScreenTimeCard extends StatelessWidget {
  const ScreenTimeCard({super.key, required this.state});

  final AppState state;

  static String _short(int m) => m >= 60 && m % 60 == 0 ? '${m ~/ 60}h' : formatMinutes(m);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    void open() => Navigator.push(
        context, MaterialPageRoute(builder: (_) => const ScreenTimeScreen()));

    final u = state.todayUsage;
    if (!state.usageGranted || u == null) {
      return Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          leading: const Icon(Icons.hourglass_bottom),
          title: const Text('Let Mira see your screen time'),
          subtitle: Text(
              'Optional. Unlocks automatic tracking and warnings when you scroll too long.',
              style: TextStyle(color: x.muted)),
          trailing: const Icon(Icons.chevron_right),
          onTap: open,
        ),
      );
    }

    final limits = state.nudges.limits;
    final tiles = [
      ('Social', u.socialMinutes, limits['social'] ?? 0),
      ('Videos', u.videoMinutes, limits['video'] ?? 0),
      ('Games', u.gamesMinutes, limits['games'] ?? 0),
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SectionLabel('Screen time today'),
                    const SizedBox(height: 2),
                    Text(formatMinutes(u.screenMinutes),
                        style: t.textTheme.displaySmall?.copyWith(fontSize: 36, height: 1)),
                  ]),
                ),
                _Tag('${u.unlocks} unlocks'),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _UsageTile(name: tiles[i].$1, minutes: tiles[i].$2, limit: tiles[i].$3)),
                ],
              ]),
              // Music and podcasts: shown, no limit, not counted for risk (A5).
              if (u.audioMinutes >= 1) ...[
                const SizedBox(height: 10),
                Text('+ ${formatMinutes(u.audioMinutes)} of audio, not counted',
                    style: t.textTheme.bodySmall?.copyWith(color: x.muted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UsageTile extends StatelessWidget {
  const _UsageTile({required this.name, required this.minutes, required this.limit});

  final String name;
  final double minutes;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final over = limit > 0 && minutes >= limit;
    final color = over
        ? Sea.high
        : limit > 0 && minutes >= limit * 0.75
            ? Sea.medium
            : Sea.low;
    final sub = limit == 0
        ? 'No limit'
        : over
            ? 'Over ${ScreenTimeCard._short(limit)} limit'
            : 'of ${ScreenTimeCard._short(limit)}';
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: x.inset, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: TextStyle(fontSize: 11, color: x.muted)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(formatMinutes(minutes),
              maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: limit == 0 ? 0 : (minutes / limit).clamp(0.0, 1.0),
            minHeight: 6,
            color: color,
            backgroundColor: dark ? Sea.deep : x.inset,
          ),
        ),
        const SizedBox(height: 6),
        Text(sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 10,
                color: over ? (dark ? const Color(0xFFF4B2A6) : const Color(0xFFB4453B)) : x.muted)),
      ]),
    );
  }
}

/// A small dark pill, e.g. "64 unlocks" or a risk reason.
class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final x = AnchorColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: dark ? const Color(0x8C061A24) : x.inset,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w700, color: dark ? Sea.foam : x.label)),
    );
  }
}

/// Round button with its name underneath (Episode, Check-in, Vent).
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(40),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dark ? const Color(0x8C1A6676) : x.card,
                border: Border.all(color: dark ? const Color(0x4D8CC7D1) : x.cardBorder),
              ),
              child: Icon(icon, color: dark ? Sea.sand : Sea.reef),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

/// PSU risk this week: the level, a Low / Medium / High strip with the
/// current level lit and marked, and the reasons as tags (FR4, FR7).
class RiskCard extends StatelessWidget {
  const RiskCard({super.key, required this.risk, this.hint});

  final RiskResult risk;

  /// Why a simpler model is active, e.g. screen time is off.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final color = riskColor(risk.level);
    final index = RiskLevel.values.indexOf(risk.level);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: SectionLabel('PSU risk this week')),
            Text(risk.level.label,
                style: t.textTheme.titleLarge?.copyWith(
                    fontSize: 20,
                    // Darker on the light background so it stays readable.
                    color: t.brightness == Brightness.dark ? color : Color.lerp(color, Sea.deep, .4))),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 20,
            child: LayoutBuilder(builder: (context, c) {
              const gap = 4.0;
              final seg = (c.maxWidth - 2 * gap) / 3;
              return Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 5,
                  height: 10,
                  child: Row(children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: riskColor(RiskLevel.values[i])
                                .withValues(alpha: i == index ? 1 : .45),
                            borderRadius: BorderRadius.horizontal(
                              left: Radius.circular(i == 0 ? 5 : 2),
                              right: Radius.circular(i == 2 ? 5 : 2),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
                // Marker in the middle of the current level.
                TweenAnimationBuilder<double>(
                  tween: Tween(end: index * (seg + gap) + seg / 2 - 10),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (_, left, __) => Positioned(
                    left: left,
                    top: 0,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Sea.sand,
                        boxShadow: [BoxShadow(color: color.withValues(alpha: .35), spreadRadius: 4)],
                      ),
                    ),
                  ),
                ),
              ]);
            }),
          ),
          const SizedBox(height: 12),
          if (risk.reasons.isEmpty)
            Text('No strong warning signs this week', style: t.textTheme.bodySmall)
          else
            Wrap(spacing: 6, runSpacing: 6, children: [for (final r in risk.reasons) _Tag(r)]),
          const SizedBox(height: 10),
          Text('Model: ${risk.modelName}', style: t.textTheme.labelSmall?.copyWith(color: x.muted)),
          if (hint != null)
            Text(hint!, style: t.textTheme.labelSmall?.copyWith(color: x.muted)),
        ]),
      ),
    );
  }
}

/// Long sessions Mira noticed, each waiting for a one-tap reason or a skip.
class DraftsCard extends StatelessWidget {
  const DraftsCard({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final drafts = state.drafts;
    final shown = drafts.take(3).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              drafts.length == 1
                  ? 'Mira noticed a long session'
                  : 'Mira noticed ${drafts.length} long sessions',
              style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text('What pulled you in? Tap one to tell her.', style: t.textTheme.bodySmall),
            const SizedBox(height: 6),
            for (final d in shown)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(groupIcon(d.group)),
                title: Text('${formatMinutes(d.minutes)} on ${d.label}'),
                subtitle: Text(_when(d.start)),
                onTap: () => openLogSheet(context, EntryKind.episode, draft: d),
                trailing: IconButton(
                  tooltip: 'Not a problem, skip',
                  icon: const Icon(Icons.close),
                  onPressed: () => state.dismissDraft(d.id),
                ),
              ),
            if (drafts.length > shown.length)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('+ ${drafts.length - shown.length} more',
                    style: t.textTheme.labelSmall),
              ),
          ],
        ),
      ),
    );
  }

  static String _when(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final time = DateFormat('h:mm a').format(d);
    if (day == today) return 'Today, $time';
    if (today.difference(day).inDays == 1) return 'Yesterday, $time';
    return DateFormat('EEE, h:mm a').format(d);
  }
}

/// Today against the user's own usual (C2): the biggest rise, if any, and
/// suggested limits from their usual day to accept or skip.
class BaselineCard extends StatelessWidget {
  const BaselineCard({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final d = headlineDeviation(state.deviationsToday);
    final screen = state.deviationsToday.where((x) => x.category == 'screen').firstOrNull;
    final suggestions = state.limitSuggestions;
    const names = {'total': 'Total', 'social': 'Social', 'video': 'Videos', 'games': 'Games'};
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(d == null ? Icons.check_circle_outline : Icons.trending_up,
                color: d == null ? riskColor(RiskLevel.low) : riskColor(RiskLevel.medium)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                d != null
                    ? '${baselineLabel(d.category)} +${d.percent!.round()}% vs ${d.usualPhrase}'
                    : 'About ${screen?.usualPhrase ?? 'your usual day'} so far',
                style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          if (d != null)
            Text('${formatMinutes(d.today)} so far, usually ${formatMinutes(d.usual)} by now',
                style: t.textTheme.bodySmall)
          else if (screen != null)
            Text('${formatMinutes(screen.today)} of screen time, usually '
                '${formatMinutes(screen.usual)} by now', style: t.textTheme.bodySmall),
          Text('Based on your last ${state.baseline!.days.length} saved days',
              style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.outline)),
          if (suggestions.isNotEmpty) ...[
            const Divider(height: 20),
            Text('Limits from your usual day (minus 10%)', style: t.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(
              suggestions.entries
                  .map((e) => '${names[e.key] ?? e.key} ${formatMinutes(e.value)}'
                      ' (now ${formatMinutes(state.nudges.limits[e.key] ?? 0)})')
                  .join(' · '),
              style: t.textTheme.bodySmall,
            ),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: state.dismissSuggestedLimits, child: const Text('Not now')),
              FilledButton.tonal(
                onPressed: () => state.acceptSuggestedLimits(suggestions),
                child: const Text('Use these'),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
