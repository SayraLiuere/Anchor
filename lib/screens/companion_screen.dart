import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/log_entry.dart';
import '../models/fact.dart';
import '../models/context_note.dart';
import '../services/app_state.dart';
import '../services/companion_ai.dart';
import '../theme/anchor_theme.dart';
import '../widgets/common.dart';

/// Companion chat: reflective mini vents with fast tags (FR2, FR5, FR7).
class CompanionScreen extends StatefulWidget {
  const CompanionScreen({super.key});

  @override
  State<CompanionScreen> createState() => _CompanionScreenState();
}

class _CompanionScreenState extends State<CompanionScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  static const fastTags = [
    "I'm bored",
    'Stressed about deadlines',
    "Can't sleep, scrolling",
    'Avoiding my work',
    'Just checked out of habit',
    'Feeling good today',
  ];

  void _send(String text) {
    if (text.trim().isEmpty) return;
    _input.clear();
    context.read<AppState>().sendToCompanion(text.trim());
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    _scrollToEnd();
    // One row per message, with a day pill before the first of each day.
    final rows = <Widget>[];
    DateTime? day;
    for (final m in s.chat) {
      final d = DateTime(m.at.year, m.at.month, m.at.day);
      if (d != day) {
        day = d;
        rows.add(_DayPill(day: d));
      }
      rows.add(_Bubble(msg: m, mood: s.petMood));
    }
    if (s.companionTyping) rows.add(_TypingBubble(mood: s.petMood));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(state: s),
            Expanded(
              child: s.chat.isEmpty
                  ? const _EmptyChat()
                  : ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      children: rows,
                    ),
            ),
            for (final f in s.pendingFacts) _RememberCard(fact: f),
            if (s.pendingNotes.isNotEmpty)
              _AddNotesCard(key: ValueKey(s.pendingNotes), notes: s.pendingNotes),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  for (final tag in fastTags)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _QuickReply(
                        label: tag,
                        onTap: s.companionTyping ? null : () => _send(tag),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: _InputPill(
                controller: _input,
                busy: s.companionTyping,
                onSend: _send,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centred otter, name and which model is answering.
class _Header extends StatelessWidget {
  const _Header({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final online = s.ai.online;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Stack(children: [
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 64,
              height: 64,
              child: Stack(children: [
                MiraAvatar(size: 64, mood: s.petMood),
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Semantics(
                    label: online ? 'Online' : 'Offline',
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: online ? Sea.low : x.muted,
                        border: Border.all(color: x.gradient.first, width: 3),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 6),
            Text('Mira', style: t.textTheme.headlineSmall?.copyWith(fontSize: 24)),
            Text(
              !online
                  ? 'Offline mode'
                  : s.ai.provider == LlmProvider.proxy
                      ? 'AI companion'
                      : 'AI companion · ${s.ai.model}',
              textAlign: TextAlign.center,
              style: t.textTheme.bodySmall?.copyWith(
                  fontSize: 12, color: dark ? const Color(0xFFE3F2F4) : x.muted),
            ),
          ]),
        ),
        if (s.chat.isNotEmpty)
          Positioned(
            right: 0,
            top: 0,
            child: RoundIconButton(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Clear conversation',
              onPressed: () => s.clearChat(),
            ),
          ),
      ]),
    );
  }
}

class _DayPill extends StatelessWidget {
  const _DayPill({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    final label = diff == 0
        ? (now.hour >= 18 ? 'Tonight' : 'Today')
        : diff == 1
            ? 'Yesterday'
            : DateFormat('EEE d MMM').format(day);
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 4, bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: dark ? const Color(0x8C061A24) : x.inset,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: x.label,
          ),
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('This is your space to vent',
              style: t.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            "Tell me what's happening when you reach for your phone. "
            "I'll use what you've logged to reflect it back to you.",
            textAlign: TextAlign.center,
            style: t.textTheme.bodyMedium?.copyWith(color: AnchorColors.of(context).muted),
          ),
        ]),
      ),
    );
  }
}

/// Mira's bubbles are see-through teal with the otter beside them; yours are
/// sand on the right.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.msg, required this.mood});

  final ChatMessage msg;
  final PetMood mood;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final x = AnchorColors.of(context);
    final dark = t.brightness == Brightness.dark;
    final me = msg.fromUser;
    final width = MediaQuery.of(context).size.width;
    final time = Text(
      DateFormat('h:mm a').format(msg.at),
      style: TextStyle(fontSize: 11, color: dark ? const Color(0xFF8FB8C0) : x.muted),
    );
    const body = TextStyle(fontSize: 14, height: 1.45);
    if (me) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            constraints: BoxConstraints(maxWidth: width * 0.78),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: dark ? Sea.sand : Sea.reef,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: Text(msg.text, style: body.copyWith(color: dark ? Sea.abyss : Sea.sand)),
          ),
          const SizedBox(height: 4),
          time,
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          ExcludeSemantics(child: MiraAvatar(size: 28, mood: mood)),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              constraints: BoxConstraints(maxWidth: width * 0.86 - 36),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: dark ? const Color(0x8C1A6676) : x.card,
                border: Border.all(color: dark ? const Color(0x338CC7D1) : x.cardBorder),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                  bottomLeft: Radius.circular(6),
                  bottomRight: Radius.circular(20),
                ),
              ),
              child: Text(msg.text, style: body.copyWith(color: t.colorScheme.onSurface)),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Padding(padding: const EdgeInsets.only(left: 36), child: time),
      ]),
    );
  }
}

