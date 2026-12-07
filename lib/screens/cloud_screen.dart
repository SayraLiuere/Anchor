import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/cloud_sync.dart' show consentVersion;

/// Cloud sync: sign in with a participant code, consent, then sync
/// (docs/database_design.html).
class CloudScreen extends StatelessWidget {
  const CloudScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Cloud sync')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (!s.cloudAvailable)
            const _Info(
              icon: Icons.cloud_off_outlined,
              title: 'Not set up in this build',
              text: 'Everything stays on this phone, as before. Cloud sync becomes available '
                  'once the study\'s Firebase project is added to the app.',
            )
          else if (!s.cloudSignedIn)
            const _SignIn()
          else if (s.cloudConsentAt == null)
            const _Consent()
          else
            const _Synced(),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title, text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 40, color: t.colorScheme.primary),
        const SizedBox(height: 12),
        Text(title, style: t.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(text),
      ]),
    );
  }
}

class _SignIn extends StatefulWidget {
  const _SignIn();

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _code = TextEditingController();
  final _pin = TextEditingController();
  String? _error;

  Future<void> _go() async {
    final err = await context.read<AppState>().cloudSignIn(_code.text, _pin.text);
    if (mounted) setState(() => _error = err);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final busy = context.watch<AppState>().cloudBusy;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Info(
        icon: Icons.cloud_outlined,
        title: 'Sign in with your participant code',
        text: 'Use the code and PIN the researcher gave you. Your data is saved under the '
            'code, never your name, and comes back if you change phones.',
      ),
      const SizedBox(height: 20),
      TextField(
        key: const ValueKey('cloud-code'),
        controller: _code,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Participant code', hintText: 'e.g. P07'),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('cloud-pin'),
        controller: _pin,
        obscureText: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'PIN'),
        onSubmitted: (_) => _go(),
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_error!, style: TextStyle(color: t.colorScheme.error)),
        ),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: busy ? null : _go,
          child: busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Sign in'),
        ),
      ),
      const SizedBox(height: 12),
      Text('Signing in uploads nothing. You will see what is shared first.',
          style: t.textTheme.bodySmall),
    ]);
  }
}

/// Shown before the first upload (consent version [consentVersion]).
class _Consent extends StatelessWidget {
  const _Consent();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.watch<AppState>();
    Widget row(IconData i, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 20, color: t.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Before anything is shared', style: t.textTheme.titleLarge),
      const SizedBox(height: 4),
      Text('Signed in as ${s.cloudCode}', style: t.textTheme.bodySmall),
      const SizedBox(height: 16),
      Text('Uploaded under your code', style: t.textTheme.titleSmall),
      const SizedBox(height: 8),
      row(Icons.hourglass_bottom, 'Screen time per day and hour, by app group (social, video, games...), never app names'),
      row(Icons.edit_note, 'Your logs: ratings, triggers and how long, without the note text'),
      row(Icons.calendar_today_outlined, 'Your schedule, limits and reminder settings'),
      row(Icons.psychology_alt_outlined, 'Things you told Mira to remember, and notes, except private ones'),
      row(Icons.notifications_outlined, 'Nudges and how you answered them, your daily risk level and weekly recaps'),
      const SizedBox(height: 8),
      Text('Never uploaded', style: t.textTheme.titleSmall),
      const SizedBox(height: 8),
      row(Icons.lock_outline, 'Your chats with Mira, note text, private and health notes, your nickname'),
      const SizedBox(height: 8),
      Text('Where and who', style: t.textTheme.titleSmall),
      const SizedBox(height: 8),
      row(Icons.public, 'Stored in Google Cloud (Firestore) in Singapore'),
      row(Icons.visibility_outlined, 'Seen only by you and the study\'s researcher, under your code'),
      row(Icons.logout, 'Stop any time with Sign out. Ask the researcher to delete your cloud data'),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: s.cloudBusy ? null : s.cloudConsent,
          child: const Text('I agree, start syncing'),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: TextButton(onPressed: s.cloudSignOut, child: const Text('Not now, sign out')),
      ),
      Text('Consent version $consentVersion', style: t.textTheme.bodySmall),
    ]);
  }
}

class _Synced extends StatelessWidget {
  const _Synced();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.watch<AppState>();
    final last = s.cloudLastSync;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Info(
        icon: Icons.cloud_done_outlined,
        title: 'Syncing as ${s.cloudCode}',
        text: last == null
            ? 'Waiting for the first sync.'
            : 'Last synced ${DateFormat('d MMM, HH:mm').format(last)}. Changes upload a few '
                'seconds after you make them, and every time you open Anchor.',
      ),
      if (s.cloudError != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(s.cloudError!, style: TextStyle(color: t.colorScheme.error)),
        ),
      const SizedBox(height: 8),
      Text('${s.cloudSynced.length} records in the cloud', style: t.textTheme.bodySmall),
      const SizedBox(height: 20),
      SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: s.cloudBusy ? null : s.cloudSyncNow,
          icon: s.cloudBusy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.sync),
          label: const Text('Sync now'),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: TextButton.icon(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Sign out and stop syncing?'),
                content: const Text('Everything stays on this phone. Data already in the cloud '
                    'stays until the researcher deletes it.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sign out')),
                ],
              ),
            );
            if (ok == true) await s.cloudSignOut();
          },
          icon: const Icon(Icons.logout),
          label: const Text('Sign out and stop syncing'),
        ),
      ),
    ]);
  }
}
