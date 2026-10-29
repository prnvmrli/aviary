import 'package:flutter/material.dart';

import '../../core/theme/aviary_theme.dart';

class MasterFooter extends StatefulWidget {
  const MasterFooter({super.key});

  @override
  State<MasterFooter> createState() => _MasterFooterState();
}

class _MasterFooterState extends State<MasterFooter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    final isTest = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (!isTest) {
      _pulseController.repeat(reverse: true);
    } else {
      _pulseController.value = 1.0;
    }

    _pulseAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 860;

    final bg = isDark ? AviaryColors.darkCanvas : AviaryColors.lightCard;
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final textMuted = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: border, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: isCompact
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _telemetryPill(isDark),
                    const SizedBox(height: 12),
                    Text(
                      '© 2026 Aviary Inc. Enterprise Package Registry. All rights reserved.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    _footerLinks(textMuted),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '© 2026 Aviary Inc. Enterprise Package Registry. All rights reserved.',
                        style: TextStyle(color: textMuted, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    _telemetryPill(isDark),
                    const SizedBox(width: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: _footerLinks(textMuted),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _telemetryPill(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) {
              return Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AviaryColors.statusOperational.withValues(
                    alpha: _pulseAnimation.value,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AviaryColors.statusOperational.withValues(
                        alpha: 0.5 * _pulseAnimation.value,
                      ),
                      blurRadius: 4,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          Text(
            'All Systems Operational • sdk.aviary.dev',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              fontFamily: 'JetBrains Mono',
              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footerLinks(Color textColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _FooterLink(label: 'Documentation', color: textColor),
        const SizedBox(width: 16),
        _FooterLink(label: 'Security Policy', color: textColor),
        const SizedBox(width: 16),
        _FooterLink(label: 'API Reference', color: textColor),
        const SizedBox(width: 16),
        _FooterLink(label: 'Support', color: textColor),
      ],
    );
  }
}

class _FooterLink extends StatefulWidget {
  const _FooterLink({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  State<_FooterLink> createState() => _FooterLinkState();
}

class _FooterLinkState extends State<_FooterLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Text(
        widget.label,
        style: TextStyle(
          fontSize: 13,
          color: _hovered ? AviaryColors.primary : widget.color,
          decoration: _hovered ? TextDecoration.underline : TextDecoration.none,
        ),
      ),
    );
  }
}
