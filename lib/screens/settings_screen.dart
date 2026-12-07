import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_state.dart';
import '../services/companion_ai.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';
import 'cloud_screen.dart';
import 'plans_screen.dart';
import 'remembered_screen.dart';
import 'review_screen.dart';
import 'screen_time_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final AppState s = context.read<AppState>();
  late final _name = TextEditingController(text: s.displayName);
  late final _key = TextEditingController(text: s.ai.apiKey);
  late final _model = TextEditingController(text: s.ai.model);
  bool _showKey = false;
  bool _testing = false;
  String? _testResult;

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder:
            (c) => AlertDialog(
              title: Text(title),
              content: Text(body),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Continue'),
                ),
              ],
            ),
      ) ??
      false;

  /// D5: how often Mira's trigger guesses match the user's answers.
  String _reviewSubtitle(AppState state) {
    final a = state.agreement;
    if (a.shown + a.blind == 0) return "Look back at today's long sessions";
    String pct(double? r) => r == null ? '–' : '${(r * 100).round()}%';
    return "Mira's guess accepted ${pct(a.acceptRate)} of ${a.shown} · "
        'matched on your own ${pct(a.agreementRate)} of ${a.blind}';
  }

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final labelStyle =
        TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: dark ? Sea.mist : x.label);
    final well = dark ? const Color(0x66061A24) : x.inset;
    final wellBorder = dark ? const Color(0x408CC7D1) : x.cardBorder;
    final danger = dark ? Sea.blockPersonal : t.colorScheme.error;
    InputDecoration wellDecoration(IconData icon, {Widget? suffix}) => InputDecoration(
          filled: true,
          fillColor: well,
          prefixIcon: Icon(icon, size: 20),
          suffixIcon: suffix,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: wellBorder)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide(color: dark ? Sea.gold : Sea.reef, width: 1.5)),
        );
    Widget field(String label, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Text(label, style: labelStyle), const SizedBox(height: 6), child],
        );
    Widget linkCard(List<Widget> rows) => Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(children: rows),
          ),
        );
    const gap = SizedBox(height: 14);
    final connected = _testResult?.startsWith('Connected') ?? false;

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
              Text('Settings', style: t.textTheme.headlineSmall?.copyWith(fontSize: 24)),
            ]),
            gap,
            field(
              'Nickname',
              TextField(
                controller: _name,
                style: const TextStyle(fontSize: 14),
                decoration: wellDecoration(Icons.person_outline),
                onChanged: (v) => s.updateSettings(name: v),
              ),
            ),
            gap,
            linkCard([
              _LinkRow(
                icon: Icons.hourglass_bottom,
                title: 'Screen time & notifications',
                subtitle: state.usageGranted
                    ? 'Usage access on · ${state.notificationsGranted ? 'notifications on' : 'notifications off'}'
                    : 'Usage access off',
                onTap: () => _open(const ScreenTimeScreen()),
              ),
            ]),
            gap,
            WaterCard(gap: 12, children: [
              const SectionLabel('AI companion (LLM)'),
              Text(
                state.ai.provider == LlmProvider.proxy
                    ? (state.ai.online
                        ? 'Mira replies through Anchor\'s own AI service: no key needed, about '
                            '50 messages a day. Only anonymous summary numbers and the text you '
                            'type are sent. Without internet, Mira uses built-in replies.'
                        : 'Anchor\'s AI service is not set up in this build yet, so Mira uses '
                            'built-in replies.')
                    : 'Developer option: your own API key, kept in Android\'s secure storage. '
                        'Only anonymous summary numbers and the text you type are sent.',
                style: TextStyle(fontSize: 12, height: 1.5, color: dark ? Sea.mist : x.muted),
              ),
              PillToggle<LlmProvider>(
                options: [for (final p in LlmProvider.values) (p, p.label)],
                value: state.ai.provider,
                onChanged: (v) {
                  s.updateSettings(provider: v);
                  _model.text = s.ai.model;
                  setState(() => _testResult = null);
                },
              ),
              if (state.ai.provider.needsKey) ...[
                field(
                  '${state.ai.provider.label} API key',
                  TextField(
                    controller: _key,
                    obscureText: !_showKey,
                    style: const TextStyle(fontSize: 14),
                    decoration: wellDecoration(
                      Icons.key,
                      suffix: IconButton(
                        tooltip: _showKey ? 'Hide key' : 'Show key',
                        icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility, size: 20),
                        onPressed: () => setState(() => _showKey = !_showKey),
                      ),
                    ),
                    onChanged: (v) => s.updateSettings(apiKey: v),
                  ),
                ),
                field(
                  'Model',
                  TextField(
                    controller: _model,
                    style: const TextStyle(fontSize: 14),
                    decoration: wellDecoration(Icons.memory),
                    onChanged: (v) => s.updateSettings(model: v),
                  ),
                ),
              ],
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _testing || !state.ai.online
                        ? null
                        : () async {
                            setState(() => _testing = true);
                            final err = await s.ai.testConnection();
                            if (!mounted) return;
                            setState(() {
                              _testing = false;
                              _testResult = err ?? 'Connected';
                            });
                          },
                    icon: _testing
                        ? const SizedBox(
                            width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.wifi_tethering, size: 18),
                    label: const Text('Test connection'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      foregroundColor: dark ? Sea.sand : Sea.reef,
                      side: BorderSide(color: dark ? const Color(0x668CC7D1) : x.cardBorder),
                      textStyle: const TextStyle(
                          fontFamily: 'Nunito', fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (_testResult != null)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(connected ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                          size: 16,
                          color: connected
                              ? (dark ? const Color(0xFF9FE6C6) : const Color(0xFF1C6B4C))
                              : danger),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _testResult!,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: connected
                                ? (dark ? const Color(0xFF9FE6C6) : const Color(0xFF1C6B4C))
                                : danger,
                          ),
                        ),
                      ),
                    ]),
                ],
              ),
            ]),
            gap,
            linkCard([
              _LinkRow(
                icon: Icons.psychology_alt_outlined,
                title: 'What Mira remembers',
                subtitle: state.facts.isEmpty
                    ? 'Nothing yet. Only what you confirm.'
                    : '${state.facts.length} thing${state.facts.length == 1 ? '' : 's'} you confirmed',
                onTap: () => _open(const RememberedScreen()),
              ),
              _LinkRow(
                icon: Icons.alt_route,
                title: 'If-then plans',
                subtitle: state.plans.isEmpty
                    ? 'Decide what you\'ll do when the urge comes'
                    : '${state.plans.where((p) => p.active).length} active plan'
                        '${state.plans.where((p) => p.active).length == 1 ? '' : 's'}',
                onTap: () => _open(const PlansScreen()),
              ),
              _LinkRow(
                icon: Icons.nights_stay_outlined,
                title: 'Evening review',
                subtitle: _reviewSubtitle(state),
                onTap: () => _open(const ReviewScreen()),
              ),
              _LinkRow(
                icon: state.cloudSyncing ? Icons.cloud_done_outlined : Icons.cloud_outlined,
                title: 'Cloud sync',
                subtitle: !state.cloudAvailable
                    ? 'Not set up in this build'
                    : state.cloudSyncing
                        ? 'Syncing as ${state.cloudCode}'
                        : state.cloudSignedIn
                            ? 'Signed in as ${state.cloudCode}, waiting for your OK'
                            : 'Off. Sign in with your participant code',
                onTap: () => _open(const CloudScreen()),
              ),
            ]),
            gap,
            WaterCard(gap: 2, children: [
              const SectionLabel('Your data'),
              const SizedBox(height: 4),
              _LinkRow(
                icon: Icons.analytics_outlined,
                title: '${state.logs.length} entries stored on this phone',
                subtitle: 'Risk model: ${state.risk.modelName}',
              ),
              _LinkRow(
                icon: Icons.ios_share,
                title: 'Share my data (JSON file)',
                subtitle: '${state.usageDaily.length} days of screen time and '
                    '${state.logs.length} logs. No name, chat or key.',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final f = await state.writeExportFile();
                    await Share.shareXFiles([
                      XFile(f.path, mimeType: 'application/json'),
                    ], subject: 'Anchor data export');
                  } catch (e) {
                    messenger.showSnackBar(SnackBar(content: Text('Could not share: $e')));
                  }
                },
              ),
              _LinkRow(
                icon: Icons.copy_all,
                title: 'Copy my data instead',
                subtitle: 'Same export, as text on the clipboard',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: await state.exportJson()));
                  messenger.showSnackBar(
                      const SnackBar(content: Text('Export copied to clipboard')));
                },
              ),
              if (state.syntheticCount == 0)
                _LinkRow(
                  icon: Icons.science_outlined,
                  title: 'Add demo data',
                  subtitle: 'Two weeks of simulated, marked logs',
                  onTap: state.seedDemoData,
                )
              else
                _LinkRow(
                  icon: Icons.science_outlined,
                  title: 'Remove ${state.syntheticCount} demo entries',
                  onTap: state.removeSynthetic,
                ),
              Divider(height: 12, color: x.cardBorder),
              _LinkRow(
                icon: Icons.delete_forever,
                title: 'Erase everything',
                color: danger,
                onTap: () async {
                  if (await _confirm(
                    'Erase all data?',
                    'All logs, chats and recaps will be permanently deleted.',
                  )) {
                    state.clearAll();
                  }
                },
              ),
            ]),
            gap,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: dark ? const Color(0x59061A24) : x.inset,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Anchor is a final-year project prototype for self-reflection on '
                'smartphone habits. It is not a medical device and does not '
                'diagnose or treat any condition. If you are struggling, please '
                'reach out to a counsellor or Befrienders KL (03-7627 2929).',
                style: TextStyle(fontSize: 12, height: 1.5, color: dark ? Sea.mist : x.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A settings row: round icon well, title and subtitle, and a chevron when
/// it can be tapped.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dark ? const Color(0x66061A24) : x.inset,
            ),
            child: Icon(icon, size: 20, color: color ?? (dark ? Sea.foam : Sea.reef)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
              if (subtitle != null)
                Text(subtitle!, style: TextStyle(fontSize: 12, height: 1.35, color: x.muted)),
            ]),
          ),
          if (onTap != null && color == null)
            Icon(Icons.chevron_right_rounded, color: x.muted),
        ]),
      ),
    );
    if (onTap == null) return row;
    return InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: row);
  }
}
