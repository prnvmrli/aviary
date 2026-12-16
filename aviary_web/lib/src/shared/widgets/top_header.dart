import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/aviary_theme.dart';
import '../../core/theme/theme_cubit.dart';
import '../../features/admin/data/admin_repository.dart';
import '../../l10n/app_localizations_ext.dart';
import 'aviary_button.dart';
import 'aviary_logo.dart';

class TopHeader extends StatefulWidget {
  const TopHeader({
    required this.authSession,
    required this.searchQuery,
    required this.onSearch,
    this.pendingRequestsCount,
    super.key,
  });

  final AuthSession authSession;
  final String? searchQuery;
  final ValueChanged<String> onSearch;

  /// Optional override for tests; when null and [authSession.isAdmin] is true,
  /// [TopHeader] reads [AdminRepository.getAdminStats] if available in context.
  final int? pendingRequestsCount;

  @override
  State<TopHeader> createState() => _TopHeaderState();
}

class _TopHeaderState extends State<TopHeader> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;

  int _pendingCount = 0;
  AdminRepository? _lastRepo;
  bool _compactSearchOpen = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery ?? '');
    _searchFocusNode = FocusNode();
    widget.authSession.addListener(_onAuthChanged);
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.authSession.isAdmin || widget.pendingRequestsCount != null) {
      return;
    }
    final repo = Provider.of<AdminRepository>(context);
    if (!identical(repo, _lastRepo)) {
      _lastRepo = repo;
      _refreshPendingCount();
    }
  }

  @override
  void didUpdateWidget(covariant TopHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.authSession != widget.authSession) {
      oldWidget.authSession.removeListener(_onAuthChanged);
      widget.authSession.addListener(_onAuthChanged);
      _refreshPendingCount();
    }
    if (oldWidget.pendingRequestsCount != widget.pendingRequestsCount) {
      _refreshPendingCount();
    }
    final value = widget.searchQuery ?? '';
    if (_searchController.text != value) {
      _searchController.text = value;
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    widget.authSession.removeListener(_onAuthChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.slash) {
      return false;
    }
    final primaryContext = FocusManager.instance.primaryFocus?.context;
    if (primaryContext != null &&
        (primaryContext.widget is EditableText ||
            primaryContext.findAncestorWidgetOfExactType<EditableText>() !=
                null)) {
      return false;
    }
    if (MediaQuery.sizeOf(context).width < kCompactWidth &&
        !_compactSearchOpen) {
      setState(() => _compactSearchOpen = true);
    }
    _searchFocusNode.requestFocus();
    return true;
  }

  void _onAuthChanged() {
    _refreshPendingCount();
  }

  Future<void> _refreshPendingCount() async {
    if (!widget.authSession.isAdmin) {
      if (_pendingCount != 0 && mounted) {
        setState(() => _pendingCount = 0);
      }
      return;
    }

    if (widget.pendingRequestsCount != null) {
      if (_pendingCount != widget.pendingRequestsCount && mounted) {
        setState(() => _pendingCount = widget.pendingRequestsCount!);
      }
      return;
    }

    final repo = context.read<AdminRepository>();

    try {
      final stats = await repo.getAdminStats();
      if (mounted) {
        setState(() => _pendingCount = stats.pendingApprovals);
      }
    } catch (_) {
      // Keep existing count if stats fetch fails.
    }
  }

  int get _effectivePendingCount => widget.authSession.isAdmin
      ? (widget.pendingRequestsCount ?? _pendingCount)
      : 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < kCompactWidth;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.paper,
        border: Border(bottom: BorderSide(color: p.rule, width: 1)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 16 : 24,
            vertical: 12,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: isCompact
                  ? _buildCompactLayout(context)
                  : _buildDesktopLayout(context),
            ),
          ),
        ),
      ),
    );
  }

  String _currentPath(BuildContext context) {
    try {
      return GoRouterState.of(context).uri.path;
    } catch (_) {
      return '/packages';
    }
  }

  Widget _buildDesktopLayout(BuildContext context) {
    final l10n = context.l10n;
    final currentPath = _currentPath(context);
    final pending = _effectivePendingCount;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AviaryBrandLockup(markSize: 30, onTap: () => context.go('/packages')),
        const SizedBox(width: 24),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: _buildSearchField(context),
          ),
        ),
        const Spacer(),
        _NavLink(
          label: l10n.packagesNav,
          isActive: currentPath.startsWith('/packages') || currentPath == '/',
          onTap: () => context.go('/packages'),
        ),
        if (widget.authSession.isAdmin) ...[
          const SizedBox(width: 20),
          _NavLink(
            label: l10n.admin,
            badgeCount: pending > 0 ? pending : null,
            isActive: currentPath.startsWith('/admin'),
            onTap: () => context.go('/admin'),
          ),
        ],
        const SizedBox(width: 20),
        _NavLink(
          label: l10n.tokensNav,
          isActive:
              currentPath.startsWith('/dashboard') ||
              currentPath.startsWith('/tokens'),
          onTap: () {
            if (widget.authSession.isLoggedIn) {
              context.go('/tokens');
            } else {
              context.go('/login?from=/tokens');
            }
          },
        ),
        const SizedBox(width: 20),
        const _ThemeToggleButton(),
        const SizedBox(width: 8),
        if (widget.authSession.isLoggedIn)
          _AccountMenu(
            email: widget.authSession.ownerName ?? '',
            role: widget.authSession.userRole,
            onSignOut: () async {
              await widget.authSession.logout();
              if (context.mounted) context.go('/login');
            },
          )
        else
          _SignInLink(onTap: () => context.go('/login')),
      ],
    );
  }

  Widget _buildCompactLayout(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final pending = _effectivePendingCount;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AviaryBrandLockup(
              markSize: 30,
              onTap: () => context.go('/packages'),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HeaderIconButton(
                  key: const ValueKey('compact_search_button'),
                  tooltip: l10n.searchPackages,
                  icon: Icons.search,
                  onPressed: () {
                    setState(() => _compactSearchOpen = !_compactSearchOpen);
                    if (_compactSearchOpen) {
                      _searchFocusNode.requestFocus();
                    }
                  },
                ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  key: const ValueKey('compact_menu_button'),
                  tooltip: l10n.openMenu,
                  offset: const Offset(0, 44),
                  color: p.leaf,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: p.rule),
                  ),
                  onSelected: (value) async {
                    switch (value) {
                      case 'packages':
                        context.go('/packages');
                      case 'admin':
                        context.go('/admin');
                      case 'tokens':
                        if (widget.authSession.isLoggedIn) {
                          context.go('/tokens');
                        } else {
                          context.go('/login?from=/tokens');
                        }
                      case 'theme':
                        context.read<ThemeCubit>().toggle();
                      case 'login':
                        context.go('/login');
                      case 'logout':
                        await widget.authSession.logout();
                        if (context.mounted) context.go('/login');
                    }
                  },
                  itemBuilder: (context) {
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    return [
                      if (widget.authSession.isLoggedIn) ...[
                        PopupMenuItem<String>(
                          enabled: false,
                          padding: const EdgeInsets.all(12),
                          child: _AccountIdentity(
                            email: widget.authSession.ownerName ?? '',
                            role: widget.authSession.userRole,
                          ),
                        ),
                        const PopupMenuDivider(height: 9),
                      ],
                      PopupMenuItem<String>(
                        value: 'packages',
                        child: Text(l10n.packagesNav),
                      ),
                      if (widget.authSession.isAdmin)
                        PopupMenuItem<String>(
                          value: 'admin',
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(l10n.admin),
                              if (pending > 0) ...[
                                const SizedBox(width: 12),
                                _PendingBadge(count: pending),
                              ],
                            ],
                          ),
                        ),
                      PopupMenuItem<String>(
                        value: 'tokens',
                        child: Text(l10n.tokensNav),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem<String>(
                        value: 'theme',
                        child: Text(
                          isDark ? l10n.switchToLight : l10n.switchToDark,
                        ),
                      ),
                      if (widget.authSession.isLoggedIn)
                        const PopupMenuItem<String>(
                          value: 'logout',
                          child: _SignOutLabel(),
                        )
                      else
                        PopupMenuItem<String>(
                          value: 'login',
                          child: Text(l10n.signInCta),
                        ),
                    ];
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: p.leaf,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: p.rule),
                        ),
                        child: Icon(Icons.menu, size: 18, color: p.ink),
                      ),
                      if (pending > 0)
                        Positioned(
                          top: -3,
                          right: -3,
                          child: Container(
                            key: const ValueKey('compact_menu_pending_dot'),
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: p.goldfinch,
                              shape: BoxShape.circle,
                              border: Border.all(color: p.paper, width: 1.5),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        if (_compactSearchOpen) ...[
          const SizedBox(height: 12),
          _buildSearchField(context),
        ],
      ],
    );
  }

  Widget _buildSearchField(BuildContext context) {
    final p = context.palette;

    return SizedBox(
      height: 38,
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        textInputAction: TextInputAction.search,
        onSubmitted: (value) => widget.onSearch(value.trim()),
        style: TextStyle(fontFamily: kUiFontFamily, fontSize: 14, color: p.ink),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: p.leaf,
          hintText: context.l10n.searchPackages,
          hintStyle: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 14,
            color: p.mossInk,
          ),
          suffixIcon: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Align(
              alignment: Alignment.centerRight,
              widthFactor: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: p.paper,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: p.rule),
                ),
                child: Text(
                  '/',
                  style: TextStyle(
                    fontFamily: kMonoFontFamily,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: p.mossInk,
                  ),
                ),
              ),
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 9,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: BorderSide(color: p.rule, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(4),
            borderSide: BorderSide(color: p.focus, width: 2),
          ),
        ),
      ),
    );
  }
}

