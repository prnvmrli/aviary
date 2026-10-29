import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:aviary_api/models.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../core/theme/aviary_theme.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/fade_slide_in.dart';
import '../../data/packages_repository.dart';
import '../bloc/package_list_cubit.dart';

class PackageListPage extends StatefulWidget {
  const PackageListPage({
    required this.authSession,
    required this.packagesRepository,
    required this.page,
    required this.searchQuery,
    this.size = 15,
    super.key,
  });

  final AuthSession authSession;
  final PackagesRepository packagesRepository;
  final int size;
  final int page;
  final String? searchQuery;

  @override
  State<PackageListPage> createState() => _PackageListPageState();
}

class _PackageListPageState extends State<PackageListPage> {
  String _selectedVisibility = 'all';
  String _selectedSort = 'updatedAt';

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  void _loadPackages(BuildContext context) {
    context.read<PackageListCubit>().load(
      size: widget.size,
      page: widget.page,
      searchQuery: widget.searchQuery,
      visibility: _selectedVisibility == 'all' ? null : _selectedVisibility,
      sort: _selectedSort,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return BlocProvider(
      key: ValueKey(
        'list-${widget.page}-${widget.searchQuery ?? ''}-$_selectedVisibility-$_selectedSort',
      ),
      create: (ctx) => PackageListCubit(widget.packagesRepository)
        ..load(
          size: widget.size,
          page: widget.page,
          searchQuery: widget.searchQuery,
          visibility: _selectedVisibility == 'all' ? null : _selectedVisibility,
          sort: _selectedSort,
        ),
      child: AppScaffold(
        authSession: widget.authSession,
        searchQuery: widget.searchQuery,
        onSearch: (value) => _search(context, value),
        body: Builder(
          builder: (context) {
            return BlocBuilder<PackageListCubit, PackageListState>(
              builder: (context, state) {
                if (state is PackageListError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 48,
                            color: AviaryColors.statusError,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Failed to load packages',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? AviaryColors.darkTextPrimary
                                  : AviaryColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            state.message,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? AviaryColors.darkTextSecondary
                                  : AviaryColors.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () => _loadPackages(context),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Try Again'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                if (state is! PackageListLoaded) {
                  return const Center(child: CircularProgressIndicator());
                }

                final data = state.data;
                final pageCount = (data.count / widget.size).ceil();

                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1240),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Team Access Token & Registry Quickstart Banner
                          _buildQuickstartBanner(context, isDark),
                          const SizedBox(height: 32),

                          // 2. Package Catalog Section Header (Filters, Count, Sort)
                          _buildCatalogHeader(context, data.count, isDark),
                          const SizedBox(height: 20),

                          // 3. Package Rows
                          if (data.packages.isEmpty)
                            _buildEmptyState(context, isDark)
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: data.packages.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 16),
                              itemBuilder: (context, index) {
                                final package = data.packages[index];
                                return FadeSlideIn(
                                  key: ValueKey(package.name),
                                  duration: Duration(
                                    milliseconds: 180 + (index * 30),
                                  ),
                                  child: _buildPackageCard(
                                    context,
                                    package,
                                    isDark,
                                  ),
                                );
                              },
                            ),

                          // 4. Pagination
                          if (pageCount > 1) ...[
                            const SizedBox(height: 32),
                            _buildPagination(context, pageCount, isDark),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickstartBanner(BuildContext context, bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final cardBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;
    final subBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    final tokenSnippet = widget.authSession.isLoggedIn
        ? 'avy_live_9f83a••••••••34ef'
        : 'av_live_••••••••••••••••';

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 800;

          final leftCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'TEAM ACCESS TOKEN',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: textSecondary,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AviaryColors.statusOperational,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Active (Team scope)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AviaryColors.statusOperational,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: subBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tokenSnippet,
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 12.5,
                          letterSpacing: 0.5,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.visibility_outlined,
                      size: 16,
                      color: textSecondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        const ClipboardData(text: 'avy_live_sample_token'),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Access token copied to clipboard'),
                          ),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AviaryColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.content_copy_rounded, size: 14),
                    label: const Text(
                      'Copy Token',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/dashboard'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.autorenew_rounded, size: 14),
                    label: const Text(
                      'Manage',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );

          final rightCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'REGISTRY QUICKSTART',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: textSecondary,
                    ),
                  ),
                  Text(
                    'pub client v3+',
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 11,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF020617)
                      : const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'dart pub token add https://sdk.aviary.dev',
                        style: const TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 12.5,
                          color: Color(0xFFA5B4FC),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(
                      Icons.terminal_rounded,
                      size: 16,
                      color: Color(0xFF94A3B8),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ElevatedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        const ClipboardData(
                          text: 'dart pub token add https://sdk.aviary.dev',
                        ),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('CLI command copied to clipboard'),
                          ),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AviaryColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.content_copy_rounded, size: 14),
                    label: const Text(
                      'Copy CLI',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Configuration Guide: https://aviary.dev/docs/quickstart',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                    label: const Text(
                      'Configuration guide',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ],
          );

          if (isNarrow) {
            return Column(
              children: [
                leftCol,
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Divider(color: border, height: 1),
                ),
                rightCol,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: leftCol),
              Container(
                width: 1,
                height: 130,
                color: border,
                margin: const EdgeInsets.symmetric(horizontal: 28),
              ),
              Expanded(child: rightCol),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCatalogHeader(BuildContext context, int count, bool isDark) {
    final isPrivileged =
        widget.authSession.isLoggedIn &&
        (widget.authSession.isAdmin || widget.authSession.isDeveloper);
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.searchQuery == null || widget.searchQuery!.isEmpty
                  ? 'Packages'
                  : 'Search Results',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.3,
                color: textPrimary,
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E1B4B)
                    : const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF3730A3).withValues(alpha: 0.6)
                      : const Color(0xFFC7D2FE),
                ),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark
                      ? const Color(0xFF818CF8)
                      : const Color(0xFF4F46E5),
                ),
              ),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Filter Pills (for developers/admins: All, Catalog, Dependency, Internal)
            if (isPrivileged) ...[
              _buildFilterPill(context, 'all', 'All ($count)', isDark),
              const SizedBox(width: 6),
              _buildFilterPill(context, 'catalog', 'Catalog', isDark),
              const SizedBox(width: 6),
              _buildFilterPill(context, 'dependency', 'Dependency', isDark),
              const SizedBox(width: 6),
              _buildFilterPill(context, 'internal', 'Internal', isDark),
              const SizedBox(width: 14),
            ],

            // Sort Menu
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: isDark ? AviaryColors.darkCard : AviaryColors.lightCard,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedSort,
                  icon: const Icon(Icons.sort_rounded, size: 16),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: textPrimary,
                  ),
                  dropdownColor: isDark
                      ? AviaryColors.darkCard
                      : AviaryColors.lightCard,
                  items: const [
                    DropdownMenuItem(
                      value: 'updatedAt',
                      child: Text('Sort: Recently Updated'),
                    ),
                    DropdownMenuItem(
                      value: 'download',
                      child: Text('Sort: Most Downloaded'),
                    ),
                    DropdownMenuItem(
                      value: 'name',
                      child: Text('Sort: Alphabetical'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null && value != _selectedSort) {
                      setState(() => _selectedSort = value);
                      _loadPackages(context);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterPill(
    BuildContext context,
    String key,
    String label,
    bool isDark,
  ) {
    final isSelected = _selectedVisibility == key;
    final activeBg = AviaryColors.primary;
    final inactiveBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final textMuted = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return InkWell(
      onTap: () {
        if (_selectedVisibility != key) {
          setState(() => _selectedVisibility = key);
          _loadPackages(context);
        }
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : inactiveBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? activeBg : border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? Colors.white : textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildPackageCard(
    BuildContext context,
    ListApiPackage package,
    bool isDark,
  ) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final cardBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 700;

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title, Version, and Visibility Badge
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => context.go(
                        '/packages/${Uri.encodeComponent(package.name)}',
                      ),
                      child: Text(
                        package.name,
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: border),
                    ),
                    child: Text(
                      'v${package.latest}',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 11,
                        color: textSecondary,
                      ),
                    ),
                  ),
                  _buildVisibilityBadge(package.visibility, isDark),
                ],
              ),
              const SizedBox(height: 8),

              // Description
              Text(
                package.description ?? 'No package description provided.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 12),

              // Tags & Metadata
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final tag in package.tags.take(3))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E1B4B)
                            : const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF3730A3).withValues(alpha: 0.4)
                              : const Color(0xFFC7D2FE),
                        ),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? const Color(0xFF818CF8)
                              : const Color(0xFF4F46E5),
                        ),
                      ),
                    ),
                  const Text(' • ', style: TextStyle(color: Colors.grey)),
                  Text(
                    'Updated ${_formatDate(package.updatedAt)}',
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ],
              ),
            ],
          );

          final actions = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final text =
                      'dependencies:\n  ${package.name}: ^${package.latest}';
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Copied ${package.name} pubspec dependency',
                        ),
                      ),
                    );
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: textPrimary,
                  side: BorderSide(color: border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.copy_all_rounded, size: 15),
                label: const Text(
                  'Copy pubspec',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => context.go(
                  '/packages/${Uri.encodeComponent(package.name)}',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AviaryColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  elevation: 0,
                ),
                label: const Text(
                  'View docs',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 14),
              ),
            ],
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [details, const SizedBox(height: 14), actions],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: details),
              const SizedBox(width: 20),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _buildVisibilityBadge(String visibility, bool isDark) {
    Color bg;
    Color border;
    Color textColor;
    String label;
    IconData icon;

    switch (visibility) {
      case 'dependency':
        bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
        border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
        textColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        label = 'DEPENDENCY';
        icon = Icons.link_rounded;
        break;
      case 'internal':
        bg = isDark ? const Color(0xFF2E1065) : const Color(0xFFFAF5FF);
        border = isDark ? const Color(0xFF581C87) : const Color(0xFFE9D5FF);
        textColor = isDark ? const Color(0xFFC084FC) : const Color(0xFF7E22CE);
        label = 'INTERNAL';
        icon = Icons.lock_outline_rounded;
        break;
      case 'catalog':
      default:
        bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5);
        border = isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0);
        textColor = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);
        label = 'CATALOG';
        icon = Icons.verified_rounded;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark) {
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        children: [
          Icon(Icons.inventory_2_outlined, size: 48, color: textSecondary),
          const SizedBox(height: 14),
          Text(
            'No packages found',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.searchQuery != null && widget.searchQuery!.isNotEmpty
                ? 'No packages matching "${widget.searchQuery}" for the selected filter.'
                : 'No packages found matching the selected visibility filter.',
            style: TextStyle(fontSize: 13, color: textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: () {
              setState(() {
                _selectedVisibility = 'all';
              });
              context.go('/packages');
            },
            child: const Text('Clear Filters'),
          ),
        ],
      ),
    );
  }

  Widget _buildPagination(BuildContext context, int pageCount, bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final activeBg = AviaryColors.primary;
    final inactiveBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var index = 0; index < pageCount; index++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              onTap: index == widget.page
                  ? null
                  : () {
                      final query = widget.searchQuery?.trim();
                      final params = <String, String>{'page': '$index'};
                      if (query != null && query.isNotEmpty) {
                        params['q'] = query;
                      }
                      context.go(
                        Uri(
                          path: '/packages',
                          queryParameters: params,
                        ).toString(),
                      );
                    },
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: index == widget.page ? activeBg : inactiveBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: index == widget.page ? activeBg : border,
                  ),
                ),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: index == widget.page
                        ? Colors.white
                        : (isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inDays > 30) {
      return '${(diff.inDays / 30).floor()}mo ago';
    } else if (diff.inDays > 0) {
      return '${diff.inDays}d ago';
    } else if (diff.inHours > 0) {
      return '${diff.inHours}h ago';
    } else if (diff.inMinutes > 0) {
      return '${diff.inMinutes}m ago';
    }
    return 'just now';
  }
}
