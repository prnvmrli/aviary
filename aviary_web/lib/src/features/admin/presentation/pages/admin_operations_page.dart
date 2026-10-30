import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:aviary_api/models.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../core/theme/aviary_theme.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../packages/data/packages_repository.dart';
import '../../data/admin_models.dart';
import '../../data/admin_repository.dart';
import '../bloc/admin_operations_cubit.dart';

class AdminOperationsPage extends StatefulWidget {
  const AdminOperationsPage({
    required this.authSession,
    required this.adminRepository,
    required this.packagesRepository,
    super.key,
  });

  final AuthSession authSession;
  final AdminRepository adminRepository;
  final PackagesRepository packagesRepository;

  @override
  State<AdminOperationsPage> createState() => _AdminOperationsPageState();
}

class _AdminOperationsPageState extends State<AdminOperationsPage> {
  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  void _showApproveDialog(
    BuildContext context,
    AdminAccessRequest request,
    AdminOperationsCubit cubit,
  ) {
    String selectedTier = 'enterprise';
    int durationDays = 365;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Approve Access: ${request.packageName}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Grant ${request.userEmail} commercial access to ${request.packageName}.',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Entitlement Tier',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: selectedTier,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'enterprise',
                        child: Text('Enterprise (All Features)'),
                      ),
                      DropdownMenuItem(
                        value: 'growth',
                        child: Text('Growth Tier'),
                      ),
                      DropdownMenuItem(
                        value: 'starter',
                        child: Text('Starter / Evaluation'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedTier = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'License Duration',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    initialValue: durationDays,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 30, child: Text('30 Days (PoC)')),
                      DropdownMenuItem(
                        value: 90,
                        child: Text('90 Days (Quarterly)'),
                      ),
                      DropdownMenuItem(
                        value: 365,
                        child: Text('12 Months (Annual)'),
                      ),
                      DropdownMenuItem(
                        value: 730,
                        child: Text('24 Months (Multi-Year)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => durationDays = val);
                      }
                    },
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
                    final success = await cubit.approveRequest(
                      request.id,
                      tier: selectedTier,
                      durationDays: durationDays,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? 'Approved access for ${request.packageName}'
                                : 'Failed to approve request',
                          ),
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AviaryColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Confirm Approval'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showConfigureTierDialog(
    BuildContext context,
    ListApiPackage pkg,
    AdminOperationsCubit cubit,
  ) {
    String selectedVisibility = pkg.visibility;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Configure Tier: ${pkg.name}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Control package discovery and download resolution permissions.',
                    style: TextStyle(fontSize: 13.5),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Distribution Tier',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: selectedVisibility,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'catalog',
                        child: Text('Catalog & Dependency (Portal Visible)'),
                      ),
                      DropdownMenuItem(
                        value: 'dependency',
                        child: Text('Dependency Only (Transitive Only)'),
                      ),
                      DropdownMenuItem(
                        value: 'internal',
                        child: Text('Internal Only (Internal Devs Only)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedVisibility = val);
                      }
                    },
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
                    final success = await cubit.updatePackageTier(
                      pkg.name,
                      selectedVisibility,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? 'Updated ${pkg.name} visibility to $selectedVisibility'
                                : 'Failed to update visibility',
                          ),
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AviaryColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Save Tier'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return BlocProvider(
      create: (_) => AdminOperationsCubit(
        adminRepository: widget.adminRepository,
        packagesRepository: widget.packagesRepository,
      )..load(),
      child: AppScaffold(
        authSession: widget.authSession,
        searchQuery: null,
        onSearch: (value) => _search(context, value),
        body: BlocBuilder<AdminOperationsCubit, AdminOperationsState>(
          builder: (context, state) {
            final cubit = context.read<AdminOperationsCubit>();

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  children: [
                    _buildBreadcrumbs(context, isDark),
                    const SizedBox(height: 12),
                    _buildHeader(context, isDark),
                    const SizedBox(height: 28),
                    _buildMetricsGrid(context, state, isDark),
                    const SizedBox(height: 32),
                    _buildPendingRequestsSection(context, state, cubit, isDark),
                    const SizedBox(height: 32),
                    _buildPackageTiersSection(context, state, cubit, isDark),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBreadcrumbs(BuildContext context, bool isDark) {
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Row(
      children: [
        InkWell(
          onTap: () => context.go('/packages'),
          child: Text(
            'Home',
            style: TextStyle(
              fontSize: 12.5,
              color: textSecondary,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '/',
            style: TextStyle(
              fontSize: 12.5,
              color: textSecondary.withValues(alpha: 0.6),
            ),
          ),
        ),
        InkWell(
          onTap: () => context.go('/admin'),
          child: Text(
            'Admin',
            style: TextStyle(
              fontSize: 12.5,
              color: textSecondary,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '/',
            style: TextStyle(
              fontSize: 12.5,
              color: textSecondary.withValues(alpha: 0.6),
            ),
          ),
        ),
        Text(
          'Operations & Approvals',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AviaryColors.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final cardBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Admin Operations & Approvals',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Manage client subscriptions, package visibility tiers, and pending package access requests.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                context.go('/tokens');
              },
              style: OutlinedButton.styleFrom(
                minimumSize: Size.zero,
                backgroundColor: cardBg,
                foregroundColor: textPrimary,
                side: BorderSide(color: border),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(Icons.receipt_long_outlined, size: 16),
              label: const Text('Audit Logs', style: TextStyle(fontSize: 12.5)),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'All commercial registry policy rules are enforced active.',
                    ),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                minimumSize: Size.zero,
                backgroundColor: AviaryColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(Icons.security_rounded, size: 16),
              label: const Text(
                'Policy Rules',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricsGrid(
    BuildContext context,
    AdminOperationsState state,
    bool isDark,
  ) {
    final pendingCount =
        state.stats?.pendingApprovals ?? state.pendingRequests.length;
    final activeCount = state.stats?.activeSubscriptions ?? 0;
    final storageStr = state.stats?.storageFormatted ?? '2.4 GB';
    final limitStr = state.stats?.storageLimitFormatted ?? '50 GB';
    final uptimeStr = state.stats?.uptimePercentage ?? '99.98%';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isColumn = constraints.maxWidth < 800;

        final card1 = _buildMetricCard(
          title: 'PENDING APPROVALS',
          value: '$pendingCount',
          unit: 'requests',
          icon: Icons.pending_actions_rounded,
          iconColor: const Color(0xFFD97706),
          iconBg: isDark
              ? const Color(0xFF451A03).withValues(alpha: 0.5)
              : const Color(0xFFFEF3C7),
          badgeText: 'Requires admin review',
          badgeColor: const Color(0xFFD97706),
          subText: 'Pending client entitlement requests.',
          isDark: isDark,
          isAmberPulse: true,
        );

        final card2 = _buildMetricCard(
          title: 'ACTIVE CLIENT SUBSCRIPTIONS',
          value: '$activeCount',
          unit: 'active',
          icon: Icons.verified_user_rounded,
          iconColor: AviaryColors.statusOperational,
          iconBg: isDark
              ? const Color(0xFF064E3B).withValues(alpha: 0.5)
              : const Color(0xFFECFDF5),
          badgeText: 'Across tenant organizations',
          badgeColor: AviaryColors.statusOperational,
          subText: '100% compliant token resolution.',
          isDark: isDark,
        );

        final card3 = _buildMetricCard(
          title: 'REGISTRY STORAGE',
          value: storageStr,
          unit: 'of $limitStr',
          icon: Icons.dns_rounded,
          iconColor: AviaryColors.primary,
          iconBg: isDark
              ? const Color(0xFF1E1B4B).withValues(alpha: 0.5)
              : const Color(0xFFEEF2FF),
          badgeText: 'Healthy ($uptimeStr uptime)',
          badgeColor: AviaryColors.primary,
          subText: 'PostgreSQL metadata + AWS S3 artifact vault.',
          isDark: isDark,
        );

        if (isColumn) {
          return Column(
            children: [
              card1,
              const SizedBox(height: 16),
              card2,
              const SizedBox(height: 16),
              card3,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: card1),
            const SizedBox(width: 16),
            Expanded(child: card2),
            const SizedBox(width: 16),
            Expanded(child: card3),
          ],
        );
      },
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String unit,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String badgeText,
    required Color badgeColor,
    required String subText,
    required bool isDark,
    bool isAmberPulse = false,
  }) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final cardBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Container(
      padding: const EdgeInsets.all(22),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: iconColor),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                  color: textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  unit,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: badgeColor.withValues(alpha: isDark ? 0.4 : 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    badgeText,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: badgeColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subText,
            style: TextStyle(fontSize: 11.5, color: textSecondary, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingRequestsSection(
    BuildContext context,
    AdminOperationsState state,
    AdminOperationsCubit cubit,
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

    final requests = state.filteredRequests;

    return Container(
      padding: const EdgeInsets.all(26),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 650;

              final titleGroup = Row(
                children: [
                  Text(
                    'Pending Access Requests',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.3,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(
                        0xFFD97706,
                      ).withValues(alpha: isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(
                          0xFFD97706,
                        ).withValues(alpha: isDark ? 0.4 : 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Color(0xFFD97706),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${state.pendingRequests.length} Pending',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFD97706),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final controlsGroup = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => cubit.toggleSortOrder(),
                    style: OutlinedButton.styleFrom(
                      minimumSize: Size.zero,
                      foregroundColor: textSecondary,
                      side: BorderSide(color: border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.sort_rounded, size: 14),
                    label: Text(
                      state.sortOldestFirst
                          ? 'Sort: Oldest First'
                          : 'Sort: Newest First',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              );

              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleGroup,
                    const SizedBox(height: 12),
                    controlsGroup,
                  ],
                );
              }

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [titleGroup, controlsGroup],
              );
            },
          ),
          const SizedBox(height: 20),
          if (requests.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: border),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 38,
                    color: AviaryColors.statusOperational,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'All Access Requests Resolved',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Zero pending customer entitlement requests in queue.',
                    style: TextStyle(fontSize: 12.5, color: textSecondary),
                  ),
                ],
              ),
            )
          else
            for (final req in requests) ...[
              _buildRequestCard(context, req, cubit, isDark),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  Widget _buildRequestCard(
    BuildContext context,
    AdminAccessRequest req,
    AdminOperationsCubit cubit,
    bool isDark,
  ) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final rowBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFFFFFFF);
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    final orgName = req.userEmail.contains('@')
        ? req.userEmail.split('@').last.split('.').first.toUpperCase()
        : 'ORGANIZATION';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: rowBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 750;

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    req.packageName,
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: border),
                    ),
                    child: Text(
                      'vlatest',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 11,
                        color: textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AviaryColors.primary.withValues(
                        alpha: isDark ? 0.2 : 0.08,
                      ),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: AviaryColors.primary.withValues(
                          alpha: isDark ? 0.4 : 0.2,
                        ),
                      ),
                    ),
                    child: Text(
                      'Production Entitlement',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AviaryColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    orgName,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '•',
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  ),
                  Text(
                    'Requester: ',
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                  Text(
                    req.userEmail,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: textPrimary,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '•',
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  ),
                  Icon(Icons.schedule_rounded, size: 12, color: textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    _formatDate(req.createdAt),
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0B1329)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    Text(
                      'Reason note: ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: textSecondary,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '"${req.notes ?? 'Standard commercial SDK licensing request for mobile checkout migration.'}"',
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final actions = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ElevatedButton.icon(
                onPressed: () => _showApproveDialog(context, req, cubit),
                style: ElevatedButton.styleFrom(
                  minimumSize: Size.zero,
                  backgroundColor: AviaryColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                label: const Text(
                  'Approve Access',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final success = await cubit.declineRequest(req.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          success
                              ? 'Declined request for ${req.packageName}'
                              : 'Failed to decline request',
                        ),
                      ),
                    );
                  }
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: Size.zero,
                  foregroundColor: textSecondary,
                  side: BorderSide(color: border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Decline', style: TextStyle(fontSize: 12.5)),
              ),
            ],
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [details, const SizedBox(height: 14), actions],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: details),
              const SizedBox(width: 16),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _buildPackageTiersSection(
    BuildContext context,
    AdminOperationsState state,
    AdminOperationsCubit cubit,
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
      padding: const EdgeInsets.all(26),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, headerConstraints) {
              final isCompact = headerConstraints.maxWidth < 750;
              final titleGroup = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Package Distribution Tiers',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.3,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Control how packages are exposed across the client portal and resolution pipeline.',
                    style: TextStyle(fontSize: 12.5, color: textSecondary),
                  ),
                ],
              );
              final actionButton = TextButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'To register a new package, publish via dart pub publish.',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                label: const Text(
                  'Configure New Package Tier',
                  style: TextStyle(fontSize: 12.5),
                ),
              );

              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleGroup,
                    const SizedBox(height: 12),
                    actionButton,
                  ],
                );
              }

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: titleGroup),
                  const SizedBox(width: 16),
                  actionButton,
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 800),
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(
                    isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  ),
                  horizontalMargin: 16,
                  columnSpacing: 24,
                  columns: const [
                    DataColumn(
                      label: Text(
                        'PACKAGE NAME',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'DISTRIBUTION TIER',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'RESOLUTION SCOPE',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'LAST PUBLISHED',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'STATUS',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'ACTIONS',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  rows: state.packages.map((pkg) {
                    final tierLabel = pkg.visibility == 'catalog'
                        ? 'Catalog & Dependency'
                        : pkg.visibility == 'dependency'
                        ? 'Dependency Only'
                        : 'Internal Only';

                    final tierColor = pkg.visibility == 'catalog'
                        ? AviaryColors.primary
                        : pkg.visibility == 'dependency'
                        ? const Color(0xFF475569)
                        : const Color(0xFF7C3AED);

                    final scopeDesc = pkg.visibility == 'catalog'
                        ? 'Visible in portal, resolvable via pub get'
                        : pkg.visibility == 'dependency'
                        ? 'Hidden from browse, transitive dependency only'
                        : 'Strictly internal developer tokens only';

                    return DataRow(
                      cells: [
                        DataCell(
                          Row(
                            children: [
                              Icon(
                                pkg.visibility == 'internal'
                                    ? Icons.lock_outline_rounded
                                    : Icons.inventory_2_outlined,
                                size: 16,
                                color: tierColor,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                pkg.name,
                                style: TextStyle(
                                  fontFamily: 'JetBrains Mono',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          InkWell(
                            onTap: () =>
                                _showConfigureTierDialog(context, pkg, cubit),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: tierColor.withValues(
                                  alpha: isDark ? 0.2 : 0.08,
                                ),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: tierColor.withValues(
                                    alpha: isDark ? 0.4 : 0.2,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    tierLabel,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: tierColor,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.arrow_drop_down,
                                    size: 14,
                                    color: tierColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            scopeDesc,
                            style: TextStyle(
                              fontSize: 12,
                              color: textSecondary,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            _formatDate(pkg.updatedAt),
                            style: TextStyle(
                              fontSize: 12,
                              color: textSecondary,
                            ),
                          ),
                        ),
                        DataCell(
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: AviaryColors.statusOperational,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'Active',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AviaryColors.statusOperational,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          OutlinedButton(
                            onPressed: () =>
                                _showConfigureTierDialog(context, pkg, cubit),
                            style: OutlinedButton.styleFrom(
                              minimumSize: Size.zero,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              side: BorderSide(color: border),
                            ),
                            child: const Text(
                              'Configure',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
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
