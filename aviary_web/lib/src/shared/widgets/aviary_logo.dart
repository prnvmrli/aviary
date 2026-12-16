import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:flutter/material.dart';

/// The birdcage mark as an app-icon tile: an ink cage and keyhole on a
/// goldfinch tile (T13; source SVGs in assets/branding/ and
/// docs/design/logo/). Below 24px it draws the simplified cut (no bars,
/// heavier strokes) so it still reads as a cage.
class AviaryLogoMark extends StatelessWidget {
  const AviaryLogoMark({this.size = 32, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.goldfinch,
        borderRadius: BorderRadius.circular(size * 56 / 256),
      ),
      child: CustomPaint(
        painter: _BirdcagePainter(color: p.onGoldfinch, simplified: size < 24),
      ),
    );
  }
}

class _BirdcagePainter extends CustomPainter {
  const _BirdcagePainter({required this.color, required this.simplified});

  final Color color;
  final bool simplified;

  // Geometry from the person's SVGs, in a 256x256 box.
  static final Path _cage = Path()
    ..moveTo(54, 192)
    ..lineTo(54, 130)
    ..arcToPoint(const Offset(202, 130), radius: const Radius.circular(74))
    ..lineTo(202, 192)
    ..lineTo(128, 228)
    ..close();
  static final Path _bars = Path()
    ..moveTo(91, 210)
    ..lineTo(91, 130)
    ..arcToPoint(const Offset(128, 56), radius: const Radius.elliptical(37, 74))
    ..moveTo(165, 210)
    ..lineTo(165, 130)
    ..arcToPoint(
      const Offset(128, 56),
      radius: const Radius.elliptical(37, 74),
      clockwise: false,
    );
  static final Path _keyhole = Path()
    ..moveTo(119, 138.72)
    ..arcToPoint(
      const Offset(137, 138.72),
      radius: const Radius.circular(14),
      largeArc: true,
    )
    ..lineTo(142, 180)
    ..lineTo(128, 187)
    ..lineTo(114, 180)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    Paint stroke(double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas
      ..save()
      ..scale(size.width / 256)
      // The mark sits at 80% of the tile, centred, like the app icon.
      ..translate(25.6, 25.6)
      ..scale(0.8)
      ..drawCircle(const Offset(128, 38), 12, stroke(simplified ? 20 : 12))
      ..drawPath(_cage, stroke(simplified ? 24 : 14));
    if (!simplified) canvas.drawPath(_bars, stroke(12));
    canvas
      ..drawPath(_keyhole, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _BirdcagePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.simplified != simplified;
}

class AviaryBrandLockup extends StatelessWidget {
  const AviaryBrandLockup({this.markSize = 32, this.onTap, super.key});

  final double markSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AviaryLogoMark(size: markSize),
        const SizedBox(width: 10),
        Text(
          'Aviary',
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: markSize * 0.56,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: p.ink,
          ),
        ),
      ],
    );

    if (onTap == null) return content;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: content),
    );
  }
}
