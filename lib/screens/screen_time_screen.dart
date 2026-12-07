import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/screen_time.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';

/// Opt-in screen time: permission flow, today's apps, the week, and the
/// warning / reminder settings enforced by the background watcher.
class ScreenTimeScreen extends StatelessWidget {
  const ScreenTimeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            Row(children: [
              RoundIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onPressed: () => Navigator.maybePop(context),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Screen time',
                    style: t.textTheme.headlineSmall?.copyWith(fontSize: 24)),
              ),
              if (s.usageGranted)
                RoundIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh',
                  onPressed: s.refreshDevice,
                ),
            ]),
            const SizedBox(height: 14),
            if (!s.usageGranted) const _PermissionCard() else ..._usage(context, s),
            const SizedBox(height: 14),
            const _NudgeSettingsCard(),
          ],
        ),
      ),
    );
  }

  List<Widget> _usage(BuildContext context, AppState s) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final u = s.todayUsage;
    if (u == null) return [const Center(child: CircularProgressIndicator())];
    final week = s.weekUsage;
    final maxH = week.fold(1.0, (a, d) => d.totalMinutes / 60 > a ? d.totalMinutes / 60 : a);
    final hi = dark ? Sea.gold : const Color(0xFFC98F35);
    return [
      Text('TODAY',
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.6,
              color: dark ? Sea.mist : x.label)),
      const SizedBox(height: 10),
      TileGrid(
        children: [
          StatTile(label: 'Screen time', value: formatMinutes(u.totalMinutes), icon: Icons.phone_android),
          StatTile(label: 'Unlocks', value: '${u.unlocks}', icon: Icons.lock_open),
          StatTile(
              label: 'Longest session${u.longestSessionApp == null ? '' : ' · ${u.longestSessionApp}'}',
              value: formatMinutes(u.longestSessionMinutes),
              icon: Icons.timelapse),
          StatTile(label: 'After 11pm', value: formatMinutes(u.lateNightMinutes), icon: Icons.bedtime_outlined),
        ],
      ),
      const SizedBox(height: 14),
      WaterCard(gap: 12, children: [
        SectionLabel('Last 7 days',
            trailing: Text('hours', style: TextStyle(fontSize: 11, color: x.muted))),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, d) in week.indexed)
              Expanded(
                child: Builder(builder: (_) {
                  final h = d.totalMinutes / 60;
                  final isToday = i == week.length - 1;
                  final barH = 6 + 104 * h / maxH;
                  final f = d.totalMinutes == 0
                      ? 0.0
                      : ((d.socialMinutes + d.videoMinutes) / d.totalMinutes).clamp(0.0, 1.0);
                  final day = d.dayStart == null ? '' : DateFormat('E').format(d.dayStart!).substring(0, 2);
                  return Semantics(
                    label: '${d.dayStart == null ? '' : DateFormat('EEEE').format(d.dayStart!)}: '
                        '${h.toStringAsFixed(1)} hours, '
                        '${(d.socialMinutes + d.videoMinutes) ~/ 60 == 0 ? '${(d.socialMinutes + d.videoMinutes).round()} minutes' : '${((d.socialMinutes + d.videoMinutes) / 60).toStringAsFixed(1)} hours'} social and videos',
                    excludeSemantics: true,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(h.toStringAsFixed(1), style: TextStyle(fontSize: 10, color: x.muted)),
                      const SizedBox(height: 6),
                      // Social + videos in the darker bottom part.
                      Container(
                        width: 24,
                        height: barH,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: dark ? Sea.surface : const Color(0xFF9FD0D8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.bottomCenter,
                        child: Container(height: barH * f, color: isToday ? hi : Sea.reef),
                      ),
                      const SizedBox(height: 6),
                      Text(day,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: isToday ? FontWeight.w800 : FontWeight.w400,
                              color: isToday ? hi : x.muted)),
                    ]),
                  );
                }),
              ),
          ],
        ),
        Text('Darker part = social media + videos (hours)',
            style: TextStyle(fontSize: 11, color: x.muted)),
      ]),
      const SizedBox(height: 14),
      _AppsCard(today: u),
    ];
  }
}

/// Per-app minutes for today or yesterday. Yesterday is a full midnight-to-
/// midnight day, so it can be checked against Digital Wellbeing (A4).
class _AppsCard extends StatefulWidget {
  const _AppsCard({required this.today});

  final UsageSummary today;

  @override
  State<_AppsCard> createState() => _AppsCardState();
}

class _AppsCardState extends State<_AppsCard> {
  bool _yesterday = false;
  bool _showAll = false;
  Future<UsageSummary?>? _y;

