import 'package:aviary_api/models.dart';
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
import '../../../../shared/widgets/register_row.dart';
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

class _DisplayRequest {
  const _DisplayRequest({required this.request, this.exiting = false});

  final AdminAccessRequest request;
  final bool exiting;
}

class _AdminOperationsPageState extends State<AdminOperationsPage> {
  final Map<int, String> _selectedTiers = {};
  final Map<int, int> _selectedDurations = {};
  final Set<int> _pendingExitIds = {};
  List<_DisplayRequest> _displayRequests = [];

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  void _syncRequests(List<AdminAccessRequest> incoming) {
    final incomingById = {for (final r in incoming) r.id: r};
    final updated = <_DisplayRequest>[];

    for (final existing in _displayRequests) {
      final id = existing.request.id;
      final fresh = incomingById.remove(id);
      if (fresh != null) {
        updated.add(_DisplayRequest(request: fresh));
      } else if (existing.exiting || _pendingExitIds.remove(id)) {
        updated.add(_DisplayRequest(request: existing.request, exiting: true));
      }
    }

    for (final fresh in incomingById.values) {
      updated.add(_DisplayRequest(request: fresh));
    }

    _displayRequests = updated;
  }

  void _removeExitedRequest(int id) {
    if (!mounted) return;
    setState(() {
      _displayRequests = _displayRequests
          .where((item) => item.request.id != id)
          .toList();
      _selectedTiers.remove(id);
      _selectedDurations.remove(id);
    });
  }

