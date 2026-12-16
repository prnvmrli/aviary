import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Visual variant of [AviaryButton].
enum AviaryButtonVariant { primary, outlined, text }

/// Field-register button with 0.97 press scale, busy state, mouse-only hover,
/// and 2px keyboard focus ring.
class AviaryButton extends StatefulWidget {
  const AviaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AviaryButtonVariant.primary,
    this.busy = false,
    this.busyLabel,
    this.icon,
    this.expanded = false,
    this.foregroundColor,
    this.padding,
    this.minHeight = 38,
  });

  final String label;
  final VoidCallback? onPressed;
  final AviaryButtonVariant variant;
  final bool busy;
  final String? busyLabel;
  final Widget? icon;
  final bool expanded;
  final Color? foregroundColor;
  final EdgeInsetsGeometry? padding;

  /// 38 for standalone buttons; inline table actions use 24 (the WCAG
  /// minimum target) so their label lines up with the text around them.
  final double minHeight;

  @override
  State<AviaryButton> createState() => _AviaryButtonState();
}

class _AviaryButtonState extends State<AviaryButton>
    with SingleTickerProviderStateMixin {
  static const _pressCurve = Cubic(0.23, 1, 0.32, 1);
  static const _pressDuration = Duration(milliseconds: 120);
  static const _releaseDuration = Duration(milliseconds: 160);

  late final AnimationController _scaleController;
  late final Animation<double> _scaleAnimation;

  bool _hovered = false;
  bool _focused = false;
  bool _disableAnimations = false;

  bool get _enabled => widget.onPressed != null && !widget.busy;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      vsync: this,
      duration: _pressDuration,
      reverseDuration: _releaseDuration,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(
        parent: _scaleController,
        curve: _pressCurve,
        reverseCurve: _pressCurve,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  void _setPressed(bool pressed) {
    if (!mounted || !_enabled || _disableAnimations) return;
    if (pressed) {
      _scaleController.forward();
    } else {
      _scaleController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final (bg, fg, border) = _resolveColors(p);

    final effectivePadding =
        widget.padding ??
        switch (widget.variant) {
          AviaryButtonVariant.text => const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          _ => const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        };

    final displayLabel = widget.busy
        ? (widget.busyLabel ?? widget.label)
        : widget.label;

    final content = Row(
      mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.busy) ...[
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(fg),
            ),
          ),
          const SizedBox(width: 8),
        ] else if (widget.icon != null) ...[
          IconTheme(
            data: IconThemeData(color: fg, size: 16),
            child: widget.icon!,
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            displayLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              fontWeight: widget.variant == AviaryButtonVariant.primary
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: fg,
              height: 1.2,
            ),
          ),
        ),
      ],
    );

    Widget button = FocusableActionDetector(
      enabled: _enabled,
      onShowFocusHighlight: (focused) {
        if (_focused != focused) {
          setState(() => _focused = focused);
        }
      },
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (_enabled) widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (event) {
          if (event.kind == PointerDeviceKind.mouse && _enabled && !_hovered) {
            setState(() => _hovered = true);
          }
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: _enabled ? widget.onPressed : null,
          child: Container(
            constraints: BoxConstraints(minHeight: widget.minHeight),
            padding: effectivePadding,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(4),
              border: border,
            ),
            foregroundDecoration: _focused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: p.focus, width: 2),
                  )
                : null,
            child: content,
          ),
        ),
      ),
    );

    if (!disableAnimations) {
      button = ScaleTransition(scale: _scaleAnimation, child: button);
    }

    if (widget.expanded) {
      button = SizedBox(width: double.infinity, child: button);
    }

    return Semantics(
      button: true,
      enabled: _enabled,
      excludeSemantics: true,
      label: displayLabel,
      onTap: _enabled ? widget.onPressed : null,
      child: button,
    );
  }

  (Color, Color, Border?) _resolveColors(AviaryPalette p) {
    final customFg = widget.foregroundColor;
    switch (widget.variant) {
      case AviaryButtonVariant.primary:
        if (widget.busy) {
          return (p.goldfinch.withValues(alpha: 0.65), p.mossInk, null);
        }
        if (!_enabled) {
          return (
            p.goldfinch.withValues(alpha: 0.45),
            p.onGoldfinch.withValues(alpha: 0.5),
            null,
          );
        }
        return (
          _hovered ? p.goldfinchHover : p.goldfinch,
          customFg ?? p.onGoldfinch,
          null,
        );
      case AviaryButtonVariant.outlined:
        final fg = customFg ?? (_enabled ? p.ink : p.mossInk);
        return (
          _hovered && _enabled ? p.paper : p.leaf,
          fg,
          Border.all(color: p.rule, width: 1),
        );
      case AviaryButtonVariant.text:
        final fg = customFg ?? p.mossInk;
        return (
          _hovered && _enabled
              ? p.ink.withValues(alpha: 0.05)
              : Colors.transparent,
          _enabled ? fg : p.mossInk.withValues(alpha: 0.5),
          null,
        );
    }
  }
}