class _NavLink extends StatefulWidget {
  const _NavLink({
    required this.label,
    required this.isActive,
    required this.onTap,
    this.badgeCount,
  });

  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textColor = widget.isActive || _hovered ? p.ink : p.mossInk;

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
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: widget.isActive ? p.goldfinch : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontSize: 15,
                  fontWeight: widget.isActive
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: textColor,
                ),
              ),
              if (widget.badgeCount != null && widget.badgeCount! > 0) ...[
                const SizedBox(width: 6),
                _PendingBadge(count: widget.badgeCount!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingBadge extends StatelessWidget {
  const _PendingBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      key: const ValueKey('admin_pending_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: p.goldfinch,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontFamily: kUiFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: p.onGoldfinch,
          height: 1.1,
        ),
      ),
    );
  }
}

class _ThemeToggleButton extends StatelessWidget {
  const _ThemeToggleButton();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return BlocBuilder<ThemeCubit, ThemeMode>(
      builder: (context, mode) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return _HeaderIconButton(
          tooltip: isDark ? l10n.switchToLight : l10n.switchToDark,
          icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          iconColor: p.ink,
          onPressed: () => context.read<ThemeCubit>().toggle(),
        );
      },
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconColor,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: p.leaf,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: p.rule),
      ),
      child: IconButton(
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 18, color: iconColor ?? p.ink),
      ),
    );
  }
}