  @override
  Widget build(BuildContext context) {
    return WaterCard(gap: 10, children: [
      const SectionLabel('Top apps'),
      PillToggle<bool>(
        options: const [(false, 'Today'), (true, 'Yesterday')],
        value: _yesterday,
        onChanged: (v) => setState(() {
          _yesterday = v;
          if (_yesterday) _y = context.read<AppState>().screen.yesterday();
        }),
      ),
      if (!_yesterday)
        _list(context, widget.today, 'No app usage yet today')
      else
        FutureBuilder<UsageSummary?>(
          future: _y,
          builder: (context, snap) => snap.connectionState != ConnectionState.done
              ? const Center(
                  child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
              : snap.data == null
                  ? const Text("Couldn't read yesterday's usage")
                  : _list(context, snap.data!, 'No app usage yesterday',
                      hint: 'Compare with Settings > Digital Wellbeing for yesterday'),
        ),
    ]);
  }

  Widget _list(BuildContext context, UsageSummary u, String empty, {String? hint}) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final apps = u.apps.where((a) => a.minutes >= 0.5).toList();
    final shown = _showAll ? apps : apps.take(8).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Total ${formatMinutes(u.totalMinutes)} · ${u.unlocks} unlocks',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
      if (hint != null) Text(hint, style: TextStyle(fontSize: 12, color: x.muted)),
      const SizedBox(height: 4),
      if (apps.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(empty, style: TextStyle(fontSize: 14, color: x.muted)),
        ),
      for (final a in shown)
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dark ? const Color(0x66061A24) : x.inset,
              ),
              child: Icon(groupIcon(a.group), size: 20, color: dark ? Sea.foam : Sea.reef),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  Text('${groupLabel(a.group)} · opened ${a.opens}×',
                      style: TextStyle(fontSize: 12, height: 1.35, color: x.muted)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            Text(formatMinutes(a.minutes),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          ]),
        ),
      if (apps.length > 8)
        Align(
          child: TextButton(
            onPressed: () => setState(() => _showAll = !_showAll),
            child: Text(_showAll ? 'Show fewer' : 'Show all ${apps.length} apps'),
          ),
        ),
    ]);
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.read<AppState>();
    return Padding(
      padding: EdgeInsets.zero,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: MiraAvatar(size: 72, mood: PetMood.excited)),
              const SizedBox(height: 12),
              Text('Can I keep an eye on your screen time?',
                  style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const Text(
                'With "Usage access", Mira can see which apps you use and for how long, '
                'so she can warn you when you have been scrolling or gaming too long.',
              ),
              const SizedBox(height: 12),
              ...[
                (Icons.check_circle_outline, 'Sees: app names, time in each app, unlocks'),
                (Icons.block, 'Never sees: your messages, posts, photos or what you type'),
                (Icons.phone_android, 'Stays on this phone. Only daily totals go into your risk score'),
                (Icons.toggle_off_outlined, 'You can turn it off anytime in the same settings page'),
              ].map((e) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(e.$1, size: 18, color: AnchorColors.of(context).label),
                      const SizedBox(width: 8),
                      Expanded(child: Text(e.$2, style: t.textTheme.bodySmall)),
                    ]),
                  )),
              const SizedBox(height: 8),
              Text(
                'Android will open a Settings page. Find "Mira" and switch on "Permit usage access", '
                'then come back here.',
                style: t.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: s.screen.openUsageSettings,
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open Usage access settings'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NudgeSettingsCard extends StatelessWidget {
  const _NudgeSettingsCard();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final n = s.nudges;
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final valueStyle = const TextStyle(fontSize: 14, fontWeight: FontWeight.w800);
    final sliderTheme = SliderTheme.of(context).copyWith(
      activeTrackColor: dark ? Sea.surface : Sea.shallows,
      inactiveTrackColor: dark ? const Color(0x80061A24) : x.inset,
      thumbColor: dark ? Sea.sand : Sea.reef,
      trackHeight: 6,
    );

    Widget limit(String key, String label, IconData icon, {int max = 240}) {
      final v = n.limits[key] ?? 0;
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 18, color: x.label),
            const SizedBox(width: 8),
            Expanded(child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14))),
            Text(v == 0 ? 'Off' : formatMinutes(v), style: valueStyle),
          ]),
          Slider(
            value: v.toDouble().clamp(0, max.toDouble()),
            min: 0,
            max: max.toDouble(),
            divisions: max ~/ 15,
            label: v == 0 ? 'Off' : formatMinutes(v),
            onChanged: n.warningsEnabled
                ? (x) => s.updateNudges((n) => n.limits[key] = x.round())
                : null,
          ),
        ]),
      );
    }

    return SliderTheme(
      data: sliderTheme,
      child: Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionLabel('Warnings & reminders'),
            const SizedBox(height: 4),
            if (!s.notificationsGranted)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.notifications_off_outlined, color: dark ? Sea.high : t.colorScheme.error),
                title: const Text('Notifications are off'),
                subtitle: const Text('Mira needs them to remind and warn you.'),
                trailing: TextButton(
                  onPressed: () async {
                    await s.screen.requestNotificationPermission();
                    await Future.delayed(const Duration(seconds: 2));
                    s.refreshDevice();
                  },
                  child: const Text('Allow'),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: n.warningsEnabled,
              onChanged: (v) => s.updateNudges((n) => n.warningsEnabled = v),
              title: const Text('Screen-time warnings', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              subtitle: Text(s.usageGranted
                  ? 'Notify me when I pass a daily limit'
                  : 'Needs screen time access (above)'),
            ),
            limit('social', 'Social media per day', Icons.people_alt_outlined),
            limit('video', 'Videos per day', Icons.smart_display_outlined),
            limit('games', 'Games per day', Icons.sports_esports_outlined),
            limit('total', 'Total screen time per day', Icons.phone_android, max: 720),
            Divider(height: 24, color: x.cardBorder),
            Row(children: [
              Icon(Icons.waves, size: 18, color: x.label),
              const SizedBox(width: 8),
              const Expanded(
                  child: Text('Doomscroll nudge after one non-stop session of', style: TextStyle(fontSize: 14))),
              Text(formatMinutes(n.sessionMinutes), style: valueStyle),
            ]),
            Slider(
              value: n.sessionMinutes.toDouble(),
              min: 10,
              max: 120,
              divisions: 22,
              label: formatMinutes(n.sessionMinutes),
              onChanged: n.warningsEnabled
                  ? (x) => s.updateNudges((n) => n.sessionMinutes = x.round())
                  : null,
            ),
            Divider(height: 24, color: x.cardBorder),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: n.headsUp,
              onChanged: (v) => s.updateNudges((n) => n.headsUp = v),
              title: const Text('Heads-up before my usual scroll times', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              subtitle: Text(s.riskGrid == null
                  ? 'Starts after 14 days of screen time: Mira learns which hours are usually heavy'
                  : 'About 10-25 min before ${s.riskGrid!.flagged.length} usually heavy hour'
                      '${s.riskGrid!.flagged.length == 1 ? '' : 's'} a week. Not during quiet blocks.'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: n.classNudge,
              onChanged: (v) => s.updateNudges((n) => n.classNudge = v),
              title: const Text('Silent nudge during class, study or work', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              subtitle: const Text('Vibrates after 10+ min of social, video or games inside a scheduled '
                  'block. Answer from the lock screen. Never for messaging or music.'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: n.askAfterSession,
              onChanged: (v) => s.updateNudges((n) => n.askAfterSession = v),
              title: const Text('Ask me after a long session', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              subtitle: const Text(
                  'Mira saves long social, video and game sessions as drafts, then asks what pulled you in'),
            ),
            Row(children: [
              Icon(Icons.auto_awesome, size: 18, color: x.label),
              const SizedBox(width: 8),
              const Expanded(child: Text('Count it as a session after', style: TextStyle(fontSize: 14))),
              Text(formatMinutes(n.draftMinutes), style: valueStyle),
            ]),
            Slider(
              value: n.draftMinutes.toDouble().clamp(5, 60),
              min: 5,
              max: 60,
              divisions: 11,
              label: formatMinutes(n.draftMinutes),
              onChanged: (x) => s.updateNudges((n) => n.draftMinutes = x.round()),
              // Re-scan once the user lets go, not on every drag step.
              onChangeEnd: (_) => s.refreshDevice(),
            ),
            Divider(height: 24, color: x.cardBorder),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: n.logReminder,
              onChanged: (v) => s.updateNudges((n) => n.logReminder = v),
              title: const Text('Daily check-in reminder', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              subtitle: const Text("Only if you haven't logged anything that day"),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: n.logReminder,
              leading: const Icon(Icons.schedule),
              title: const Text('Remind me after'),
              trailing: Text(
                  DateFormat('h a').format(DateTime(2000, 1, 1, n.reminderHour)),
                  style: valueStyle),
              onTap: () async {
                final picked = await showTimePicker(
                    context: context, initialTime: TimeOfDay(hour: n.reminderHour, minute: 0));
                if (picked != null) s.updateNudges((n) => n.reminderHour = picked.hour);
              },
            ),
            Wrap(spacing: 8, runSpacing: 4, children: [
              OutlinedButton.icon(
                onPressed: s.notificationsGranted ? s.screen.testNudge : null,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Send a test nudge'),
              ),
              TextButton(
                onPressed: s.screen.checkNow,
                child: const Text('Check now'),
              ),
            ]),
            const SizedBox(height: 4),
            Text(
              'Android checks about every 15 minutes, so warnings can arrive a few minutes late.',
              style: TextStyle(fontSize: 11, color: x.muted),
            ),
          ],
        ),
      ),
    ),
    );
  }
}
