import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Sharp-cornered (radius 0) register row with a 1px bottom rule and
/// mouse-only [AviaryPalette.leaf] hover fill.
class RegisterRow extends StatefulWidget {
  const RegisterRow({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.showTopRule = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool showTopRule;

  @override
  State<RegisterRow> createState() => _RegisterRowState();
}

class _RegisterRowState extends State<RegisterRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    Widget row = MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (event) {
        if (event.kind == PointerDeviceKind.mouse && !_hovered) {
          setState(() => _hovered = true);
        }
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: Container(
        padding: widget.padding,
        decoration: BoxDecoration(
          color: _hovered ? p.leaf : Colors.transparent,
          border: _focused
              ? Border.all(color: p.focus, width: 2)
              : Border(
                  top: widget.showTopRule
                      ? BorderSide(color: p.rule, width: 1)
                      : BorderSide.none,
                  bottom: BorderSide(color: p.rule, width: 1),
                ),
        ),
        child: widget.child,
      ),
    );

    if (widget.onTap != null) {
      row = FocusableActionDetector(
        onShowFocusHighlight: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: row,
        ),
      );
    }

    return row;
  }
}
