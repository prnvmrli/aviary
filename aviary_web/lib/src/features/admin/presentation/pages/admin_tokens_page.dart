import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../core/theme/aviary_theme.dart';
import '../../../../l10n/app_localizations_ext.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/aviary_button.dart';
import '../../../../shared/widgets/command_block.dart';
import '../../../../shared/widgets/panel.dart';
import '../../../../shared/widgets/register_row.dart';
import '../../data/admin_models.dart';
import '../../data/admin_repository.dart';
import '../bloc/admin_tokens_cubit.dart';

class AdminTokensPage extends StatefulWidget {
  const AdminTokensPage({
    required this.authSession,
    required this.adminRepository,
    super.key,
  });

  final AuthSession authSession;
  final AdminRepository adminRepository;

  @override
  State<AdminTokensPage> createState() => _AdminTokensPageState();
}

class _AdminTokensPageState extends State<AdminTokensPage> {
  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final role = widget.authSession.userRole ?? 'customer';
    final tokenHelpText = (role == 'admin' || role == 'developer')
        ? l10n.tokenHelpPublish
        : l10n.tokenHelpDownload;

    return BlocProvider(
      create: (_) =>
          AdminTokensCubit(adminRepository: widget.adminRepository)..load(),
      child: AppScaffold(
        authSession: widget.authSession,
        searchQuery: null,
        onSearch: (value) => _search(context, value),
        body: BlocBuilder<AdminTokensCubit, AdminTokensState>(
          builder: (context, state) {
            final cubit = context.read<AdminTokensCubit>();
            final isCompact = MediaQuery.sizeOf(context).width < kCompactWidth;
            final hasCreatedToken =
                state.createdToken != null && state.createdToken!.isNotEmpty;
            final noticeText = _noticeText(l10n, state.notice);

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 16 : 24,
                vertical: isCompact ? 24 : 36,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(context, isCompact),
                      const SizedBox(height: 28),
                      _buildIssuePanel(
                        context,
                        state: state,
                        cubit: cubit,
                        isCompact: isCompact,
                        hasCreatedToken: hasCreatedToken,
                        tokenHelpText: tokenHelpText,
                        noticeText: noticeText,
                      ),
                      const SizedBox(height: 32),
                      _buildTokensTable(context, state, cubit, isCompact, p),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isCompact) {
    final l10n = context.l10n;
    final p = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.tokensNav,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: isCompact ? 24 : 36,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.15,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Text(
            l10n.tokensSubtitle,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              height: 1.45,
              color: p.mossInk,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIssuePanel(
    BuildContext context, {
    required AdminTokensState state,
    required AdminTokensCubit cubit,
    required bool isCompact,
    required bool hasCreatedToken,
    required String tokenHelpText,
    required String? noticeText,
  }) {
    final l10n = context.l10n;
    final p = context.palette;

    final nameField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.tokenNameLabel,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _nameController,
          focusNode: _nameFocusNode,
          onChanged: cubit.setTokenName,
          style: TextStyle(
            fontFamily: kMonoFontFamily,
            fontSize: 13,
            color: p.ink,
          ),
          decoration: InputDecoration(
            hintText: 'ci-northwind-main',
            hintStyle: TextStyle(
              fontFamily: kMonoFontFamily,
              fontSize: 13,
              color: p.mossInk,
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
          ),
        ),
      ],
    );

    final belongsToField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.belongsToLabel,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: p.leaf,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: p.rule),
          ),
          child: Text(
            widget.authSession.ownerName ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              color: p.ink,
            ),
          ),
        ),
      ],
    );

    final expiresField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.expiresLabel,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 6),
        _TokenSelect<String>(
          value: state.expiryDays,
          options: [
            _TokenSelectOption(value: '', label: l10n.never),
            _TokenSelectOption(value: '30', label: l10n.durationDays(30)),
            _TokenSelectOption(value: '90', label: l10n.durationDays(90)),
            _TokenSelectOption(value: '365', label: l10n.durationMonths(12)),
          ],
          onChanged: cubit.setExpiryDays,
        ),
      ],
    );

    final issueButton = AviaryButton(
      label: hasCreatedToken ? l10n.issueAnother : l10n.issueTokenCta,
      variant: hasCreatedToken
          ? AviaryButtonVariant.outlined
          : AviaryButtonVariant.primary,
      busy: state.loading && !hasCreatedToken,
      expanded: isCompact,
      onPressed: hasCreatedToken
          ? () {
              _nameController.clear();
              cubit.clearCreatedToken();
              _nameFocusNode.requestFocus();
            }
          : (state.loading ? null : cubit.createToken),
    );

    return Panel(
      padding: EdgeInsets.all(isCompact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.issueTokenHeading,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              height: 1.35,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 16),
          if (isCompact)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                nameField,
                const SizedBox(height: 12),
                belongsToField,
                const SizedBox(height: 12),
                expiresField,
                const SizedBox(height: 16),
                issueButton,
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(flex: 3, child: nameField),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: belongsToField),
                const SizedBox(width: 12),
                SizedBox(width: 160, child: expiresField),
                const SizedBox(width: 12),
                issueButton,
              ],
            ),
          const SizedBox(height: 10),
          Text(
            tokenHelpText,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 13,
              height: 1.45,
              color: p.mossInk,
            ),
          ),
          if (state.errorMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              state.errorMessage!,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 13,
                height: 1.45,
                color: p.rust,
              ),
            ),
          ] else if (noticeText != null && !hasCreatedToken) ...[
            const SizedBox(height: 10),
            Text(
              noticeText,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 13,
                height: 1.45,
                color: p.mossInk,
              ),
            ),
          ],
          if (hasCreatedToken) ...[
            const SizedBox(height: 16),
            CommandBlock(
              command: state.createdToken!,
              notice: l10n.tokenShownOnceWarning,
              copyLabel: l10n.copyToken,
              copiedLabel: l10n.copied,
              copyFailedLabel: l10n.copyFailed,
              inlineButton: !isCompact,
              expandButton: isCompact,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTokensTable(
    BuildContext context,
    AdminTokensState state,
    AdminTokensCubit cubit,
    bool isCompact,
    AviaryPalette p,
  ) {
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isCompact)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: p.rule),
                bottom: BorderSide(color: p.rule),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    l10n.columnName,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.mossInk,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    l10n.belongsToLabel,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.mossInk,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    l10n.columnLastUsed,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.mossInk,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    l10n.columnExpires,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.mossInk,
                    ),
                  ),
                ),
                const SizedBox(width: 80),
              ],
            ),
          ),
        if (state.tokens.isEmpty)
          RegisterRow(
            showTopRule: isCompact,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 20),
            child: Text(
              l10n.adminNoTokens,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.mossInk,
              ),
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < state.tokens.length; i++)
                _buildTokenRow(
                  context,
                  state.tokens[i],
                  state,
                  cubit,
                  isCompact,
                  showTopRule: isCompact && i == 0,
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildTokenRow(
    BuildContext context,
    AdminToken token,
    AdminTokensState state,
    AdminTokensCubit cubit,
    bool isCompact, {
    required bool showTopRule,
  }) {
    final l10n = context.l10n;
    final p = context.palette;
    final owner = token.ownerName.isEmpty
        ? (widget.authSession.ownerName ?? '—')
        : token.ownerName;
    final lastUsed = _formatLastUsed(l10n, token.lastUsedAt);
    final expires = _formatExpiry(l10n, token.expiresAt);

    final revokeButton = AviaryButton(
      label: l10n.revoke,
      variant: AviaryButtonVariant.text,
      foregroundColor: p.rust,
      onPressed: (state.loading || token.revoked)
          ? null
          : () => _confirmRevoke(context, token, cubit),
    );

    if (isCompact) {
      return RegisterRow(
        showTopRule: showTopRule,
        padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    token.name,
                    style: TextStyle(
                      fontFamily: kMonoFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                revokeButton,
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '$owner · $lastUsed · $expires',
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 13,
                color: p.mossInk,
              ),
            ),
          ],
        ),
      );
    }

    return RegisterRow(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              token.name,
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: p.ink,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              owner,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.ink,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              lastUsed,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.mossInk,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              expires,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.mossInk,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Align(alignment: Alignment.centerRight, child: revokeButton),
          ),
        ],
      ),
    );
  }

  String _formatLastUsed(AppLocalizations l10n, String? raw) {
    if (raw == null || raw.trim().isEmpty) return l10n.never;
    final dt = DateTime.tryParse(raw)?.toUtc();
    if (dt == null) return raw;
    final diff = DateTime.now().toUtc().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) {
      final m = diff.inMinutes;
      return m == 1 ? '1 minute ago' : '$m minutes ago';
    }
    if (diff.inDays < 1) {
      final h = diff.inHours;
      return h == 1 ? '1 hour ago' : '$h hours ago';
    }
    if (diff.inDays == 1) return 'yesterday';
    if (diff.inDays < 30) return '${diff.inDays} days ago';
    return _formatDate(dt);
  }

  String _formatExpiry(AppLocalizations l10n, String? raw) {
    if (raw == null || raw.trim().isEmpty) return l10n.never;
    final dt = DateTime.tryParse(raw)?.toUtc();
    if (dt == null) return raw;
    return _formatDate(dt);
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  String? _noticeText(AppLocalizations l10n, AdminNotice? notice) {
    if (notice == null) return null;
    switch (notice.type) {
      case AdminNoticeType.tokenCreated:
        return null;
      case AdminNoticeType.tokenRevoked:
        return l10n.tokenRevoked(notice.value ?? '');
      case AdminNoticeType.missingTokenId:
        return l10n.enterTokenIdToRevoke;
      case AdminNoticeType.userDisabled:
        return l10n.userDisabled(notice.value ?? '');
    }
  }

  Future<void> _confirmRevoke(
    BuildContext context,
    AdminToken token,
    AdminTokensCubit cubit,
  ) async {
    final l10n = context.l10n;
    final p = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: p.leaf,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: p.rule),
          ),
          title: Text(
            l10n.revokeConfirmTitle(token.name),
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          content: Text(
            l10n.revokeConfirmBody,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              height: 1.45,
              color: p.mossInk,
            ),
          ),
          actions: [
            FocusableActionDetector(
              autofocus: true,
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
              },
              actions: {
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    Navigator.of(dialogContext).pop(false);
                    return null;
                  },
                ),
              },
              child: AviaryButton(
                label: l10n.cancel,
                variant: AviaryButtonVariant.outlined,
                onPressed: () => Navigator.of(dialogContext).pop(false),
              ),
            ),
            AviaryButton(
              label: l10n.revoke,
              variant: AviaryButtonVariant.text,
              foregroundColor: p.rust,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await cubit.revokeTokenById(token.id);
    }
  }
}