/// Three dots that pulse in turn while Mira is writing.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble({required this.mood});

  final PetMood mood;

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final dot = dark ? Sea.surface : Sea.shallows;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        ExcludeSemantics(child: MiraAvatar(size: 28, mood: widget.mood)),
        const SizedBox(width: 8),
        Semantics(
          label: 'Mira is thinking',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: dark ? const Color(0x661A6676) : x.card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      // The bright dot moves left to right: 1, .65, .35.
                      color: dot.withValues(
                          alpha: const [1.0, .65, .35][((_c.value * 3).floor() - i) % 3]),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _QuickReply extends StatelessWidget {
  const _QuickReply({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: Material(
        color: dark ? const Color(0x990F4C5C) : x.card,
        shape: StadiumBorder(
          side: BorderSide(color: dark ? const Color(0x4D8CC7D1) : x.cardBorder),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: dark ? Sea.sand : Sea.reef,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded message field with the gold send button inside it.
class _InputPill extends StatelessWidget {
  const _InputPill({required this.controller, required this.busy, required this.onSend});

  final TextEditingController controller;
  final bool busy;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
      decoration: BoxDecoration(
        color: dark ? const Color(0xD90F4C5C) : x.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: dark ? const Color(0x408CC7D1) : x.cardBorder),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: TextField(
            controller: controller,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
              hintText: "Vent, reflect, or tell me what's up…",
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 12),
            ),
            onSubmitted: onSend,
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Send',
          onPressed: busy ? null : () => onSend(controller.text),
          icon: const Icon(Icons.send_rounded, size: 20),
          style: IconButton.styleFrom(
            fixedSize: const Size(44, 44),
            backgroundColor: Sea.gold,
            foregroundColor: Sea.abyss,
            disabledBackgroundColor: Sea.gold.withValues(alpha: .45),
            disabledForegroundColor: Sea.abyss.withValues(alpha: .6),
          ),
        ),
      ]),
    );
  }
}

/// Mira suggests remembering something (B4). Nothing is saved unless the
/// user taps Remember.
class _RememberCard extends StatelessWidget {
  const _RememberCard({required this.fact});

  final SuggestedFact fact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.read<AppState>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(fact.category.icon, size: 18),
              const SizedBox(width: 6),
              Text('Should I remember this?', style: t.textTheme.labelLarge),
              if (fact.private) ...[
                const SizedBox(width: 6),
                const Icon(Icons.lock_outline, size: 16),
              ],
            ]),
            const SizedBox(height: 6),
            Text('"${fact.text}"', style: t.textTheme.bodyMedium),
            if (fact.private)
              Text('Private: I would only mention that a health note exists.',
                  style: t.textTheme.bodySmall),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: () => s.dismissSuggestion(fact), child: const Text('No thanks')),
              FilledButton.tonal(onPressed: () => s.confirmFact(fact), child: const Text('Remember')),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Notes about today Mira picked up (C3). Ticked ones are saved on Add;
/// nothing is saved otherwise.
class _AddNotesCard extends StatefulWidget {
  const _AddNotesCard({super.key, required this.notes});

  final List<SuggestedNote> notes;

  @override
  State<_AddNotesCard> createState() => _AddNotesCardState();
}

class _AddNotesCardState extends State<_AddNotesCard> {
  late final Set<SuggestedNote> _ticked = {...widget.notes};

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.read<AppState>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text('Add to today?', style: t.textTheme.labelLarge),
            ),
            for (final n in widget.notes)
              CheckboxListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                controlAffinity: ListTileControlAffinity.leading,
                value: _ticked.contains(n),
                onChanged: (v) => setState(() => v == true ? _ticked.add(n) : _ticked.remove(n)),
                title: Text(n.label),
                subtitle: Text(n.type == NoteType.health
                    ? 'Health · private, Mira only knows a note exists'
                    : n.label.toLowerCase().contains('gentle evening')
                        ? 'Plan · pauses limit warnings tonight'
                        : '${n.type.label}${n.forBlock ? ' · this block' : ' · today'}'),
                secondary: Icon(n.type.icon),
              ),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: s.skipNotes, child: const Text('Skip')),
              FilledButton.tonal(
                onPressed: _ticked.isEmpty
                    ? null
                    : () => s.addNotes(widget.notes.where(_ticked.contains).toList()),
                child: const Text('Add'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
