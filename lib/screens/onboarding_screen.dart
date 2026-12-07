import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _name = TextEditingController();
  bool _agreed = false;
  bool _demo = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final soft = dark ? const Color(0xFFE3F2F4) : x.muted;
    final well = dark ? const Color(0x66061A24) : x.inset;
    final wellBorder = dark ? const Color(0x408CC7D1) : x.cardBorder;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
          children: [
            const Center(child: MiraAvatar(size: 120)),
            const SizedBox(height: 16),
            Text('Welcome to Anchor',
                textAlign: TextAlign.center,
                style: t.textTheme.headlineMedium?.copyWith(fontSize: 30)),
            const SizedBox(height: 8),
            Text(
              "I'm Mira, your little companion. Anchor helps you understand your "
              'screen time and break the cycle of doomscrolling and long gaming '
              "sessions. I'll notice the patterns so you don't have to.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.5, color: soft),
            ),
            const SizedBox(height: 18),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Column(children: [
                  for (final f in [
                    (Icons.edit_note, 'Log', 'Quick episodes & mood check-ins'),
                    (Icons.psychology_alt, 'Predict', 'A Low / Medium / High risk estimate'),
                    (Icons.chat, 'Reflect', 'Gentle, personal feedback from Mira'),
                  ])
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Row(children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: well),
                          child: Icon(f.$1, size: 20, color: dark ? Sea.foam : Sea.reef),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(f.$2,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                              Text(f.$3,
                                  style: TextStyle(fontSize: 12, height: 1.35, color: x.muted)),
                            ]),
                          ),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text('What should I call you? (nickname, optional)',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: dark ? Sea.mist : x.label)),
            const SizedBox(height: 6),
            TextField(
              controller: _name,
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Nickname',
                filled: true,
                fillColor: well,
                prefixIcon: const Icon(Icons.person_outline, size: 20),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: wellBorder)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(color: dark ? Sea.gold : Sea.reef, width: 1.5)),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: dark ? const Color(0x59061A24) : x.inset,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Anchor is a self-reflection tool, not a medical device. It does not '
                'diagnose or treat anything and is not a substitute for professional '
                'care. Your logs stay on this phone. If an AI key is added, only '
                'summarised, anonymous numbers and your message text are sent.',
                style: TextStyle(fontSize: 12, height: 1.5, color: dark ? Sea.mist : x.muted),
              ),
            ),
            const SizedBox(height: 8),
            // Gold rounded tick box, as in the design.
            Semantics(
              checked: _agreed,
              label: 'I understand',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _agreed = !_agreed),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: _agreed ? Sea.gold : well,
                        borderRadius: BorderRadius.circular(8),
                        border: _agreed ? null : Border.all(color: dark ? Sea.surface : Sea.shallows, width: 1.5),
                      ),
                      child: _agreed
                          ? const Icon(Icons.check_rounded, size: 18, color: Sea.abyss)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    const Text('I understand',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Fill with demo data',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    Text('Two weeks of simulated logs, clearly marked',
                        style: TextStyle(fontSize: 12, color: x.muted)),
                  ]),
                ),
                Switch(value: _demo, onChanged: (v) => setState(() => _demo = v)),
              ]),
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: _agreed
                    ? const [BoxShadow(color: Color(0x29E9B872), spreadRadius: 6)]
                    : null,
              ),
              child: FilledButton(
                onPressed: _agreed
                    ? () {
                        final s = context.read<AppState>();
                        if (_demo) s.seedDemoData();
                        s.completeOnboarding(_name.text);
                      }
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(
                      fontFamily: 'Nunito', fontSize: 16, fontWeight: FontWeight.w800),
                ),
                child: const Text("Let's start"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