class _TokenSelectOption<T> {
  const _TokenSelectOption({required this.value, required this.label});

  final T value;
  final String label;
}

class _TokenSelect<T> extends StatefulWidget {
  const _TokenSelect({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<_TokenSelectOption<T>> options;
  final ValueChanged<T> onChanged;

  @override
  State<_TokenSelect<T>> createState() => _TokenSelectState<T>();
}

class _TokenSelectState<T> extends State<_TokenSelect<T>>
    with SingleTickerProviderStateMixin {
  static const _menuDuration = Duration(milliseconds: 180);
  static const _menuCurve = Cubic(0.23, 1, 0.32, 1);

  final LayerLink _layerLink = LayerLink();
  final OverlayPortalController _portalController = OverlayPortalController();

  late final AnimationController _menuController;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;

  bool _hovered = false;
  bool _focused = false;
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _menuController = AnimationController(vsync: this, duration: _menuDuration);
    _fadeAnimation = CurvedAnimation(
      parent: _menuController,
      curve: _menuCurve,
    );
    _scaleAnimation = Tween<double>(
      begin: 0.97,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _menuController, curve: _menuCurve));
  }

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  void _openMenu() {
    if (_isOpen) return;
    setState(() => _isOpen = true);
    _portalController.show();
    _menuController.forward(from: 0);
  }

