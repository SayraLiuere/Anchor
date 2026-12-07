import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/log_entry.dart';
import '../models/trigger_label.dart';
import '../services/app_state.dart';
import '../services/review.dart';
import '../services/screen_time.dart';
import '../widgets/common.dart';

/// Evening review (D5, FR28-FR29): today's sessions of 15+ minutes; the user
/// taps the worst one and says what pulled them in. Mira suggests a trigger
/// from their own history (hidden about 1 in 5 times).
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final AppState s = context.read<AppState>();
  List<DetectedSession>? _today;
  DetectedSession? _worst;
  Suggestion? _suggestion;
  bool _shown = false;
  List<TriggerLabel>? _inferred;

  @override
  void initState() {
    super.initState();
    s.todaysLongSessions().then((v) {
      if (mounted) setState(() => _today = v);
    });
  }

  void _pick(DetectedSession d) {
    final logged = s.logForSession(d.id);
    if (logged != null) {
      // Already logged with a reason: no need to ask again.
      _save(d, logged.triggers.firstOrNull ?? Trigger.other);
      return;
    }
    final (sug, shown) = s.reviewQuestion(d);
    setState(() {
      _worst = d;
      _suggestion = sug;
      _shown = shown;
    });
  }

  void _save(DetectedSession d, Trigger answer) {
    final inferred = s.answerReview(
      worst: d,
      answer: answer,
      suggestion: _worst == d ? _suggestion : null,
      shown: _worst == d && _shown,
      today: _today ?? const [],
    );
    setState(() {
      _worst = d;
      _inferred = inferred;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Evening review')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _inferred != null
            ? _done(context)
            : _worst != null
                ? _ask(context, _worst!)
                : _list(context),
      ),
    );
  }

  String _when(DetectedSession d) =>
      '${DateFormat('h:mm a').format(d.start)} – ${DateFormat('h:mm a').format(d.end)}';

  Widget _list(BuildContext context) {
    final t = Theme.of(context);
    final today = _today;
    if (today == null) return const Center(child: CircularProgressIndicator());
    if (!s.usageGranted) {
      return const Text('The evening review needs Usage access, so Mira can see your long sessions. '
          'You can turn it on in Settings → Screen time & notifications.');
    }
    if (today.isEmpty) {
      return Text('No sessions of $reviewMinMinutes minutes or more today. Nice and light 🐾',
          style: t.textTheme.bodyLarge);
    }
    final reviewed = today.where((d) => s.labelForSession(d.id)?.worst ?? false).firstOrNull;
    return ListView(children: [
      Text(reviewed != null ? 'You already picked one today.' : 'Which one felt the worst today?',
          style: t.textTheme.titleMedium),
      const SizedBox(height: 4),
      Text('Your long sessions from today. Tap the one you wish had gone differently.',
          style: t.textTheme.bodySmall),
      const SizedBox(height: 12),
      for (final d in today)
        Card(
          child: ListTile(
            leading: Icon(groupIcon(d.group)),
            title: Text('${formatMinutes(d.minutes)} on ${d.label}'),
            subtitle: Text(_tagFor(d) == null ? _when(d) : '${_when(d)} · ${_tagFor(d)}'),
            trailing: reviewed?.id == d.id ? const Icon(Icons.check_circle) : null,
            onTap: reviewed == null ? () => _pick(d) : null,
          ),
        ),
    ]);
  }

  /// What is known about a session already: its logged or inferred trigger.
  String? _tagFor(DetectedSession d) {
    final log = s.logForSession(d.id);
    if (log != null && log.triggers.isNotEmpty) return log.triggers.first.label;
    final label = s.labelForSession(d.id);
    if (label == null) return null;
    return label.source == LabelSource.inferred ? '${label.answer.label} (Mira\'s guess)' : label.answer.label;
  }

  Widget _ask(BuildContext context, DetectedSession d) {
    final t = Theme.of(context);
    final sug = _shown ? _suggestion : null;
    return ListView(children: [
      Text('${formatMinutes(d.minutes)} on ${d.label}', style: t.textTheme.titleMedium),
      Text(_when(d), style: t.textTheme.bodySmall),
      const SizedBox(height: 16),
      if (sug != null) ...[
        Text('Was it ${sug.trigger.label.toLowerCase()}? That\'s what usually pulls you in around this time.',
            style: t.textTheme.bodyLarge),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => _save(d, sug.trigger),
          icon: Icon(sug.trigger.icon),
          label: Text('Yes, ${sug.trigger.label.toLowerCase()}'),
        ),
        const SizedBox(height: 16),
        Text('Or was it something else?', style: t.textTheme.titleSmall),
      ] else
        Text('What pulled you in?', style: t.textTheme.bodyLarge),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final tr in Trigger.values)
          if (tr != sug?.trigger)
            ActionChip(
              avatar: Icon(tr.icon, size: 18),
              label: Text(tr.label),
              onPressed: () => _save(d, tr),
            ),
      ]),
    ]);
  }

  Widget _done(BuildContext context) {
    final t = Theme.of(context);
    final inferred = _inferred!;
    return ListView(children: [
      Text('Saved. Thanks for looking back 🐾', style: t.textTheme.titleMedium),
      const SizedBox(height: 8),
      if (inferred.isNotEmpty) ...[
        Text(
          'From your past answers, Mira also labelled '
          '${inferred.length == 1 ? 'one other session' : '${inferred.length} other sessions'}:',
          style: t.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        for (final l in inferred)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(l.answer.icon),
            title: Text(l.answer.label),
            subtitle: Text('${formatMinutes(l.minutes)} from ${DateFormat('h:mm a').format(l.start)}'),
          ),
      ],
      const SizedBox(height: 16),
      FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
    ]);
  }
}
