import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/aviary_theme.dart';
import '../../core/theme/theme_cubit.dart';
import '../../l10n/app_localizations_ext.dart';
import 'aviary_logo.dart';

class TopHeader extends StatefulWidget {
  const TopHeader({
    required this.authSession,
    required this.searchQuery,
    required this.onSearch,
    super.key,
  });

  final AuthSession authSession;
  final String? searchQuery;
  final ValueChanged<String> onSearch;

  @override
  State<TopHeader> createState() => _TopHeaderState();
}

class _TopHeaderState extends State<TopHeader> {
  late final TextEditingController _searchController;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery ?? '');
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant TopHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.searchQuery ?? '';
    if (_searchController.text != value) {
      _searchController.text = value;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 960;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bg = isDark ? AviaryColors.darkCanvas : AviaryColors.lightCard;
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;

    return Container(
      width: double.infinity,
      height: isCompact ? null : 80,
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: isCompact
                  ? _buildCompactLayout(context)
                  : _buildDesktopLayout(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    String currentPath = '/';
    try {
      currentPath = GoRouterState.of(context).uri.path;
    } catch (_) {}

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AviaryBrandLockup(markSize: 38, onTap: () => context.go('/packages')),
        const SizedBox(width: 32),
        _NavLink(
          label: 'Packages',
          isActive: currentPath.startsWith('/packages') || currentPath == '/',
          onTap: () => context.go('/packages'),
        ),
        const SizedBox(width: 20),
        _NavLink(
          label: 'Documentation',
          isActive: false,
          onTap: () => _openDocumentation(context),
        ),
        const SizedBox(width: 20),
        _NavLink(
          label: 'Tokens',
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
        if (widget.authSession.isAdmin) ...[
          const SizedBox(width: 20),
          _NavLink(
            label: 'Admin',
            badgeText: '3',
            isActive: currentPath.startsWith('/admin'),
            onTap: () => context.go('/admin'),
          ),
        ],
        const Spacer(),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: _buildSearchField(context, width: double.infinity),
          ),
        ),
        const SizedBox(width: 16),
        const _ThemeToggleButton(),
        const SizedBox(width: 12),
        _UserOrAuthButton(authSession: widget.authSession),
      ],
    );
  }

  Widget _buildCompactLayout(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AviaryBrandLockup(
              markSize: 32,
              onTap: () => context.go('/packages'),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _ThemeToggleButton(),
                const SizedBox(width: 8),
                _UserOrAuthButton(authSession: widget.authSession),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildSearchField(context, width: double.infinity),
      ],
    );
  }

  Widget _buildSearchField(BuildContext context, {required double width}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final inputBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final textMuted = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return SizedBox(
      width: width == double.infinity ? null : width,
      height: 42,
      child: TextField(
        controller: _searchController,
        focusNode: _focusNode,
        textInputAction: TextInputAction.search,
        onSubmitted: (value) => widget.onSearch(value.trim()),
        style: TextStyle(
          fontSize: 13,
          color: isDark
              ? AviaryColors.darkTextPrimary
              : AviaryColors.lightTextPrimary,
        ),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: inputBg,
          hintText: context.l10n.searchPackages,
          hintStyle: TextStyle(fontSize: 13, color: textMuted),
          prefixIcon: Icon(Icons.search, size: 18, color: textMuted),
          suffixIcon: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '⌘K',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: textMuted,
                    fontFamily: 'JetBrains Mono',
                  ),
                ),
              ),
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: border, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: AviaryColors.primary,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }

  void _openDocumentation(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Aviary SDK Registry Documentation: https://aviary.dev/docs',
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink({
    required this.label,
    required this.isActive,
    required this.onTap,
    this.badgeText,
  });

  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normalColor = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;
    final activeColor = isDark ? Colors.white : AviaryColors.primary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? activeColor : normalColor,
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: AviaryColors.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeText!,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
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
    return BlocBuilder<ThemeCubit, ThemeMode>(
      builder: (context, mode) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final border = isDark
            ? AviaryColors.darkBorder
            : AviaryColors.lightBorder;
        final bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);

        return Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border),
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: () => context.read<ThemeCubit>().toggle(),
            tooltip: isDark ? l10n.switchToLight : l10n.switchToDark,
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 18,
              color: isDark ? const Color(0xFFFBBF24) : const Color(0xFF475569),
            ),
          ),
        );
      },
    );
  }
}

class _UserOrAuthButton extends StatelessWidget {
  const _UserOrAuthButton({required this.authSession});

  final AuthSession authSession;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;

    return AnimatedBuilder(
      animation: authSession,
      builder: (context, _) {
        if (!authSession.isLoggedIn) {
          return SizedBox(
            height: 38,
            child: OutlinedButton.icon(
              onPressed: () => context.go('/login'),
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark
                    ? Colors.white
                    : const Color(0xFF0F172A),
                backgroundColor: isDark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFFFFFFF),
                side: BorderSide(color: border),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(Icons.login_rounded, size: 16),
              label: const Text(
                'Sign In',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          );
        }

        final userLabel = authSession.ownerName ?? 'User';
        final userRole = authSession.userRole ?? 'customer';

        return PopupMenuButton<String>(
          tooltip: 'Account Settings',
          offset: const Offset(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: border),
          ),
          color: isDark ? AviaryColors.darkCard : AviaryColors.lightCard,
          elevation: 6,
          onSelected: (value) async {
            if (value == 'dashboard') {
              context.go('/dashboard');
            } else if (value == 'logout') {
              await authSession.logout();
              if (context.mounted) {
                context.go('/login');
              }
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem<String>(
              enabled: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    userLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: isDark
                          ? AviaryColors.darkTextPrimary
                          : AviaryColors.lightTextPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF312E81)
                          : const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      userRole.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? const Color(0xFF818CF8)
                            : const Color(0xFF4F46E5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem<String>(
              value: 'dashboard',
              child: Row(
                children: [
                  Icon(
                    Icons.dashboard_outlined,
                    size: 16,
                    color: isDark
                        ? AviaryColors.darkTextSecondary
                        : AviaryColors.lightTextSecondary,
                  ),
                  const SizedBox(width: 8),
                  const Text('Manage Tokens', style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
            PopupMenuItem<String>(
              value: 'logout',
              child: Row(
                children: [
                  Icon(
                    Icons.logout_rounded,
                    size: 16,
                    color: AviaryColors.statusError,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Sign Out',
                    style: TextStyle(
                      fontSize: 13,
                      color: AviaryColors.statusError,
                    ),
                  ),
                ],
              ),
            ),
          ],
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 11,
                  backgroundColor: AviaryColors.primary,
                  child: Text(
                    userLabel.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    userLabel,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AviaryColors.darkTextPrimary
                          : AviaryColors.lightTextPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: isDark
                      ? AviaryColors.darkTextSecondary
                      : AviaryColors.lightTextSecondary,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
