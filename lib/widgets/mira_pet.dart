import 'dart:math';

import 'package:flutter/material.dart';

import '../services/app_state.dart';

/// Mira the sea otter, as drawn in the v2 design: brown fur, cream muzzle,
/// whiskers and paws, on a Reef-coloured disc. Her eyes, mouth and cheeks
/// follow her [PetMood] (the design draws "calm"; the other moods change
/// only the face).
class MiraAvatar extends StatelessWidget {
  const MiraAvatar({super.key, this.size = 48, this.mood = PetMood.happy});

  final double size;
  final PetMood mood;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Mira the sea otter, looking ${mood.name}',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _OtterPainter(mood, ring: size >= 64)),
      ),
    );
  }
}

class _OtterPainter extends CustomPainter {
  _OtterPainter(this.mood, {required this.ring});

  final PetMood mood;
  final bool ring;

  static const fur = Color(0xFFA9805E);
  static const furDark = Color(0xFF8A6447);
  static const earInner = Color(0xFF6E4E37);
  static const muzzle = Color(0xFFF4EDE1);
  static const ink = Color(0xFF061A24);
  static const blush = Color(0xFFF09A8C);
  static const disc = Color(0xFF1A6676);

  @override
  void paint(Canvas canvas, Size s) {
    // Drawn on the design's 120 × 120 grid.
    canvas.save();
    canvas.scale(s.width / 120, s.height / 120);
    final fill = Paint();
    if (ring) {
      canvas.drawCircle(
          const Offset(60, 60),
          58,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFF8CC7D1).withValues(alpha: .35));
      canvas.drawCircle(const Offset(60, 60), 50, fill..color = disc);
    } else {
      canvas.drawCircle(const Offset(60, 60), 56, fill..color = disc);
    }

    // Ears, head, muzzle.
    for (final x in [36.0, 84.0]) {
      canvas.drawCircle(Offset(x, 36), 9, fill..color = furDark);
      canvas.drawCircle(Offset(x, 36), 4, fill..color = earInner);
    }
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 62), width: 72, height: 64), fill..color = fur);
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 75), width: 40, height: 26), fill..color = muzzle);

    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    const eyes = [Offset(46, 57), Offset(74, 57)];

    // Cheeks.
    final cheeks = switch (mood) {
      PetMood.happy || PetMood.excited => .65,
      PetMood.calm => .5,
      PetMood.sleepy => .35,
      PetMood.worried => 0.0,
    };
    if (cheeks > 0) {
      for (final x in [38.0, 82.0]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, 68), width: 10, height: 6),
            fill..color = blush.withValues(alpha: cheeks));
      }
    }

    // Eyes.
    switch (mood) {
      case PetMood.excited:
        // Happy squints: ^ ^
        for (final e in eyes) {
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 5, e.dy + 2)
                ..quadraticBezierTo(e.dx, e.dy - 6, e.dx + 5, e.dy + 2),
              stroke);
        }
      case PetMood.sleepy:
        // Closed: ‿ ‿
        for (final e in eyes) {
          canvas.drawPath(
              Path()
                ..moveTo(e.dx - 5, e.dy)
                ..quadraticBezierTo(e.dx, e.dy + 5, e.dx + 5, e.dy),
              stroke);
        }
      default:
        for (final e in eyes) {
          canvas.drawCircle(e, 4.2, fill..color = ink);
          canvas.drawCircle(e + const Offset(1.4, -1.4), 1.4, fill..color = Colors.white);
        }
        if (mood == PetMood.worried) {
          // Brows tilted up in the middle.
          canvas.drawLine(const Offset(40, 48), const Offset(50, 46), stroke);
          canvas.drawLine(const Offset(80, 48), const Offset(70, 46), stroke);
        }
    }

    // Nose.
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 69), width: 11, height: 7.2), fill..color = ink);

    // Mouth.
    switch (mood) {
      case PetMood.calm:
        canvas.drawPath(
            Path()
              ..moveTo(55, 76)
              ..quadraticBezierTo(60, 80, 65, 76),
            stroke);
      case PetMood.happy:
        canvas.drawPath(
            Path()
              ..moveTo(53, 76)
              ..quadraticBezierTo(60, 83, 67, 76),
            stroke);
      case PetMood.excited:
        final m = Path()
          ..moveTo(53, 75.5)
          ..quadraticBezierTo(60, 87, 67, 75.5)
          ..close();
        canvas.drawPath(m, fill..color = ink);
        canvas.drawOval(Rect.fromCenter(center: const Offset(60, 80), width: 6, height: 3.5), fill..color = blush);
      case PetMood.worried:
        canvas.drawPath(
            Path()
              ..moveTo(55, 79)
              ..quadraticBezierTo(60, 75, 65, 79),
            stroke);
      case PetMood.sleepy:
        canvas.drawOval(Rect.fromCenter(center: const Offset(60, 78), width: 4.5, height: 5), stroke..strokeWidth = 2);
        final z = TextPainter(
          text: const TextSpan(
              text: 'z',
              style: TextStyle(color: Color(0xFFDDF0F3), fontSize: 16, fontWeight: FontWeight.w800)),
          textDirection: TextDirection.ltr,
        )..layout();
        z.paint(canvas, const Offset(92, 14));
    }

    // Whiskers and paws.
    canvas.drawPath(
        Path()
          ..moveTo(42, 73)
          ..lineTo(30, 71)
          ..moveTo(42, 76)
          ..lineTo(31, 78)
          ..moveTo(78, 73)
          ..lineTo(90, 71)
          ..moveTo(78, 76)
          ..lineTo(89, 78),
        Paint()
          ..color = muzzle.withValues(alpha: .8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round);
    for (final x in [48.0, 72.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 92), width: 14, height: 10), fill..color = furDark);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OtterPainter old) => old.mood != mood || old.ring != ring;
}

