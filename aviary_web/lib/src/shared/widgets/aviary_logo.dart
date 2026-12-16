import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:flutter/material.dart';

/// The "A" mark: ink on goldfinch, no gradient or shadow. Drawn from the
/// mock's 28px tile (radius 25%), so the glyph fills it the same way.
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
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child: CustomPaint(painter: _AviaryMarkPainter(color: p.onGoldfinch)),
    );
  }
}

class _AviaryMarkPainter extends CustomPainter {
  const _AviaryMarkPainter({required this.color});

  final Color color;

  // The glyph from docs/design/aviary-redesign.figcraft (Header / Brand /
  // Mark), in its 28x28 tile coordinates.
  static final Path _glyph = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(0.181, 19.656)
    ..lineTo(6.015, 1.231)
    ..cubicTo(6.322, 0.31, 7.397, -0.304, 8.318, 0.157)
    ..cubicTo(8.625, 0.31, 8.932, 0.617, 9.086, 0.924)
    ..lineTo(14.92, 19.656)
    ..cubicTo(15.227, 20.577, 14.613, 21.498, 13.692, 21.652)
    ..cubicTo(12.924, 21.805, 12.156, 21.345, 11.849, 20.577)
    ..lineTo(10.007, 14.435)
    ..lineTo(5.094, 14.435)
    ..lineTo(3.251, 20.577)
    ..cubicTo(2.944, 21.498, 2.023, 21.959, 1.102, 21.652)
    ..cubicTo(0.181, 21.345, -0.28, 20.423, 0.181, 19.656)
    ..close()
    ..moveTo(6.015, 11.365)
    ..lineTo(9.086, 11.365)
    ..lineTo(7.55, 6.145)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 28)
      ..translate(6.5, 3.127)
      ..drawPath(_glyph, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _AviaryMarkPainter oldDelegate) =>
      oldDelegate.color != color;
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
