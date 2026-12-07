import 'package:flutter/material.dart';

/// The underwater palette from the design (Anchor — App Design Overview,
/// 7 Dec 2026): light near the surface, darker further down. Sand and gold
/// carry over from the app icon.
abstract final class Sea {
  static const surface = Color(0xFF8CC7D1); // highlights, light rays, small labels
  static const shallows = Color(0xFF2E8A99); // primary buttons, chart bars
  static const reef = Color(0xFF1A6676); // raised cards, selected menu tab
  static const midWater = Color(0xFF0F4C5C); // cards, sheets
  static const deep = Color(0xFF0A2E3B); // surfaces, menu bar
  static const abyss = Color(0xFF061A24); // darkest ink
  static const sand = Color(0xFFF4EDE1); // text, icons, your own chat bubbles
  static const gold = Color(0xFFE9B872); // accent, main actions, progress
  static const foam = Color(0xFFB9DDE3); // secondary text on water
  static const mist = Color(0xFFDDF0F3); // date line, unselected tab text

  // Risk: seafoam / gold / coral.
  static const low = Color(0xFF5CCFA0);
  static const medium = gold;
  static const high = Color(0xFFF07A7A);

  // Schedule blocks.
  static const blockFolder = surface;
  static const blockWork = gold;
  static const blockPersonal = Color(0xFFF4A79A);
}

/// Colours the Material scheme has no slot for: the background gradient,
/// see-through cards, the inset wells inside cards, section labels, the
/// menu. Read with `AnchorColors.of(context)`.
@immutable
class AnchorColors extends ThemeExtension<AnchorColors> {
  const AnchorColors({
    required this.gradient,
    required this.band,
    required this.ray,
    required this.bubble,
    required this.card,
    required this.cardBorder,
    required this.inset,
    required this.label,
    required this.muted,
    required this.nav,
    required this.navSelected,
    required this.onNavSelected,
    required this.navIcon,
  });

  /// Top to bottom.
  final List<Color> gradient;

  /// The soft wavy bands that darken each layer below them.
  final Color band;
  final Color ray;
  final Color bubble;

  /// Cards: see-through Mid-water with a faint light edge.
  final Color card;
  final Color cardBorder;

  /// Wells inside a card (stat tiles, tags, tracks).
  final Color inset;

  /// Small spaced capital labels ("SCREEN TIME TODAY").
  final Color label;

  /// Secondary text.
  final Color muted;
  final Color nav;
  final Color navSelected;
  final Color onNavSelected;
  final Color navIcon;

  static AnchorColors of(BuildContext context) => Theme.of(context).extension<AnchorColors>()!;

  static const water = AnchorColors(
    gradient: [Color(0xFF2A7C8C), Color(0xFF1B6475), Color(0xFF11495A), Color(0xFF0B3442)],
    band: Color(0x1A061A24),
    ray: Color(0x0FFFFFFF),
    bubble: Color(0x598CC7D1),
    card: Color(0x9E0C404E), // rgba(12,64,78,0.62)
    cardBorder: Color(0x2E8CC7D1),
    inset: Color(0x73061A24),
    label: Sea.surface,
    muted: Sea.foam,
    nav: Color(0xF00A2E3B),
    navSelected: Sea.reef,
    onNavSelected: Sea.sand,
    navIcon: Sea.foam,
  );

  /// Light version: sunlit shallows. Not in the design; built from the same
  /// palette (sand, Reef, gold) for phones in light mode.
  static const shallowsLight = AnchorColors(
    gradient: [Color(0xFFF7F1E6), Color(0xFFEEF3EE), Color(0xFFDDEDEE), Color(0xFFC9E3E7)],
    band: Color(0x0D1A6676),
    ray: Color(0x66FFFFFF),
    bubble: Color(0x592E8A99),
    card: Color(0xB8FFFFFF),
    cardBorder: Color(0x261A6676),
    inset: Color(0x141A6676),
    label: Sea.reef,
    muted: Color(0xFF41656E),
    nav: Color(0xF00A2E3B),
    navSelected: Sea.reef,
    onNavSelected: Sea.sand,
    navIcon: Sea.foam,
  );

  @override
  AnchorColors copyWith() => this;

  @override
  AnchorColors lerp(AnchorColors? other, double t) => t < .5 || other == null ? this : other;
}

const _fredoka = 'Fredoka';
const _nunito = 'Nunito';