/// The signed-in account's email and role, at the top of both menus.
class _AccountIdentity extends StatelessWidget {
  const _AccountIdentity({required this.email, required this.role});

  final String email;
  final String? role;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final roleLabel = switch (role) {
      'admin' => l10n.accountRoleAdmin,
      'developer' => l10n.accountRoleDeveloper,
      _ => l10n.accountRoleCustomer,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          email,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          roleLabel,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 13,
            color: p.mossInk,
          ),
        ),
      ],
    );
  }
}

/// "Sign out" with its icon: ink, never rust (rust is errors and Decline).
class _SignOutLabel extends StatelessWidget {
  const _SignOutLabel();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.logout, size: 16, color: p.mossInk),
        const SizedBox(width: 12),
        Text(
          context.l10n.logout,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: p.ink,
          ),
        ),
      ],
    );
  }
}

/// Signed-in account (see the "Account menu" boards): the initial in an
/// ink disc that opens a menu with the email, the role and Sign out.
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({
    required this.email,
    required this.role,
    required this.onSignOut,
  });

  final String email;
  final String? role;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initial = email.isEmpty ? '?' : email[0].toUpperCase();
    final theme = Theme.of(context);
    // No Material grey overlays or ripple on the disc: keyboard focus shows
    // the brief's 2px ink ring instead.
    return Theme(
      data: theme.copyWith(
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<void>(
        key: const ValueKey('account_menu_button'),
        tooltip: email,
        offset: const Offset(0, 40),
        color: p.leaf,
        elevation: 8,
        shadowColor: p.ink.withValues(alpha: 0.25),
        constraints: const BoxConstraints.tightFor(width: 264),
        menuPadding: const EdgeInsets.all(8),
        popUpAnimationStyle: AnimationStyle(
          duration: const Duration(milliseconds: 180),
          curve: const Cubic(0.23, 1, 0.32, 1),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: p.rule),
        ),
        itemBuilder: (_) => [
          PopupMenuItem<void>(
            enabled: false,
            padding: const EdgeInsets.all(12),
            child: _AccountIdentity(email: email, role: role),
          ),
          const PopupMenuDivider(height: 9),
          PopupMenuItem<void>(
            height: 36,
            onTap: onSignOut,
            child: const _SignOutLabel(),
          ),
        ],
        child: Builder(
          builder: (context) {
            final showRing =
                Focus.of(context).hasFocus &&
                FocusManager.instance.highlightMode ==
                    FocusHighlightMode.traditional;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.ink,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.paper,
                    ),
                  ),
                ),
                if (showRing)
                  Positioned(
                    key: const ValueKey('account_focus_ring'),
                    left: -4,
                    top: -4,
                    right: -4,
                    bottom: -4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: p.focus, width: 2),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SignInLink extends StatelessWidget {
  const _SignInLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AviaryButton(
      label: context.l10n.signInCta,
      variant: AviaryButtonVariant.outlined,
      onPressed: onTap,
    );
  }
}
