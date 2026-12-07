import 'package:flutter/material.dart';

import '../services/risk_model.dart';
import '../theme/anchor_theme.dart';

export 'mira_pet.dart';

Color riskColor(RiskLevel l) => switch (l) {
      RiskLevel.low => Sea.low,
      RiskLevel.medium => Sea.medium,
      RiskLevel.high => Sea.high,
    };

/// 1–5 scale picker with emoji anchors.
class ScalePicker extends StatelessWidget {
  const ScalePicker({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.faces,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final List<String> faces;

  static const moodFaces = ['😞', '🙁', '😐', '🙂', '😄'];
  static const stressFaces = ['😌', '🙂', '😐', '😣', '😫'];
  static const urgeFaces = ['🧘', '🙂', '🤔', '📱', '🔥'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: List.generate(5, (i) {
            final selected = value == i + 1;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onChanged(i + 1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: selected ? scheme.primary : Colors.transparent,
                          width: 2),
                    ),
                    child: Column(children: [
                      Text(faces[i], style: const TextStyle(fontSize: 22)),
                      Text('${i + 1}',
                          style: Theme.of(context).textTheme.labelSmall),
                    ]),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: SectionLabel(text, trailing: trailing),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile(
      {super.key, required this.label, required this.value, required this.icon});

  final String label, value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AnchorColors.of(context).label),
            const SizedBox(height: 8),
            Text(value,
                style: t.textTheme.headlineSmall),
            Text(label, style: t.textTheme.bodySmall?.copyWith(color: AnchorColors.of(context).muted)),
          ],
        ),
      ),
    );
  }
}

/// Stat tiles two to a row, each row as tall as its tallest tile (a grid
/// with a fixed aspect ratio clips them when text is larger).
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var i = 0; i < children.length; i += 2)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: children[i]),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
            ]),
          ),
        ),
    ]);
  }
}

/// The design's round 44 px button for Settings and Back.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        fixedSize: const Size(44, 44),
        backgroundColor: dark ? const Color(0x4D1A6676) : x.card,
        foregroundColor: dark ? Sea.sand : Sea.reef,
        side: BorderSide(color: dark ? const Color(0x408CC7D1) : x.cardBorder),
      ),
    );
  }
}

/// Icon and name for the app groups used by screen time and drafts.
IconData groupIcon(String g) => switch (g) {
      'social' => Icons.people_alt_outlined,
      'video' => Icons.smart_display_outlined,
      'games' => Icons.sports_esports_outlined,
      'chat' => Icons.chat_outlined,
      'audio' => Icons.headphones_outlined,
      _ => Icons.apps,
    };

String groupLabel(String g) => switch (g) {
      'social' => 'Social media',
      'video' => 'Video',
      'games' => 'Game',
      'chat' => 'Messaging',
      'audio' => 'Music & podcasts',
      _ => 'Other',
    };