/// Interactive Mira: gently "breathes" while idle and bounces with a heart
/// when tapped.
class MiraPet extends StatefulWidget {
  const MiraPet({super.key, required this.mood, this.size = 120, this.onPet});

  final PetMood mood;
  final double size;
  final VoidCallback? onPet;

  @override
  State<MiraPet> createState() => _MiraPetState();
}

class _MiraPetState extends State<MiraPet> with TickerProviderStateMixin {
  late final _breath = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2400))
    ..repeat(reverse: true);
  late final _bounce =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void dispose() {
    _breath.dispose();
    _bounce.dispose();
    super.dispose();
  }

  void _tap() {
    _bounce.forward(from: 0);
    widget.onPet?.call();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _tap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_breath, _bounce]),
        builder: (_, __) {
          final breathe = 1 + 0.035 * Curves.easeInOut.transform(_breath.value);
          final b = _bounce.value;
          final hop = b == 0 ? 0.0 : sin(b * pi) * widget.size * 0.12;
          return SizedBox(
            width: widget.size * 1.3,
            height: widget.size * 1.3,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.translate(
                  offset: Offset(0, -hop),
                  child: Transform.scale(
                    scaleY: breathe,
                    scaleX: 2 - breathe,
                    child: MiraAvatar(
                        size: widget.size,
                        mood: b > 0 && b < 1 ? PetMood.excited : widget.mood),
                  ),
                ),
                if (b > 0 && b < 1)
                  Positioned(
                    top: widget.size * (0.15 - 0.15 * b),
                    right: widget.size * 0.12,
                    child: Opacity(
                      opacity: 1 - b,
                      child: Text('🧡', style: TextStyle(fontSize: widget.size * 0.2)),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Things Mira says when you pet her, by mood.
const petLines = {
  PetMood.happy: [
    'Hehe, that tickles!',
    "I like hanging out with you when your phone's resting too.",
    "You're doing great this week, I can feel it.",
  ],
  PetMood.calm: [
    'Mm, scritches are nice.',
    "I'm here if you want to talk about anything.",
    "Let's keep an eye on those sneaky scrolling moments together.",
  ],
  PetMood.excited: [
    "Again! Again!",
    'Ooh, I love when you visit me!',
  ],
  PetMood.worried: [
    "I've been a little worried about you this week.",
    'Maybe we could take a tiny break together?',
    'Pets make everything better. Phones… not always.',
  ],
  PetMood.sleepy: [
    "*yawn* It's so late… should we both go to sleep?",
    "My eyes are closing… yours should too 😴",
    'Sleepy Mira says: phone on the charger, you under the blanket.',
  ],
};
