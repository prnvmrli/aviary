import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:flutter/material.dart';

/// Raised surface container with 10px radius and a 1px [AviaryPalette.rule]
/// border.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? p.leaf,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.rule, width: 1),
      ),
      child: child,
    );
  }
}
