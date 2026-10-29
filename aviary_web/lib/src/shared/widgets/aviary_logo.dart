import 'package:flutter/material.dart';

class AviaryLogoMark extends StatelessWidget {
  const AviaryLogoMark({this.size = 40, this.borderRadius = 12, super.key});

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF4F46E5),
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: CustomPaint(
          size: Size(size * 0.58, size * 0.58),
          painter: _AviaryMarkPainter(),
        ),
      ),
    );
  }
}

class _AviaryMarkPainter extends CustomPainter {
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
      ..color = Colors.white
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
      ..color = const Color(0xFFE0E7FF)
      ..style = PaintingStyle.fill;

    canvas.drawPath(accentPath, paintAccent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class AviaryBrandLockup extends StatelessWidget {
  const AviaryBrandLockup({this.markSize = 40, this.onTap, super.key});

  final double markSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AviaryLogoMark(size: markSize, borderRadius: markSize * 0.28),
        const SizedBox(width: 12),
        Text(
          'Aviary',
          style: TextStyle(
            fontSize: markSize * 0.55,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
            color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1B4B) : const Color(0xFFEEF2FF),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF3730A3).withValues(alpha: 0.6)
                  : const Color(0xFFC7D2FE),
            ),
          ),
          child: Text(
            'REGISTRY',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
            ),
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