  Future<void> _closeMenu() async {
    if (!_isOpen) return;
    await _menuController.reverse();
    if (!mounted) return;
    _portalController.hide();
    setState(() => _isOpen = false);
  }

  String get _selectedLabel {
    for (final opt in widget.options) {
      if (opt.value == widget.value) return opt.label;
    }
    return widget.options.first.label;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return CompositedTransformTarget(
      link: _layerLink,
      child: OverlayPortal(
        controller: _portalController,
        overlayChildBuilder: (overlayContext) {
          final menuCard = Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minWidth: 160, maxWidth: 220),
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: p.leaf,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: p.rule),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final opt in widget.options)
                      _TokenOptionTile(
                        label: opt.label,
                        selected: opt.value == widget.value,
                        onTap: () {
                          _closeMenu();
                          widget.onChanged(opt.value);
                        },
                      ),
                  ],
                ),
              ),
            ),
          );

          final animatedMenu = disableAnimations
              ? FadeTransition(opacity: _fadeAnimation, child: menuCard)
              : FadeTransition(
                  opacity: _fadeAnimation,
                  child: ScaleTransition(
                    scale: _scaleAnimation,
                    alignment: Alignment.topLeft,
                    child: menuCard,
                  ),
                );

          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _closeMenu,
                ),
              ),
              CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                followerAnchor: Alignment.topLeft,
                offset: const Offset(0, 4),
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape):
                        _closeMenu,
                  },
                  child: animatedMenu,
                ),
              ),
            ],
          );
        },
        child: FocusableActionDetector(
          onShowFocusHighlight: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _isOpen ? _closeMenu() : _openMenu();
                return null;
              },
            ),
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (event) {
              if (event.kind == PointerDeviceKind.mouse && !_hovered) {
                setState(() => _hovered = true);
              }
            },
            onExit: (_) {
              if (_hovered) setState(() => _hovered = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _isOpen ? _closeMenu() : _openMenu(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: p.leaf,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: _focused ? p.focus : (_hovered ? p.mossInk : p.rule),
                    width: _focused ? 2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        _selectedLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: kUiFontFamily,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: p.mossInk,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TokenOptionTile extends StatefulWidget {
  const _TokenOptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TokenOptionTile> createState() => _TokenOptionTileState();
}

class _TokenOptionTileState extends State<_TokenOptionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (event) {
        if (event.kind == PointerDeviceKind.mouse && !_hovered) {
          setState(() => _hovered = true);
        }
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: _hovered ? p.paper : Colors.transparent,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontSize: 15,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: p.ink,
                  ),
                ),
              ),
              if (widget.selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 16, color: p.ink),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
