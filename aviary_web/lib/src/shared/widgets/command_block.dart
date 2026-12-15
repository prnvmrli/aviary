import 'dart:async';
import 'dart:ui';

import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/shared/widgets/aviary_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum _CopyStatus { idle, copied, failed }

/// Ink-coloured monospace command or token block with a Copy button that
/// crossfades to "Copied" (or "Select and copy" on clipboard error) in 150ms
/// (with 2px blur), holds 2s, and reverts.
class CommandBlock extends StatefulWidget {
  const CommandBlock({
    super.key,
    required this.command,
    this.copyText,
    this.copyLabel = 'Copy',
    this.copiedLabel = 'Copied',
    this.copyFailedLabel = 'Select and copy',
    this.notice,
    this.showPrompt = false,
    this.inlineButton = false,
    this.expandButton = false,
    this.onCopied,
  });

  final String command;
  final String? copyText;
  final String copyLabel;
  final String copiedLabel;
  final String copyFailedLabel;
  final String? notice;
  final bool showPrompt;
  final bool inlineButton;
  final bool expandButton;
  final VoidCallback? onCopied;

  @override
  State<CommandBlock> createState() => _CommandBlockState();
}

class _CommandBlockState extends State<CommandBlock> {
  static const _fadeDuration = Duration(milliseconds: 150);
  static const _holdDuration = Duration(seconds: 2);

  _CopyStatus _status = _CopyStatus.idle;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleCopy() async {
    var nextStatus = _CopyStatus.copied;
    try {
      await Clipboard.setData(
        ClipboardData(text: widget.copyText ?? widget.command),
      );
      widget.onCopied?.call();
    } catch (_) {
      nextStatus = _CopyStatus.failed;
    }
    if (!mounted) return;
    _resetTimer?.cancel();
    setState(() => _status = nextStatus);
    _resetTimer = Timer(_holdDuration, () {
      if (mounted) {
        setState(() => _status = _CopyStatus.idle);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.notice != null) ...[
          Text(
            widget.notice!,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: p.goldfinch,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showPrompt) ...[
              Text(
                r'$ ',
                style: TextStyle(
                  fontFamily: kMonoFontFamily,
                  fontSize: 13,
                  color: p.goldfinch,
                  height: 1.5,
                ),
              ),
            ],
            Expanded(
              child: SelectableText(
                widget.command,
                style: TextStyle(
                  fontFamily: kMonoFontFamily,
                  fontSize: 13,
                  color: p.commandFg,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final buttonLabel = switch (_status) {
      _CopyStatus.idle => widget.copyLabel,
      _CopyStatus.copied => widget.copiedLabel,
      _CopyStatus.failed => widget.copyFailedLabel,
    };
    final button = AviaryButton(
      key: const ValueKey('command_block_copy_button'),
      label: buttonLabel,
      expanded: widget.expandButton,
      icon: _status == _CopyStatus.copied
          ? const Icon(Icons.check, size: 15)
          : null,
      onPressed: _handleCopy,
    );

    final animatedButton = AnimatedSwitcher(
      duration: _fadeDuration,
      transitionBuilder: (child, animation) {
        if (disableAnimations) {
          return FadeTransition(opacity: animation, child: child);
        }
        return AnimatedBuilder(
          animation: animation,
          builder: (context, childWidget) {
            final sigma = (1.0 - animation.value) * 2.0;
            return ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: FadeTransition(opacity: animation, child: childWidget),
            );
          },
          child: child,
        );
      },
      child: KeyedSubtree(key: ValueKey(_status), child: button),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.commandBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: widget.inlineButton
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: textBlock),
                const SizedBox(width: 16),
                animatedButton,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [textBlock, const SizedBox(height: 14), animatedButton],
            ),
    );
  }
}
