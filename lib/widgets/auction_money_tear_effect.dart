import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A lightweight, locally-rendered tear effect. No image, video, network,
/// or platform dependency; all motion is painted on the canvas.
class AuctionMoneyTearEffect extends StatefulWidget {
  const AuctionMoneyTearEffect({super.key, required this.onFinished});
  final VoidCallback onFinished;

  @override
  State<AuctionMoneyTearEffect> createState() => _AuctionMoneyTearEffectState();
}

class _AuctionMoneyTearEffectState extends State<AuctionMoneyTearEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 920),
  )..forward();

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _MoneyTearPainter(_controller.value),
            size: Size.infinite,
          ),
        ),
      );
}

class _TearParticle {
  const _TearParticle(this.angle, this.distanceFactor, this.radius);
  final double angle;
  final double distanceFactor;
  final double radius;
}

class _MoneyTearPainter extends CustomPainter {
  _MoneyTearPainter(this.progress);
  final double progress;

  // Fixed particles avoid constructing a Random and regenerating values on
  // every animation frame, while keeping the effect deterministic.
  static final List<_TearParticle> _particles = List.generate(26, (index) {
    final random = math.Random(41 + index);
    return _TearParticle(
      random.nextDouble() * math.pi * 2,
      random.nextDouble(),
      1.5 + random.nextDouble() * 3.0,
    );
  }, growable: false);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || progress >= 1) return;
    final center = Offset(size.width * .5, size.height * .48);
    final fade = (1 - Curves.easeIn.transform(progress)).clamp(0.0, 1.0).toDouble();
    final spread = Curves.easeOutCubic.transform(progress);
    final scale = 0.72 + 0.28 * math.sin(math.pi * progress).abs();
    final w = math.min(size.width * .58, 250.0).toDouble() * scale;
    final h = w * .49;
    final rect = Rect.fromCenter(center: center, width: w, height: h);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.black.withOpacity(.13 * fade),
    );

    final glow = Paint()
      ..color = const Color(0xFFB8F5C5).withOpacity(.42 * fade)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(7), const Radius.circular(9)),
      glow,
    );

    final leftShift = Offset(-w * .31 * spread, -h * .13 * spread);
    final rightShift = Offset(w * .31 * spread, h * .13 * spread);
    _drawHalf(canvas, rect, true, leftShift, -0.10 * spread, fade);
    _drawHalf(canvas, rect, false, rightShift, 0.10 * spread, fade);

    final crack = Path()
      ..moveTo(center.dx, rect.top - h * .08)
      ..lineTo(center.dx - w * .035, center.dy - h * .20)
      ..lineTo(center.dx + w * .025, center.dy - h * .02)
      ..lineTo(center.dx - w * .025, center.dy + h * .15)
      ..lineTo(center.dx + w * .02, rect.bottom + h * .06);
    canvas.drawPath(
      crack,
      Paint()
        ..color = const Color(0xFFFFF3C4).withOpacity(fade)
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    for (var i = 0; i < _particles.length; i++) {
      final particle = _particles[i];
      final distance = (18 + particle.distanceFactor * w * .42) * spread;
      final point = center +
          Offset(
            math.cos(particle.angle) * distance,
            math.sin(particle.angle) * distance,
          );
      final radius = particle.radius * (1 - progress * .35);
      final paint = Paint()
        ..color = (i.isEven
                ? const Color(0xFFFFE7A3)
                : const Color(0xFFB6F4C4))
            .withOpacity(fade);
      canvas.drawCircle(point, radius, paint);
    }
  }

  void _drawHalf(
    Canvas canvas,
    Rect base,
    bool left,
    Offset shift,
    double rotation,
    double opacity,
  ) {
    final half = Path();
    final mid = base.center.dx;
    if (left) {
      half.moveTo(base.left, base.top);
      half.lineTo(mid, base.top);
      half.lineTo(mid - 5, base.top + base.height * .23);
      half.lineTo(mid + 3, base.top + base.height * .47);
      half.lineTo(mid - 4, base.top + base.height * .72);
      half.lineTo(mid, base.bottom);
      half.lineTo(base.left, base.bottom);
    } else {
      half.moveTo(mid, base.top);
      half.lineTo(base.right, base.top);
      half.lineTo(base.right, base.bottom);
      half.lineTo(mid, base.bottom);
      half.lineTo(mid - 4, base.top + base.height * .72);
      half.lineTo(mid + 3, base.top + base.height * .47);
      half.lineTo(mid - 5, base.top + base.height * .23);
    }
    half.close();

    canvas.save();
    final pivot = base.center;
    canvas.translate(pivot.dx + shift.dx, pivot.dy + shift.dy);
    canvas.rotate(rotation);
    canvas.translate(-pivot.dx, -pivot.dy);
    canvas.drawShadow(half, Colors.black.withOpacity(.30 * opacity), 8, true);
    canvas.save();
    canvas.clipPath(half);

    final fill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0B704B), Color(0xFF15965F), Color(0xFF075438)],
      ).createShader(base);
    canvas.drawRect(base, fill);

    final border = Paint()
      ..color = const Color(0xFFFFE5A0).withOpacity(.86 * opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRRect(
      RRect.fromRectAndRadius(base.deflate(7), const Radius.circular(5)),
      border,
    );

    final inner = Paint()
      ..color = const Color(0xFFC8E9B8).withOpacity(.34 * opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (var i = 0; i < 7; i++) {
      final y = base.top + 13 + i * (base.height - 26) / 7;
      canvas.drawLine(Offset(base.left + 12, y), Offset(base.right - 12, y), inner);
    }
    canvas.drawCircle(base.center, base.height * .25, border);
    canvas.drawCircle(base.center, base.height * .18, inner);

    final textPainter = TextPainter(
      text: TextSpan(
        text: left ? 'PHONEK' : 'SDG',
        style: TextStyle(
          color: const Color(0xFFFFE8B1).withOpacity(.92 * opacity),
          fontSize: base.height * .15,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.4,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(
        base.center.dx - textPainter.width / 2,
        base.center.dy - textPainter.height / 2,
      ),
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MoneyTearPainter oldDelegate) =>
      oldDelegate.progress != progress;
}