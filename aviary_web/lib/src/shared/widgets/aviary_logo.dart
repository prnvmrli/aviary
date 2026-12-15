import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:flutter/material.dart';

/// Origami "A" mark: ink on goldfinch, no gradient or shadow.
class AviaryLogoMark extends StatelessWidget {
  const AviaryLogoMark({this.size = 32, this.borderRadius = 8, super.key});

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.goldfinch,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Center(
        child: CustomPaint(
          size: Size(size * 0.58, size * 0.58),
          painter: _AviaryMarkPainter(color: p.onGoldfinch),
        ),
      ),
    );
  }
}

class _AviaryMarkPainter extends CustomPainter {
  const _AviaryMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;

    // Stylized sharp A origami glyph
    final mainPath = Path();
    mainPath.moveTo(12.0 * scale, 2.5 * scale);
    mainPath.lineTo(3.5 * scale, 20.0 * scale);
    mainPath.lineTo(7.8 * scale, 20.0 * scale);
    mainPath.lineTo(9.5 * scale, 15.8 * scale);
    mainPath.lineTo(14.5 * scale, 15.8 * scale);
    mainPath.lineTo(16.2 * scale, 20.0 * scale);
    mainPath.lineTo(20.5 * scale, 20.0 * scale);
    mainPath.close();

    // Inner cutout
    mainPath.moveTo(12.0 * scale, 8.0 * scale);
    mainPath.lineTo(13.8 * scale, 12.8 * scale);
    mainPath.lineTo(10.2 * scale, 12.8 * scale);
    mainPath.close();

    final paintMain = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.drawPath(mainPath, paintMain);

    // Origami feather accent
    final accentPath = Path();
    accentPath.moveTo(12.0 * scale, 5.0 * scale);
    accentPath.cubicTo(
      15.0 * scale,
      8.0 * scale,
      18.0 * scale,
      10.0 * scale,
      20.0 * scale,
      10.5 * scale,
    );
    accentPath.cubicTo(
      18.5 * scale,
      12.0 * scale,
      16.5 * scale,
      12.8 * scale,
      14.5 * scale,
      13.0 * scale,
    );
    accentPath.close();

    final paintAccent = Paint()
      ..color = color.withValues(alpha: 0.72)
      ..style = PaintingStyle.fill;

    canvas.drawPath(accentPath, paintAccent);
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
        AviaryLogoMark(size: markSize, borderRadius: markSize * 0.25),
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
