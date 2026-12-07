import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../theme/anchor_theme.dart';

/// Shown while the app loads its data: the anchor sinking below the surface
/// (design "Launch screen · below the surface"). Drawn on the design's
/// 390 × 844 frame and scaled to cover the screen.
class LaunchView extends StatefulWidget {
  const LaunchView({super.key});

  @override
  State<LaunchView> createState() => _LaunchViewState();
}

class _LaunchViewState extends State<LaunchView> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Anchor. Stay grounded. Loading',
      excludeSemantics: true,
      // Material gives the text its default style (no debug underline).
      child: Material(
        color: Sea.abyss,
        child: MediaQuery.withNoTextScaling(
          child: SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: 390,
                height: 844,
                child: Stack(children: [
                  const Positioned.fill(child: CustomPaint(painter: _DepthPainter())),
                  const Positioned(
                    left: 0,
                    right: 0,
                    top: 548,
                    child: Column(children: [
                      Text('Anchor',
                          style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 40,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .5,
                              color: Sea.sand)),
                      SizedBox(height: 8),
                      Text('Stay grounded.',
                          style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Sea.foam)),
                    ]),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 728,
                    child: Column(children: [
                      AnimatedBuilder(
                        animation: _c,
                        builder: (_, __) => Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < 3; i++) ...[
                              if (i > 0) const SizedBox(width: 10),
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Sea.gold.withValues(
                                      alpha: const [1.0, .6, .3][((_c.value * 3).floor() - i) % 3]),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text('Settling in…',
                          style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Sea.foam)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bands of deepening water, light rays, the dashed rope, the anchor,
/// bubbles and the sea floor, in design coordinates.
class _DepthPainter extends CustomPainter {
  const _DepthPainter();

  /// A wavy bottom edge: one quadratic curve, then smooth continuations
  /// (SVG "Q … T … T …").
  static Path _band(double depth, Offset c0, Offset e0, List<Offset> ends) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(390, 0)
      ..lineTo(390, depth)
      ..quadraticBezierTo(c0.dx, c0.dy, e0.dx, e0.dy);
    var ctrl = c0, end = e0;
    for (final e in ends) {
      ctrl = end * 2 - ctrl;
      p.quadraticBezierTo(ctrl.dx, ctrl.dy, e.dx, e.dy);
      end = e;
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    canvas.drawRect(Offset.zero & size, fill..color = Sea.abyss);
    for (final (color, path) in [
      (Sea.deep, _band(700, const Offset(340, 690), const Offset(292, 702), const [Offset(195, 700), Offset(98, 704), Offset(0, 698)])),
      (Sea.midWater, _band(520, const Offset(345, 508), const Offset(298, 522), const [Offset(195, 518), Offset(92, 524), Offset(0, 514)])),
      (Sea.reef, _band(330, const Offset(350, 318), const Offset(300, 332), const [Offset(195, 326), Offset(90, 334), Offset(0, 322)])),
      (Sea.shallows, _band(150, const Offset(350, 140), const Offset(300, 152), const [Offset(195, 148), Offset(88, 156), Offset(0, 146)])),
      (Sea.surface, _band(40, const Offset(358, 50), const Offset(326, 40), const [Offset(262, 40), Offset(198, 40), Offset(134, 40), Offset(70, 40), Offset(0, 42)])),
    ]) {
      canvas.drawPath(path, fill..color = color);
    }

    // Light rays.
    for (final (pts, a) in [
      (const [Offset(60, 40), Offset(104, 40), Offset(40, 620), Offset(-10, 620)], .05),
      (const [Offset(200, 40), Offset(228, 40), Offset(250, 560), Offset(196, 560)], .06),
      (const [Offset(300, 40), Offset(336, 40), Offset(420, 600), Offset(360, 600)], .04),
    ]) {
      canvas.drawPath(Path()..addPolygon(pts, true), fill..color = Colors.white.withValues(alpha: a));
    }

    // Dashed rope down to the anchor.
    final rope = Path()
      ..moveTo(208, 40)
      ..cubicTo(214, 120, 196, 200, 204, 268);
    final ropePaint = Paint()
      ..color = Sea.sand.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final PathMetric m in rope.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 2), ropePaint);
      }
    }

    // The anchor.
    canvas.save();
    canvas.translate(200, 370);
    canvas.rotate(-8 * math.pi / 180);
    canvas.scale(2.9);
    final stroke = Paint()
      ..color = Sea.sand
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(const Offset(0, -37), 7, stroke);
    canvas.drawLine(const Offset(0, -30), const Offset(0, 37), stroke);
    canvas.drawLine(const Offset(-15, -20), const Offset(15, -20), stroke);
    canvas.drawPath(
        Path()
          ..moveTo(-29, 10)
          ..quadraticBezierTo(-25, 37, 0, 37)
          ..quadraticBezierTo(25, 37, 29, 10),
        stroke);
    canvas.drawPath(
        Path()
          ..moveTo(-36, 16)
          ..lineTo(-29, 7)
          ..lineTo(-22, 15),
        stroke);
    canvas.drawPath(
        Path()
          ..moveTo(22, 15)
          ..lineTo(29, 7)
          ..lineTo(36, 16),
        stroke);
    canvas.restore();

    // Bubbles.
    for (final (c, r, w, a) in [
      (const Offset(122, 300), 6.0, 2.5, .8),
      (const Offset(108, 250), 4.0, 2.0, .6),
      (const Offset(130, 206), 2.5, 2.0, .45),
      (const Offset(292, 340), 5.0, 2.5, .75),
      (const Offset(304, 286), 3.0, 2.0, .5),
    ]) {
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..color = Sea.surface.withValues(alpha: a)
            ..style = PaintingStyle.stroke
            ..strokeWidth = w);
    }

    // Sea floor and weed.
    final floor = Path()
      ..moveTo(0, 844)
      ..lineTo(0, 790)
      ..quadraticBezierTo(60, 770, 120, 786)
      ..quadraticBezierTo(180, 802, 250, 780)
      ..quadraticBezierTo(320, 758, 390, 788)
      ..lineTo(390, 844)
      ..close();
    canvas.drawPath(floor, fill..color = const Color(0xFF0F3A47));
    final weed = Paint()
      ..color = Sea.shallows.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(40, 790)
          ..cubicTo(44, 760, 36, 744, 46, 724)
          ..moveTo(52, 788)
          ..cubicTo(58, 768, 64, 756, 60, 740)
          ..moveTo(340, 786)
          ..cubicTo(336, 762, 346, 748, 338, 728),
        weed);
  }

  @override
  bool shouldRepaint(_DepthPainter old) => false;
}