ThemeData anchorTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final x = dark ? AnchorColors.water : AnchorColors.shallowsLight;
  final ink = dark ? Sea.sand : Sea.deep;
  final sheet = dark ? Sea.deep : const Color(0xFFFBF7F0);
  final scheme = dark
      ? const ColorScheme(
          brightness: Brightness.dark,
          primary: Sea.gold,
          onPrimary: Sea.abyss,
          primaryContainer: Sea.reef,
          onPrimaryContainer: Sea.sand,
          secondary: Sea.shallows,
          onSecondary: Sea.sand,
          secondaryContainer: Sea.reef,
          onSecondaryContainer: Sea.sand,
          tertiary: Sea.surface,
          onTertiary: Sea.abyss,
          tertiaryContainer: Sea.midWater,
          onTertiaryContainer: Sea.sand,
          error: Sea.high,
          onError: Sea.abyss,
          surface: Sea.deep,
          onSurface: Sea.sand,
          onSurfaceVariant: Sea.foam,
          surfaceContainerLowest: Color(0xFF082733),
          surfaceContainerLow: Color(0xFF0B3442),
          surfaceContainer: Sea.midWater,
          surfaceContainerHigh: Color(0xFF135563),
          surfaceContainerHighest: Sea.reef,
          outline: Color(0xFF5D97A3),
          outlineVariant: Color(0xFF235E6C),
          inverseSurface: Sea.sand,
          onInverseSurface: Sea.abyss,
          inversePrimary: Sea.reef,
          shadow: Colors.black,
          scrim: Colors.black,
        )
      : const ColorScheme(
          brightness: Brightness.light,
          primary: Sea.reef,
          onPrimary: Sea.sand,
          primaryContainer: Color(0xFFCFE6EA),
          onPrimaryContainer: Sea.deep,
          secondary: Sea.shallows,
          onSecondary: Colors.white,
          secondaryContainer: Color(0xFFCFE6EA),
          onSecondaryContainer: Sea.deep,
          tertiary: Color(0xFFB07A2E),
          onTertiary: Colors.white,
          tertiaryContainer: Color(0xFFF6E4C6),
          onTertiaryContainer: Color(0xFF3D2A0E),
          error: Color(0xFFC2414B),
          onError: Colors.white,
          surface: Color(0xFFFBF7F0),
          onSurface: Sea.deep,
          onSurfaceVariant: Color(0xFF41656E),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Color(0xFFF4EFE6),
          surfaceContainer: Color(0xFFEAF2F1),
          surfaceContainerHigh: Color(0xFFDDEBEA),
          surfaceContainerHighest: Color(0xFFCFE3E4),
          outline: Color(0xFF7FA2AA),
          outlineVariant: Color(0xFFC5DADD),
          inverseSurface: Sea.deep,
          onInverseSurface: Sea.sand,
          inversePrimary: Sea.surface,
          shadow: Colors.black,
          scrim: Colors.black,
        );

  final base = ThemeData(brightness: b, useMaterial3: true, fontFamily: _nunito);
  final t = base.textTheme.apply(bodyColor: ink, displayColor: ink);
  TextStyle? round(TextStyle? s) => s?.copyWith(fontFamily: _fredoka, fontWeight: FontWeight.w600);
  final text = t.copyWith(
    displayLarge: round(t.displayLarge),
    displayMedium: round(t.displayMedium),
    displaySmall: round(t.displaySmall),
    headlineLarge: round(t.headlineLarge),
    headlineMedium: round(t.headlineMedium),
    headlineSmall: round(t.headlineSmall),
    titleLarge: round(t.titleLarge),
    titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w800),
    labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w800),
    labelMedium: t.labelMedium?.copyWith(fontWeight: FontWeight.w700),
  );
  final pill = WidgetStatePropertyAll<OutlinedBorder>(const StadiumBorder());
  bool sel(Set<WidgetState> s) => s.contains(WidgetState.selected);
  final chipOff = dark ? const Color(0x990F4C5C) : x.inset;
  final chipOn = dark ? Sea.sand : Sea.reef;
  final onChipOn = dark ? Sea.abyss : Sea.sand;

  return base.copyWith(
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: sheet,
    extensions: [x],
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      foregroundColor: ink,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: _fredoka, fontWeight: FontWeight.w600, fontSize: 24, color: ink),
    ),
    cardTheme: CardTheme(
      elevation: 0,
      color: x.card,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: x.cardBorder),
      ),
    ),
    listTileTheme: ListTileThemeData(iconColor: x.label, textColor: ink),
    iconTheme: IconThemeData(color: ink),
    dividerTheme: DividerThemeData(color: x.cardBorder),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: x.inset,
      labelStyle: TextStyle(color: x.muted),
      hintStyle: TextStyle(color: x.muted),
      prefixIconColor: x.label,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: dark ? Sea.surface : Sea.reef, width: 1.5),
      ),
    ),
    // Main actions: gold with dark ink, in both themes.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Sea.gold,
        foregroundColor: Sea.abyss,
        disabledBackgroundColor: x.inset,
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(fontFamily: _nunito, fontWeight: FontWeight.w800, fontSize: 15),
      ).copyWith(shape: pill),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        side: BorderSide(color: dark ? const Color(0x668CC7D1) : const Color(0x661A6676)),
        minimumSize: const Size(64, 44),
        textStyle: const TextStyle(fontFamily: _nunito, fontWeight: FontWeight.w800),
      ).copyWith(shape: pill),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: dark ? Sea.gold : Sea.reef,
        textStyle: const TextStyle(fontFamily: _nunito, fontWeight: FontWeight.w800),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Sea.gold,
      foregroundColor: Sea.abyss,
      shape: StadiumBorder(),
    ),
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.resolveWith((s) => sel(s) ? chipOn : chipOff),
      labelStyle: TextStyle(
        fontFamily: _nunito,
        fontWeight: FontWeight.w700,
        color: WidgetStateColor.resolveWith((s) => sel(s) ? onChipOn : ink),
      ),
      side: WidgetStateBorderSide.resolveWith(
          (s) => BorderSide(color: sel(s) ? chipOn : x.cardBorder)),
      checkmarkColor: onChipOn,
      iconTheme: IconThemeData(color: x.label, size: 18),
      shape: const StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => sel(s) ? chipOn : x.inset),
        foregroundColor: WidgetStateProperty.resolveWith((s) => sel(s) ? onChipOn : ink),
        side: WidgetStatePropertyAll(BorderSide(color: x.cardBorder)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: _nunito, fontWeight: FontWeight.w800)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => sel(s) ? Sea.abyss : (dark ? Sea.foam : Sea.reef)),
      trackColor: WidgetStateProperty.resolveWith((s) => sel(s) ? Sea.gold : x.inset),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: Sea.gold,
      thumbColor: Sea.gold,
      inactiveTrackColor: x.inset,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: Sea.gold, linearTrackColor: x.inset),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: sheet,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: dark ? Sea.surface : Sea.reef,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    ),
    dialogTheme: DialogTheme(
      backgroundColor: sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(fontFamily: _fredoka, fontWeight: FontWeight.w600, fontSize: 22, color: ink),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? Sea.sand : Sea.deep,
      contentTextStyle: TextStyle(fontFamily: _nunito, fontWeight: FontWeight.w600, color: dark ? Sea.abyss : Sea.sand),
      actionTextColor: dark ? Sea.reef : Sea.gold,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    timePickerTheme: TimePickerThemeData(backgroundColor: sheet),
    datePickerTheme: DatePickerThemeData(backgroundColor: sheet, surfaceTintColor: Colors.transparent),
  );
}

