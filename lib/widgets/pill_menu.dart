import 'package:flutter/material.dart';

import '../theme/anchor_theme.dart';

/// The floating menu from the design: a dark pill at the bottom; the current
/// tab shows its name, the others only their icon.
class PillMenu extends StatelessWidget {
  const PillMenu({super.key, required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  static const tabs = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Mira'),
    (Icons.calendar_today_outlined, Icons.calendar_today_rounded, 'Schedule'),
    (Icons.auto_stories_outlined, Icons.auto_stories_rounded, 'Memory'),
    (Icons.insights_outlined, Icons.insights_rounded, 'Insights'),
  ];

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    // Icons and one short name: large system text would push it off screen.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: x.nav,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: const Color(0x338CC7D1)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < tabs.length; i++)
              // Only the selected tab's name shrinks on narrow phones.
              if (i == index)
                Flexible(
                  child: _Tab(
                    icon: tabs[i].$2,
                    label: tabs[i].$3,
                    selected: true,
                    onTap: () => onSelect(i),
                  ),
                )
              else
                _Tab(
                  icon: tabs[i].$1,
                  label: tabs[i].$3,
                  selected: false,
                  onTap: () => onSelect(i),
                ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: selected ? '' : label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: selected ? 10 : 6),
            decoration: BoxDecoration(
              color: selected ? x.navSelected : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected ? x.onNavSelected : x.navIcon,
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: x.onNavSelected,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The round gold "+" beside the menu.
class GoldPlusButton extends StatelessWidget {
  const GoldPlusButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 64,
        height: 64,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: Color(0x2EE9B872), spreadRadius: 6),
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Sea.gold,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: Semantics(
              button: true,
              label: tooltip,
              child: const Icon(Icons.add_rounded, size: 32, color: Sea.abyss),
            ),
          ),
        ),
      ),
    );
  }
}