  Future<void> _handleApprove(
    BuildContext context,
    AdminOperationsCubit cubit,
    AdminAccessRequest request,
  ) async {
    final l10n = context.l10n;
    final tier = _selectedTiers[request.id] ?? 'enterprise';
    final durationDays = _selectedDurations[request.id] ?? 365;
    _pendingExitIds.add(request.id);
    final success = await cubit.approveRequest(
      request.id,
      tier: tier,
      durationDays: durationDays,
    );
    if (!success) {
      _pendingExitIds.remove(request.id);
    }
    if (!context.mounted) return;
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cubit.state.errorMessage ?? l10n.adminLoadFailed),
        ),
      );
    }
  }

  Future<void> _handleDecline(
    BuildContext context,
    AdminOperationsCubit cubit,
    AdminAccessRequest request,
  ) async {
    final l10n = context.l10n;
    _pendingExitIds.add(request.id);
    final success = await cubit.declineRequest(request.id);
    if (!success) {
      _pendingExitIds.remove(request.id);
    }
    if (!context.mounted) return;
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cubit.state.errorMessage ?? l10n.adminLoadFailed),
        ),
      );
    }
  }

  Future<void> _handleVisibilityChange(
    BuildContext context,
    AdminOperationsCubit cubit,
    ListApiPackage pkg,
    String visibility,
  ) async {
    if (pkg.visibility == visibility) return;
    final l10n = context.l10n;
    final success = await cubit.updatePackageTier(pkg.name, visibility);
    if (!context.mounted) return;
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(cubit.state.errorMessage ?? l10n.adminLoadFailed),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => AdminOperationsCubit(
        adminRepository: widget.adminRepository,
        packagesRepository: widget.packagesRepository,
      )..load(),
      child: BlocConsumer<AdminOperationsCubit, AdminOperationsState>(
        listener: (context, state) {
          setState(() {
            _syncRequests(state.filteredRequests);
          });
        },
        builder: (context, state) {
          final cubit = context.read<AdminOperationsCubit>();
          final isCompact = MediaQuery.sizeOf(context).width < kCompactWidth;
          final pendingCount = state.stats?.pendingApprovals;

          return AppScaffold(
            authSession: widget.authSession,
            searchQuery: null,
            onSearch: (value) => _search(context, value),
            pendingRequestsCount: pendingCount,
            body: _buildBody(context, state, cubit, isCompact),
          );
        },
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AdminOperationsState state,
    AdminOperationsCubit cubit,
    bool isCompact,
  ) {
    final p = context.palette;

    if (state.status == AdminOperationsStatus.initial ||
        (state.status == AdminOperationsStatus.loading &&
            state.stats == null)) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.status == AdminOperationsStatus.failure && state.stats == null) {
      final l10n = context.l10n;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 36, color: p.rust),
              const SizedBox(height: 12),
              Text(
                l10n.adminLoadFailed,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (state.errorMessage != null) ...[
                const SizedBox(height: 6),
                Text(
                  state.errorMessage!,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 16),
              AviaryButton(label: l10n.tryAgain, onPressed: cubit.load),
            ],
          ),
        ),
      );
    }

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
              _buildPageHeader(context, state, isCompact),
              const SizedBox(height: 36),
              _buildAccessRequestsSection(context, state, cubit, isCompact),
              const SizedBox(height: 44),
              _buildVisibilitySection(context, state, cubit, isCompact),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPageHeader(
    BuildContext context,
    AdminOperationsState state,
    bool isCompact,
  ) {
    final l10n = context.l10n;
    final p = context.palette;
    final pendingCount =
        state.stats?.pendingApprovals ?? state.pendingRequests.length;
    final activeSubscriptions = state.stats?.activeSubscriptions ?? 0;
    final totalPackages = state.stats?.totalPackages ?? state.packages.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.admin,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: isCompact ? 24 : 36,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.15,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 24,
          runSpacing: 6,
          children: [
            Text(
              l10n.requestsWaitingCount(pendingCount),
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.45,
                color: p.ink,
              ),
            ),
            Text(
              l10n.activeSubscriptionsCount(activeSubscriptions),
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w400,
                height: 1.45,
                color: p.mossInk,
              ),
            ),
            Text(
              l10n.packageCount(totalPackages),
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w400,
                height: 1.45,
                color: p.mossInk,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAccessRequestsSection(
    BuildContext context,
    AdminOperationsState state,
    AdminOperationsCubit cubit,
    bool isCompact,
  ) {
    final l10n = context.l10n;
    final p = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.accessRequestsHeading,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 12),
        if (_displayRequests.isEmpty)
          RegisterRow(
            showTopRule: true,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 20),
            child: Text(
              l10n.adminNoPendingRequests,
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
              for (var i = 0; i < _displayRequests.length; i++)
                _CollapsingRequestRow(
                  key: ValueKey('req-${_displayRequests[i].request.id}'),
                  exiting: _displayRequests[i].exiting,
                  onExited: () =>
                      _removeExitedRequest(_displayRequests[i].request.id),
                  child: _buildRequestRow(
                    context,
                    _displayRequests[i].request,
                    state,
                    cubit,
                    isCompact,
                    showTopRule: i == 0,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildRequestRow(
    BuildContext context,
    AdminAccessRequest request,
    AdminOperationsState state,
    AdminOperationsCubit cubit,
    bool isCompact, {
    required bool showTopRule,
  }) {
    final l10n = context.l10n;
    final p = context.palette;
    final isBusy = state.actionInProgressId == request.id;
    final selectedTier = _selectedTiers[request.id] ?? 'enterprise';
    final selectedDuration = _selectedDurations[request.id] ?? 365;

    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.requestWants(request.userEmail, request.packageName),
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _formatTimeAgo(request.createdAt),
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 13,
            height: 1.45,
            color: p.mossInk,
          ),
        ),
        if (request.notes != null && request.notes!.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '\u201C${request.notes!.trim()}\u201D',
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              height: 1.45,
              color: p.ink,
            ),
          ),
        ],
      ],
    );

    final tierSelect = _InlineSelect<String>(
      value: selectedTier,
      options: [
        _SelectOption(value: 'enterprise', label: l10n.planEnterprise),
        _SelectOption(value: 'growth', label: l10n.planGrowth),
        _SelectOption(value: 'starter', label: l10n.planStarter),
      ],
      enabled: !isBusy,
      onChanged: (value) {
        setState(() => _selectedTiers[request.id] = value);
      },
    );

    final durationSelect = _InlineSelect<int>(
      value: selectedDuration,
      options: [
        _SelectOption(value: 30, label: l10n.durationDays(30)),
        _SelectOption(value: 90, label: l10n.durationDays(90)),
        _SelectOption(value: 365, label: l10n.durationMonths(12)),
        _SelectOption(value: 730, label: l10n.durationMonths(24)),
      ],
      enabled: !isBusy,
      onChanged: (value) {
        setState(() => _selectedDurations[request.id] = value);
      },
    );

    final approveButton = AviaryButton(
      label: l10n.approve,
      busyLabel: l10n.approving,
      busy: isBusy,
      expanded: isCompact,
      onPressed: isBusy ? null : () => _handleApprove(context, cubit, request),
    );

    final declineButton = AviaryButton(
      label: l10n.decline,
      variant: AviaryButtonVariant.text,
      foregroundColor: p.rust,
      onPressed: isBusy ? null : () => _handleDecline(context, cubit, request),
    );

    return RegisterRow(
      showTopRule: showTopRule,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 0 : 4,
        vertical: 18,
      ),
      child: isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                textBlock,
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: tierSelect),
                    const SizedBox(width: 12),
                    Expanded(child: durationSelect),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: approveButton),
                    const SizedBox(width: 12),
                    declineButton,
                  ],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: textBlock),
                const SizedBox(width: 24),
                tierSelect,
                const SizedBox(width: 8),
                durationSelect,
                const SizedBox(width: 12),
                approveButton,
                const SizedBox(width: 4),
                declineButton,
              ],
            ),
    );
  }

  Widget _buildVisibilitySection(
    BuildContext context,
    AdminOperationsState state,
    AdminOperationsCubit cubit,
    bool isCompact,
  ) {
    final l10n = context.l10n;
    final p = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.visibilityHeading,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Text(
            l10n.visibilitySubtitle,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 13,
              height: 1.45,
              color: p.mossInk,
            ),
          ),
        ),
        const SizedBox(height: 16),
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
                  flex: 5,
                  child: Text(
                    l10n.columnPackage,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.mossInk,
                    ),
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: Text(
                    l10n.columnLatest,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.mossInk,
                    ),
                  ),
                ),
                SizedBox(
                  width: 160,
                  child: Text(
                    l10n.columnVisibility,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.mossInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (state.packages.isEmpty)
          RegisterRow(
            showTopRule: isCompact,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 20),
            child: Text(
              l10n.adminNoPackages,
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
              for (var i = 0; i < state.packages.length; i++)
                _buildPackageVisibilityRow(
                  context,
                  state.packages[i],
                  cubit,
                  isCompact,
                  showTopRule: isCompact && i == 0,
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildPackageVisibilityRow(
    BuildContext context,
    ListApiPackage pkg,
    AdminOperationsCubit cubit,
    bool isCompact, {
    required bool showTopRule,
  }) {
    final l10n = context.l10n;
    final p = context.palette;
    final currentVisibility =
        (pkg.visibility == 'dependency' || pkg.visibility == 'internal')
        ? pkg.visibility
        : 'catalog';

    final visibilitySelect = _InlineSelect<String>(
      value: currentVisibility,
      options: [
        _SelectOption(value: 'catalog', label: l10n.tierCatalog),
        _SelectOption(value: 'dependency', label: l10n.tierDependency),
        _SelectOption(value: 'internal', label: l10n.tierInternal),
      ],
      onChanged: (value) => _handleVisibilityChange(context, cubit, pkg, value),
    );

    if (isCompact) {
      return RegisterRow(
        showTopRule: showTopRule,
        padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pkg.name,
                    style: TextStyle(
                      fontFamily: kUiFontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pkg.latest,
                    style: TextStyle(
                      fontFamily: kMonoFontFamily,
                      fontSize: 13,
                      color: p.mossInk,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            visibilitySelect,
          ],
        ),
      );
    }

    return RegisterRow(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              pkg.name,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
          SizedBox(
            width: 140,
            child: Text(
              pkg.latest,
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontSize: 13,
                color: p.ink,
              ),
            ),
          ),
          SizedBox(
            width: 160,
            child: Align(
              alignment: Alignment.centerLeft,
              child: visibilitySelect,
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime dt) {
    final diff = DateTime.now().toUtc().difference(dt.toUtc());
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
    final months = diff.inDays ~/ 30;
    return months == 1 ? '1 month ago' : '$months months ago';
  }
}

/// Fades and collapses an approved/declined request row over 200ms.
/// When reduced motion is enabled, keeps the fade and drops the size collapse.
class _CollapsingRequestRow extends StatefulWidget {
  const _CollapsingRequestRow({
    super.key,
    required this.exiting,
    required this.onExited,
    required this.child,
  });

  final bool exiting;
  final VoidCallback onExited;
  final Widget child;

  @override
  State<_CollapsingRequestRow> createState() => _CollapsingRequestRowState();
}

class _CollapsingRequestRowState extends State<_CollapsingRequestRow>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 200);
  static const _curve = Cubic(0.23, 1, 0.32, 1);

  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _duration,
      value: widget.exiting ? 0.0 : 1.0,
    );
    _animation = CurvedAnimation(parent: _controller, curve: _curve);
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {
        widget.onExited();
      }
    });
    if (widget.exiting) {
      _controller.reverse(from: 1.0);
    }
  }

  @override
  void didUpdateWidget(covariant _CollapsingRequestRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.exiting && widget.exiting) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final faded = FadeTransition(opacity: _animation, child: widget.child);
    if (disableAnimations) {
      return faded;
    }
    return SizeTransition(
      sizeFactor: _animation,
      alignment: Alignment.topCenter,
      child: faded,
    );
  }
}

class _SelectOption<T> {
  const _SelectOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Inline select trigger with a 180ms ease-out floating menu from the trigger.
class _InlineSelect<T> extends StatefulWidget {
  const _InlineSelect({
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
  });

  final T value;
  final List<_SelectOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  State<_InlineSelect<T>> createState() => _InlineSelectState<T>();
}

class _InlineSelectState<T> extends State<_InlineSelect<T>>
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
    if (!widget.enabled || _isOpen) return;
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
              constraints: const BoxConstraints(minWidth: 140, maxWidth: 220),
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
                      _MenuOptionTile(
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
          enabled: widget.enabled,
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
            cursor: widget.enabled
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
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.enabled
                  ? () => _isOpen ? _closeMenu() : _openMenu()
                  : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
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
                  mainAxisSize: MainAxisSize.min,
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
                          color: widget.enabled ? p.ink : p.mossInk,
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

class _MenuOptionTile extends StatefulWidget {
  const _MenuOptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_MenuOptionTile> createState() => _MenuOptionTileState();
}

class _MenuOptionTileState extends State<_MenuOptionTile> {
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