/// The water behind every screen: a depth gradient with wavy bands, two
/// light rays from the surface and a few bubbles.
class OceanBackground extends StatelessWidget {
  const OceanBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final x = AnchorColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: x.gradient,
          stops: const [0, .3, .65, 1],
        ),
      ),
      child: CustomPaint(painter: _WaterPainter(x), child: child),
    );
  }
}

class _WaterPainter extends CustomPainter {
  _WaterPainter(this.x);

  final AnchorColors x;

  @override
  void paint(Canvas canvas, Size s) {
    // Coordinates from the 390 × 844 design, scaled.
    double px(double v) => v / 390 * s.width;
    double py(double v) => v / 844 * s.height;
    final band = Paint()..color = x.band;
    for (final y in [200.0, 430.0, 650.0]) {
      final p = Path()..moveTo(0, py(y));
      p.quadraticBezierTo(px(50), py(y - 8), px(110), py(y + 2));
      p.quadraticBezierTo(px(170), py(y + 10), px(230), py(y - 2));
      p.quadraticBezierTo(px(310), py(y - 12), px(390), py(y + 4));
      p
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close();
      canvas.drawPath(p, band);
    }
    final ray = Paint()..color = x.ray;
    canvas.drawPath(
        Path()
          ..moveTo(px(40), 0)
          ..lineTo(px(90), 0)
          ..lineTo(px(150), py(560))
          ..lineTo(px(80), py(560))
          ..close(),
        ray);
    canvas.drawPath(
        Path()
          ..moveTo(px(230), 0)
          ..lineTo(px(260), 0)
          ..lineTo(px(300), py(480))
          ..lineTo(px(250), py(480))
          ..close(),
        ray..color = x.ray.withValues(alpha: x.ray.a * .8));
    final bubble = Paint()
      ..color = x.bubble
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(Offset(px(352), py(132)), 5, bubble);
    canvas.drawCircle(Offset(px(340), py(98)), 3, bubble);
    canvas.drawCircle(Offset(px(28), py(470)), 4, bubble);
  }

  @override
  bool shouldRepaint(_WaterPainter old) => old.x != x;
}

/// Small spaced capital label above a section, e.g. "SCREEN TIME TODAY".
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text.toUpperCase(),
      style: TextStyle(
        fontFamily: _nunito,
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
        color: AnchorColors.of(context).label,
      ),
    );
    if (trailing == null) return label;
    return Row(children: [Expanded(child: label), trailing!]);
  }
}
