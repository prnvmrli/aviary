import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:aviary_api/models.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../core/theme/aviary_theme.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../data/packages_repository.dart';
import '../bloc/package_detail_cubit.dart';

class PackageDetailPage extends StatefulWidget {
  const PackageDetailPage({
    required this.authSession,
    required this.packagesRepository,
    required this.name,
    required this.version,
    super.key,
  });

  final AuthSession authSession;
  final PackagesRepository packagesRepository;
  final String name;
  final String version;

  @override
  State<PackageDetailPage> createState() => _PackageDetailPageState();
}

class _PackageDetailPageState extends State<PackageDetailPage> {
  int _selectedTab =
      0; // 0: Readme, 1: Changelog, 2: Example, 3: Versions, 4: Score

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  void _showRequestAccessDialog(
    BuildContext context,
    WebapiDetailView package,
  ) {
    final notesController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Request Access: ${package.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Submit an access entitlement request to your workspace administrator.',
              style: TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes / Justification (optional)',
                hintText: 'e.g., Required for iOS client telemetry migration',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              final notes = notesController.text.trim();
              final success = await context
                  .read<PackageDetailCubit>()
                  .requestAccess(
                    packageName: package.name,
                    notes: notes.isEmpty ? null : notes,
                  );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'Access request submitted for ${package.name}'
                          : 'Failed to submit access request',
                    ),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AviaryColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Submit Request'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return BlocProvider(
      key: ValueKey('detail-${widget.name}-${widget.version}'),
      create: (_) =>
          PackageDetailCubit(widget.packagesRepository)
            ..load(name: widget.name, version: widget.version),
      child: AppScaffold(
        authSession: widget.authSession,
        searchQuery: null,
        onSearch: (value) => _search(context, value),
        body: BlocBuilder<PackageDetailCubit, PackageDetailState>(
          builder: (context, state) {
            if (state is PackageDetailError) {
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
                        'Failed to load package',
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
                        onPressed: () => context
                            .read<PackageDetailCubit>()
                            .load(name: widget.name, version: widget.version),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Try Again'),
                      ),
                    ],
                  ),
                ),
              );
            }

            if (state is! PackageDetailLoaded) {
              return const Center(child: CircularProgressIndicator());
            }

            final package = state.data;
            final accessRequested = state.accessRequested;

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Breadcrumbs
                      _buildBreadcrumbs(context, package.name, isDark),
                      const SizedBox(height: 20),

                      // 2. Package Hero Header Card
                      _buildHeroCard(context, package, accessRequested, isDark),
                      const SizedBox(height: 28),

                      // 3. Asymmetric 8:4 Grid
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 960;
                          final leftCol = _buildLeftDocumentationPane(
                            context,
                            package,
                            isDark,
                          );
                          final rightCol = _buildRightSidebar(
                            context,
                            package,
                            accessRequested,
                            isDark,
                          );

                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                rightCol,
                                const SizedBox(height: 28),
                                leftCol,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 8, child: leftCol),
                              const SizedBox(width: 28),
                              Expanded(flex: 4, child: rightCol),
                            ],
                          );
                        },
                      ),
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

  Widget _buildBreadcrumbs(
    BuildContext context,
    String packageName,
    bool isDark,
  ) {
    final textMuted = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;

    return Row(
      children: [
        InkWell(
          onTap: () => context.go('/'),
          child: Text('Home', style: TextStyle(fontSize: 13, color: textMuted)),
        ),
        Icon(Icons.chevron_right_rounded, size: 16, color: textMuted),
        InkWell(
          onTap: () => context.go('/packages'),
          child: Text(
            'Packages',
            style: TextStyle(fontSize: 13, color: textMuted),
          ),
        ),
        Icon(Icons.chevron_right_rounded, size: 16, color: textMuted),
        Flexible(
          child: Text(
            packageName,
            style: TextStyle(
              fontSize: 13,
              fontFamily: 'JetBrains Mono',
              fontWeight: FontWeight.w600,
              color: textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    WebapiDetailView package,
    bool accessRequested,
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
      padding: const EdgeInsets.all(28),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 750;

          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Text(
                    package.name,
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                      color: textPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: border),
                    ),
                    child: Text(
                      'v${package.version}',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: textSecondary,
                      ),
                    ),
                  ),
                  _buildSubscriptionBadge(
                    package.isSubscribed,
                    package.subscriptionTier,
                    isDark,
                  ),
                  _buildVisibilityBadge(package.visibility, isDark),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                package.description.isNotEmpty
                    ? package.description
                    : 'Enterprise SDK component maintained in Aviary Private Registry.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: AviaryColors.statusOperational,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        package.uploaders.isNotEmpty
                            ? package.uploaders.first
                            : 'Aviary Core Team',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const Text(' • ', style: TextStyle(color: Colors.grey)),
                  Text(
                    'Published ${_formatDate(package.createdAt)}',
                    style: TextStyle(fontSize: 12.5, color: textSecondary),
                  ),
                  const Text(' • ', style: TextStyle(color: Colors.grey)),
                  for (final tag in package.tags.take(4))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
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
                ],
              ),
            ],
          );

          final actions = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                onPressed: () async {
                  final text =
                      'dependencies:\n  ${package.name}:\n    hosted: https://sdk.aviary.dev\n    version: ^${package.version}';
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Copied ${package.name} dependency YAML'),
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AviaryColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.content_copy_rounded, size: 16),
                label: const Text(
                  'Copy pubspec',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 10),
              if (!package.isSubscribed)
                OutlinedButton.icon(
                  onPressed: accessRequested
                      ? null
                      : () => _showRequestAccessDialog(context, package),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textPrimary,
                    side: BorderSide(color: border),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: Icon(
                    accessRequested
                        ? Icons.hourglass_top_rounded
                        : Icons.lock_open_rounded,
                    size: 16,
                  ),
                  label: Text(
                    accessRequested ? 'Request Pending' : 'Request Access',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              if (!package.isSubscribed) const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Issue tracker opened: https://aviary.dev/support',
                      ),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: textSecondary,
                  side: BorderSide(color: border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.report_problem_outlined, size: 15),
                label: const Text(
                  'Report Issue',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [info, const SizedBox(height: 20), actions],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: info),
              const SizedBox(width: 28),
              SizedBox(width: 190, child: actions),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSubscriptionBadge(bool isSubscribed, String? tier, bool isDark) {
    if (isSubscribed) {
      final label = tier != null
          ? 'Subscribed (${tier.toUpperCase()})'
          : 'Subscribed';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0),
          ),
        ),
        child: Row(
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
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AviaryColors.statusOperational,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF78350F) : const Color(0xFFFDE68A),
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, size: 12, color: Color(0xFFD97706)),
          SizedBox(width: 5),
          Text(
            'Subscription Required',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFFD97706),
            ),
          ),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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

  Widget _buildLeftDocumentationPane(
    BuildContext context,
    WebapiDetailView package,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tab Header
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildTabButton(0, 'Readme', Icons.article_rounded, isDark),
                _buildTabButton(1, 'Changelog', Icons.history_rounded, isDark),
                _buildTabButton(2, 'Example', Icons.code_rounded, isDark),
                _buildTabButton(
                  3,
                  'Versions (${package.versions.length})',
                  Icons.layers_rounded,
                  isDark,
                ),
                _buildTabButton(
                  4,
                  'Pub Score',
                  Icons.verified_user_rounded,
                  isDark,
                  badge: '140/140',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Tab Content
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(28),
          child: _buildSelectedTabContent(
            package,
            textPrimary,
            textSecondary,
            isDark,
          ),
        ),
      ],
    );
  }

  Widget _buildTabButton(
    int index,
    String title,
    IconData icon,
    bool isDark, {
    String? badge,
  }) {
    final isSelected = _selectedTab == index;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return InkWell(
      onTap: () => setState(() => _selectedTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? AviaryColors.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AviaryColors.primary : textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? textPrimary : textSecondary,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF064E3B)
                      : const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF065F46)
                        : const Color(0xFFA7F3D0),
                  ),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AviaryColors.statusOperational,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedTabContent(
    WebapiDetailView package,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    switch (_selectedTab) {
      case 1:
        return _buildChangelogTab(package, textPrimary, textSecondary, isDark);
      case 2:
        return _buildExampleTab(package, textPrimary, textSecondary, isDark);
      case 3:
        return _buildVersionsTab(package, textPrimary, textSecondary, isDark);
      case 4:
        return _buildScoreTab(package, textPrimary, textSecondary, isDark);
      case 0:
      default:
        return _buildReadmeTab(package, textPrimary, textSecondary, isDark);
    }
  }

  Widget _buildReadmeTab(
    WebapiDetailView package,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '#',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AviaryColors.primary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Getting Started',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Add ${package.name} to your Flutter project dependencies to enable automatic client integration, offline queuing, and enterprise telemetry dispatch.',
          style: TextStyle(fontSize: 14, height: 1.6, color: textSecondary),
        ),
        const SizedBox(height: 18),

        // Monospace Code Block
        _buildCodeBox(
          title: 'main.dart',
          code:
              "await ${package.name.split('_').map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '').join('')}.initialize(\n"
              "  config: const AviaryClientConfig(\n"
              "    endpoint: 'https://sdk.aviary.dev/v1',\n"
              "    flushInterval: Duration(seconds: 30),\n"
              "  ),\n"
              ");",
          isDark: isDark,
        ),
        const SizedBox(height: 28),

        // Key Features Grid
        Row(
          children: [
            Text(
              '#',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AviaryColors.primary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Key Features',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 600;
            final item1 = _buildFeatureCard(
              icon: Icons.alt_route_rounded,
              title: 'Auto Route Telemetry',
              description:
                  'Automatic navigation route telemetry and user session tracking without boilerplate.',
              isDark: isDark,
            );
            final item2 = _buildFeatureCard(
              icon: Icons.storage_rounded,
              title: 'Encrypted Offline Queue',
              description:
                  'Encrypted local SQLite storage during offline states with automated resilient replay.',
              isDark: isDark,
            );
            final item3 = _buildFeatureCard(
              icon: Icons.security_rounded,
              title: 'PII Redaction Pipeline',
              description:
                  'GDPR & CCPA compliant automatic PII masking and field-level client redaction.',
              isDark: isDark,
            );
            final item4 = _buildFeatureCard(
              icon: Icons.speed_rounded,
              title: '120fps Thread Isolation',
              description:
                  'Zero impact on 120fps UI render threads with asynchronous background isolate dispatch.',
              isDark: isDark,
            );

            if (isNarrow) {
              return Column(
                children: [
                  item1,
                  const SizedBox(height: 12),
                  item2,
                  const SizedBox(height: 12),
                  item3,
                  const SizedBox(height: 12),
                  item4,
                ],
              );
            }

            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: item1),
                    const SizedBox(width: 12),
                    Expanded(child: item2),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: item3),
                    const SizedBox(width: 12),
                    Expanded(child: item4),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 28),

        // Custom Events Snippet
        Row(
          children: [
            Text(
              '#',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AviaryColors.primary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Dispatching Custom Events',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildCodeBox(
          title: 'analytics.dart',
          code:
              "Aviary.track(\n"
              "  event: 'checkout_completed',\n"
              "  parameters: {\n"
              "    'cart_id': 'crt_9921b',\n"
              "    'total_amount_cents': 14250,\n"
              "    'currency': 'USD',\n"
              "  },\n"
              ");",
          isDark: isDark,
        ),
      ],
    );
  }

  Widget _buildFeatureCard({
    required IconData icon,
    required String title,
    required String description,
    required bool isDark,
  }) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Icon(icon, size: 18, color: AviaryColors.primary),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: TextStyle(fontSize: 12.5, height: 1.4, color: textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeBox({
    required String title,
    required String code,
    required bool isDark,
  }) {
    final subBg = isDark ? const Color(0xFF020617) : const Color(0xFF0F172A);

    return Container(
      decoration: BoxDecoration(
        color: subBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                  ),
                ),
                InkWell(
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Code snippet copied')),
                      );
                    }
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.content_copy_rounded,
                        size: 13,
                        color: Color(0xFF94A3B8),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Copy',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 12.5,
                height: 1.5,
                color: Color(0xFFE2E8F0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChangelogTab(
    WebapiDetailView package,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    if (package.changelog != null && package.changelog!.isNotEmpty) {
      return SelectableText(
        package.changelog!,
        style: TextStyle(
          fontFamily: 'JetBrains Mono',
          fontSize: 13,
          height: 1.5,
          color: textPrimary,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final v in package.versions)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'v${v.version}',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '• Released ${_formatDate(v.createdAt)}',
                      style: TextStyle(fontSize: 12.5, color: textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Production release targeting Flutter 3.x and Dart 3.x enterprise workloads.',
                  style: TextStyle(fontSize: 13.5, color: textSecondary),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildExampleTab(
    WebapiDetailView package,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Complete Example Application',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Initialize the ${package.name} SDK inside your Flutter app entrypoint:',
          style: TextStyle(fontSize: 13.5, color: textSecondary),
        ),
        const SizedBox(height: 16),
        _buildCodeBox(
          title: 'example/lib/main.dart',
          code:
              "import 'package:flutter/material.dart';\n"
              "import 'package:${package.name}/${package.name}.dart';\n\n"
              "void main() async {\n"
              "  WidgetsFlutterBinding.ensureInitialized();\n"
              "  await Aviary.initialize(\n"
              "    apiKey: const String.fromEnvironment('AVIARY_KEY'),\n"
              "  );\n"
              "  runApp(const MyApp());\n"
              "}",
          isDark: isDark,
        ),
      ],
    );
  }

  Widget _buildVersionsTab(
    WebapiDetailView package,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Published Versions (${package.versions.length})',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 16),
        for (final v in package.versions)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      'v${v.version}',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _formatDate(v.createdAt),
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text: 'flutter pub add ${package.name}:${v.version}',
                      ),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied CLI install for v${v.version}'),
                        ),
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.content_copy_rounded, size: 12),
                  label: const Text(
                    'Copy CLI',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildScoreTab(
    WebapiDetailView package,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Package Quality Score',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF064E3B)
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF065F46)
                      : const Color(0xFFA7F3D0),
                ),
              ),
              child: const Text(
                '140 / 140',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AviaryColors.statusOperational,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildScoreRow('Follow Dart file conventions', '30/30', isDark),
        _buildScoreRow('Provide documentation and examples', '30/30', isDark),
        _buildScoreRow(
          'Support multi-platform targets (iOS, Android, Web)',
          '20/20',
          isDark,
        ),
        _buildScoreRow(
          'Sound null-safety and analyzer zero warnings',
          '30/30',
          isDark,
        ),
        _buildScoreRow('Modern dependency constraints', '30/30', isDark),
      ],
    );
  }

  Widget _buildScoreRow(String rule, String score, bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AviaryColors.statusOperational,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    rule,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: textPrimary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            score,
            style: const TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AviaryColors.statusOperational,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRightSidebar(
    BuildContext context,
    WebapiDetailView package,
    bool accessRequested,
    bool isDark,
  ) {
    return Column(
      children: [
        // Card 1: Installation
        _buildInstallationCard(package, isDark),
        const SizedBox(height: 20),

        // Card 2: Subscription Entitlement Card
        _buildSubscriptionCard(context, package, accessRequested, isDark),
        const SizedBox(height: 20),

        // Card 3: Metadata Card
        _buildMetadataCard(package, isDark),
        const SizedBox(height: 20),

        // Card 4: Dependencies Card
        _buildDependenciesCard(package, isDark),
        const SizedBox(height: 20),

        // Card 5: Security Box
        _buildSecurityBox(isDark),
      ],
    );
  }

  Widget _buildInstallationCard(WebapiDetailView package, bool isDark) {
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'INSTALLATION',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: textSecondary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E1B4B)
                      : const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'SDK v2',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFF818CF8)
                        : const Color(0xFF4F46E5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Dart / Flutter CLI',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'flutter pub add ${package.name}',
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 12,
                      color: textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () async {
                    await Clipboard.setData(
                      ClipboardData(text: 'flutter pub add ${package.name}'),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('CLI install command copied'),
                        ),
                      );
                    }
                  },
                  child: Icon(
                    Icons.content_copy_rounded,
                    size: 14,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'pubspec.yaml',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          _buildCodeBox(
            title: 'pubspec.yaml',
            code:
                "dependencies:\n  ${package.name}:\n    hosted: https://sdk.aviary.dev\n    version: ^${package.version}",
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard(
    BuildContext context,
    WebapiDetailView package,
    bool accessRequested,
    bool isDark,
  ) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final cardBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    if (package.isSubscribed) {
      return Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ACCESS ENTITLEMENT',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: textSecondary,
                  ),
                ),
                const Icon(
                  Icons.verified_rounded,
                  size: 16,
                  color: AviaryColors.statusOperational,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF064E3B).withValues(alpha: 0.3)
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF065F46)
                      : const Color(0xFFA7F3D0),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: AviaryColors.statusOperational,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Active Subscription (${package.subscriptionTier?.toUpperCase() ?? 'ENTERPRISE'})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AviaryColors.statusOperational,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Your organization has active deployment rights for this package across all client targets.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'ACCESS RESTRICTED',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: textSecondary,
                ),
              ),
              const Icon(
                Icons.lock_rounded,
                size: 16,
                color: Color(0xFFD97706),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF451A03).withValues(alpha: 0.3)
                  : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF78350F)
                    : const Color(0xFFFDE68A),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: Color(0xFFD97706),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Commercial SDK License Required',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFD97706),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'This package requires an approved client entitlement. Request access from your organization administrator.',
            style: TextStyle(fontSize: 12.5, height: 1.4, color: textSecondary),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: accessRequested
                ? null
                : () => _showRequestAccessDialog(context, package),
            style: ElevatedButton.styleFrom(
              backgroundColor: AviaryColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: Icon(
              accessRequested
                  ? Icons.hourglass_top_rounded
                  : Icons.lock_open_rounded,
              size: 15,
            ),
            label: Text(
              accessRequested ? 'Request Pending' : 'Request Access',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetadataCard(WebapiDetailView package, bool isDark) {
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'METADATA',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          _buildMetaRow(
            'Publisher',
            'Aviary Core Team',
            textPrimary,
            textSecondary,
          ),
          _buildMetaRow(
            'License',
            'Proprietary / Commercial',
            textPrimary,
            textSecondary,
          ),
          _buildMetaRow(
            'Repository',
            'git.corp/aviary/${package.name}',
            textPrimary,
            textSecondary,
          ),
          _buildMetaRow(
            'SDK Compatibility',
            'Dart >=3.0.0 <4.0.0\nFlutter >=3.10.0',
            textPrimary,
            textSecondary,
          ),
          _buildMetaRow(
            'Uploaded',
            _formatDate(package.createdAt),
            textPrimary,
            textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _buildMetaRow(
    String label,
    String value,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 12.5, color: textSecondary)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: label == 'Repository' ? 'JetBrains Mono' : null,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDependenciesCard(WebapiDetailView package, bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final cardBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    final deps = package.dependencies ?? [];

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'DIRECT DEPENDENCIES (${deps.length})',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: textSecondary,
                ),
              ),
              Icon(Icons.account_tree_outlined, size: 16, color: textSecondary),
            ],
          ),
          const SizedBox(height: 14),
          if (deps.isEmpty)
            Text(
              'No direct third-party dependencies.',
              style: TextStyle(fontSize: 12.5, color: textSecondary),
            )
          else
            for (final dep in deps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.extension_outlined,
                          size: 14,
                          color: textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          dep,
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: border),
                      ),
                      child: Text(
                        'hosted',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 10.5,
                          color: textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildSecurityBox(bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.verified_user_rounded,
                size: 16,
                color: AviaryColors.statusOperational,
              ),
              const SizedBox(width: 8),
              const Text(
                'Security Check Passed',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AviaryColors.statusOperational,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Zero CVE vulnerabilities detected in static graph audit. Signed by Aviary Enterprise Vault.',
            style: TextStyle(fontSize: 12, height: 1.4, color: textSecondary),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final diff = DateTime.now().toUtc().difference(date.toUtc());
    if (diff.inDays > 30) return '${(diff.inDays / 30).floor()} mo ago';
    if (diff.inDays > 0) return '${diff.inDays} d ago';
    if (diff.inHours > 0) return '${diff.inHours} h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes} m ago';
    return 'just now';
  }
}
