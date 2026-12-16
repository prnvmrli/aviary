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
import '../../../../shared/widgets/command_block.dart';
import '../../../../shared/widgets/panel.dart';
import '../../../../shared/widgets/register_row.dart';
import '../../data/packages_repository.dart';
import '../bloc/package_detail_cubit.dart';
import '../../../../shared/format/relative_time.dart';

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
  String get _hostedUrl {
    final base = Uri.base;
    if (base.scheme == 'http' || base.scheme == 'https') {
      return base.origin;
    }
    return 'http://localhost:8080';
  }

  int _selectedTab = 0;

  String _installCommand(
    BuildContext context,
    String name, {
    required double textWidth,
  }) {
    final urlLine = '  --hosted-url $_hostedUrl';
    if (_monoWidth(context, urlLine) <= textWidth) {
      return 'dart pub add $name \\\n$urlLine';
    }
    return 'dart pub add $name \\\n  --hosted-url \\\n  $_hostedUrl';
  }

  double _monoWidth(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontFamily: kMonoFontFamily, fontSize: 13),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
  // 0: Readme, 1: Versions, 2: Changelog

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
    final p = context.palette;
    final l10n = context.l10n;
    final notesController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: p.leaf,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: p.rule),
        ),
        title: Text(
          '${l10n.requestAccess}: ${package.name}',
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: p.ink,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.requestAccessSubtitle,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                height: 1.45,
                color: p.mossInk,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: notesController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: l10n.notesOptionalLabel,
                hintText: l10n.notesOptionalHint,
              ),
            ),
          ],
        ),
        actions: [
          AviaryButton(
            label: l10n.cancel,
            variant: AviaryButtonVariant.text,
            onPressed: () => Navigator.of(dialogCtx).pop(),
          ),
          AviaryButton(
            label: l10n.submitRequest,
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
                          ? l10n.requestSubmitted(package.name)
                          : l10n.requestSubmitFailed,
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;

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
                        size: 40,
                        color: p.rust,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.packageLoadFailed,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        state.message,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      AviaryButton(
                        label: l10n.tryAgain,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        onPressed: () => context
                            .read<PackageDetailCubit>()
                            .load(name: widget.name, version: widget.version),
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
            final isCompact = MediaQuery.sizeOf(context).width < kCompactWidth;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 16 : 24,
                vertical: isCompact ? 20 : 32,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: isCompact
                      ? _buildCompactBody(context, package, accessRequested)
                      : _buildDesktopBody(context, package, accessRequested),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDesktopBody(
    BuildContext context,
    WebapiDetailView package,
    bool accessRequested,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBackLink(context),
              const SizedBox(height: 16),
              _buildHeaderBlock(context, package, isCompact: false),
              const SizedBox(height: 28),
              _buildTabs(context, package),
              const SizedBox(height: 24),
              _buildTabContent(context, package),
            ],
          ),
        ),
        const SizedBox(width: 40),
        Expanded(
          flex: 4,
          child: _buildInstallPanel(
            context,
            package,
            accessRequested,
            isCompact: false,
          ),
        ),
      ],
    );
  }

  Widget _buildCompactBody(
    BuildContext context,
    WebapiDetailView package,
    bool accessRequested,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildBackLink(context),
        const SizedBox(height: 12),
        _buildHeaderBlock(context, package, isCompact: true),
        const SizedBox(height: 20),
        _buildInstallPanel(context, package, accessRequested, isCompact: true),
        const SizedBox(height: 24),
        _buildTabs(context, package),
        const SizedBox(height: 20),
        _buildTabContent(context, package),
      ],
    );
  }

  Widget _buildBackLink(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => context.go('/packages'),
          child: Text(
            context.l10n.allPackages,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: p.kingfisher,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBlock(
    BuildContext context,
    WebapiDetailView package, {
    required bool isCompact,
  }) {
    final p = context.palette;
    final l10n = context.l10n;
    final description = package.description.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          package.name,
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
        Wrap(
          spacing: 14,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              package.version,
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: p.ink,
              ),
            ),
            Text(
              l10n.publishedRelative(relativeTime(l10n, package.createdAt)),
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.mossInk,
              ),
            ),
            Text(
              _tierLabel(context, package.visibility),
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.mossInk,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          description.isNotEmpty ? description : l10n.noDescription,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            height: 1.45,
            color: p.ink,
          ),
        ),
      ],
    );
  }

  Widget _buildInstallPanel(
    BuildContext context,
    WebapiDetailView package,
    bool accessRequested, {
    required bool isCompact,
  }) {
    final p = context.palette;
    final l10n = context.l10n;

    final copyCommand = 'dart pub add ${package.name} --hosted-url $_hostedUrl';
    final uploader = package.uploaders.isNotEmpty
        ? package.uploaders.first
        : l10n.platformTeam;

    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.installHeading,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 14),
          // Two lines only when "--hosted-url <url>" fits on one line in the
          // block's real width; otherwise three, so a long URL never wraps
          // mid-way (narrow side panel, phones, long hosts).
          LayoutBuilder(
            builder: (context, constraints) => CommandBlock(
              command: _installCommand(
                context,
                package.name,
                // CommandBlock: 16px padding each side, plus the "$ " prompt.
                textWidth:
                    constraints.maxWidth - 32 - _monoWidth(context, r'$ '),
              ),
              copyText: copyCommand,
              copyLabel: l10n.copyCommand,
              copiedLabel: l10n.copied,
              copyFailedLabel: l10n.copyFailed,
              showPrompt: true,
              expandButton: isCompact,
            ),
          ),
          const SizedBox(height: 16),
          _buildAccessState(context, package, accessRequested),
          if (!isCompact) ...[
            const SizedBox(height: 16),
            Divider(color: p.rule, height: 1, thickness: 1),
            const SizedBox(height: 14),
            _buildMetaRow(
              context,
              label: l10n.dartSdkLabel,
              value: '>=3.6.0',
              mono: true,
            ),
            const SizedBox(height: 8),
            _buildMetaRow(
              context,
              label: l10n.licenceLabel,
              value: 'Proprietary',
            ),
            const SizedBox(height: 8),
            _buildMetaRow(
              context,
              label: l10n.uploadedByLabel,
              value: uploader,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAccessState(
    BuildContext context,
    WebapiDetailView package,
    bool accessRequested,
  ) {
    final p = context.palette;
    final l10n = context.l10n;

    if (package.isSubscribed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: p.moss,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.accessActive,
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.firstTimeTokenHint(_hostedUrl),
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 13,
              height: 1.45,
              color: p.mossInk,
            ),
          ),
        ],
      );
    }

    if (accessRequested) {
      return Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.mossInk, width: 1.5),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            l10n.accessRequested,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              color: p.mossInk,
            ),
          ),
        ],
      );
    }

    return AviaryButton(
      label: l10n.requestAccess,
      expanded: true,
      onPressed: () => _showRequestAccessDialog(context, package),
    );
  }

  Widget _buildMetaRow(
    BuildContext context, {
    required String label,
    required String value,
    bool mono = false,
  }) {
    final p = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 13,
            color: p.mossInk,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: mono ? kMonoFontFamily : kUiFontFamily,
              fontSize: 13,
              color: p.ink,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabs(BuildContext context, WebapiDetailView package) {
    final p = context.palette;
    final l10n = context.l10n;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.rule, width: 1)),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 8,
        children: [
          _TabItem(
            label: l10n.tabReadme,
            selected: _selectedTab == 0,
            onTap: () => setState(() => _selectedTab = 0),
          ),
          _TabItem(
            label: l10n.tabVersionsCount(package.versions.length),
            selected: _selectedTab == 1,
            onTap: () => setState(() => _selectedTab = 1),
          ),
          _TabItem(
            label: l10n.tabChangelog,
            selected: _selectedTab == 2,
            onTap: () => setState(() => _selectedTab = 2),
          ),
        ],
      ),
    );
  }

  Widget _buildTabContent(BuildContext context, WebapiDetailView package) {
    switch (_selectedTab) {
      case 1:
        return _buildVersionsTab(context, package);
      case 2:
        return _buildChangelogTab(context, package);
      case 0:
      default:
        return _buildReadmeTab(context, package);
    }
  }

  Widget _buildReadmeTab(BuildContext context, WebapiDetailView package) {
    final p = context.palette;
    final readme = package.readme?.trim();

    return Text(
      readme != null && readme.isNotEmpty
          ? readme
          : context.l10n.noReadme(package.name),
      style: TextStyle(
        fontFamily: kUiFontFamily,
        fontSize: 15,
        height: 1.45,
        color: p.ink,
      ),
    );
  }

  Widget _buildVersionsTab(BuildContext context, WebapiDetailView package) {
    final p = context.palette;
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(color: p.rule, height: 1, thickness: 1),
        for (final v in package.versions)
          RegisterRow(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      v.version,
                      style: TextStyle(
                        fontFamily: kMonoFontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      relativeTime(context.l10n, v.createdAt),
                      style: TextStyle(
                        fontFamily: kUiFontFamily,
                        fontSize: 13,
                        color: p.mossInk,
                      ),
                    ),
                  ],
                ),
                AviaryButton(
                  label: l10n.copy,
                  variant: AviaryButtonVariant.outlined,
                  onPressed: () async {
                    try {
                      await Clipboard.setData(
                        ClipboardData(
                          text:
                              'dart pub add ${package.name}:${v.version} --hosted-url $_hostedUrl',
                        ),
                      );
                    } catch (_) {}
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildChangelogTab(BuildContext context, WebapiDetailView package) {
    final p = context.palette;
    final changelog = package.changelog?.trim();

    return Text(
      changelog != null && changelog.isNotEmpty
          ? changelog
          : context.l10n.noChangelog(package.name),
      style: TextStyle(
        fontFamily: kUiFontFamily,
        fontSize: 15,
        height: 1.45,
        color: p.ink,
      ),
    );
  }

  String _tierLabel(BuildContext context, String visibility) {
    final l10n = context.l10n;
    switch (visibility) {
      case 'dependency':
        return l10n.tierDependency;
      case 'internal':
        return l10n.tierInternal;
      case 'catalog':
      default:
        return l10n.tierCatalog;
    }
  }
}

class _TabItem extends StatefulWidget {
  const _TabItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabItem> createState() => _TabItemState();
}

class _TabItemState extends State<_TabItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = widget.selected || _hovered ? p.ink : p.mossInk;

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
          padding: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: widget.selected ? p.goldfinch : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
