import 'package:flutter/material.dart';

import '../services/risk_model.dart';
import '../theme/anchor_theme.dart';

export 'mira_pet.dart';

Color riskColor(RiskLevel l) => switch (l) {
      RiskLevel.low => Sea.low,
      RiskLevel.medium => Sea.medium,
      RiskLevel.high => Sea.high,
    };

/// 1–5 rating as five numbered bubbles; the chosen one is gold.
class ScalePicker extends StatelessWidget {
  const ScalePicker({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  /// Emoji per value, still used to tag entries in Memory.
  static const moodFaces = ['😞', '🙁', '😐', '🙂', '😄'];

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 1; i <= 5; i++)
              Semantics(
                label: '$label $i of 5',
                selected: value == i,
                button: true,
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: value == i ? Sea.gold : (dark ? const Color(0x66061A24) : x.inset),
                      border: value == i ? null : Border.all(color: x.cardBorder),
                      boxShadow: value == i
                          ? const [BoxShadow(color: Color(0x33E9B872), spreadRadius: 5)]
                          : null,
                    ),
                    child: Text(
                      '$i',
                      style: TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: value == i ? Sea.abyss : null,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Two-way switch as in the design: a dark track with the chosen side in
/// sand ("Phone episode / Check-in", "Day / Week").
class PillToggle<T> extends StatelessWidget {
  const PillToggle({super.key, required this.options, required this.value, required this.onChanged});

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0x66061A24) : x.inset,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(children: [
        for (final (v, label) in options)
          Expanded(
            child: Semantics(
              selected: v == value,
              button: true,
              child: GestureDetector(
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: v == value ? (dark ? Sea.sand : Sea.reef) : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: v == value ? FontWeight.w800 : FontWeight.w700,
                      color: v == value
                          ? (dark ? Sea.abyss : Sea.sand)
                          : (dark ? Sea.mist : Sea.deep),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A slide-up sheet drawn on the water, as in the design's Log and Add
/// block sheets.
Future<T?> showWaterSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: OceanBackground(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 14),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0x80F4EDE1)
                  : const Color(0x591A6676),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 14),
          Flexible(child: builder(context)),
        ]),
      ),
    ),
  );
}

/// A design card with its padding: see-through water, 26 px corners.
class WaterCard extends StatelessWidget {
  const WaterCard({super.key, required this.children, this.gap = 8});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(height: gap),
              children[i],
            ],
          ],
        ),
      ),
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
