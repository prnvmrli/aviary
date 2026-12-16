import 'package:aviary_api/models.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../core/theme/aviary_theme.dart';
import '../../../../l10n/app_localizations_ext.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/aviary_button.dart';
import '../../../../shared/widgets/register_row.dart';
import '../../data/packages_repository.dart';
import '../bloc/package_list_cubit.dart';
import '../../../../shared/format/relative_time.dart';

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
  String _selectedAccess = 'all';
  String _selectedSort = 'updatedAt';

  bool get _isPrivileged =>
      widget.authSession.isLoggedIn &&
      (widget.authSession.isAdmin || widget.authSession.isDeveloper);

  bool get _isCustomer => widget.authSession.isLoggedIn && !_isPrivileged;

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  // One cubit for the page's life: tab, sort and page changes reload it in
  // place, so the header and the current rows stay on screen.
  late final PackageListCubit _cubit = PackageListCubit(
    widget.packagesRepository,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PackageListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page ||
        oldWidget.size != widget.size ||
        oldWidget.searchQuery != widget.searchQuery) {
      _load();
    }
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  void _load() {
    _cubit.load(
      size: widget.size,
      page: widget.page,
      searchQuery: widget.searchQuery,
      visibility: _selectedVisibility == 'all' ? null : _selectedVisibility,
      access: _isCustomer && _selectedAccess != 'all' ? _selectedAccess : null,
      sort: _selectedSort,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return AppScaffold(
      authSession: widget.authSession,
      searchQuery: widget.searchQuery,
      onSearch: (value) => _search(context, value),
      body: BlocProvider.value(
        value: _cubit,
        child: Builder(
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
                            size: 40,
                            color: p.rust,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Failed to load packages',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            state.message,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 16),
                          AviaryButton(
                            label: context.l10n.tryAgain,
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            onPressed: _load,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final ListApi? data = switch (state) {
                  PackageListLoaded(:final data) => data,
                  PackageListLoading(:final previous) => previous,
                  PackageListError() => null,
                };
                if (data == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                final refreshing = state is PackageListLoading;
                final pageCount = (data.count / widget.size).ceil();
                final isCompact =
                    MediaQuery.sizeOf(context).width < kCompactWidth;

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
                          _buildPageHeader(context, isCompact),
                          const SizedBox(height: 24),
                          _buildFilterRow(context, data, isCompact),
                          const SizedBox(height: 14),
                          // A 2px line while a tab, sort or page reload runs;
                          // the old rows stay until the new ones arrive.
                          SizedBox(
                            height: 2,
                            child: refreshing
                                ? LinearProgressIndicator(
                                    minHeight: 2,
                                    color: p.ink,
                                    backgroundColor: Colors.transparent,
                                  )
                                : null,
                          ),
                          if (data.packages.isEmpty)
                            _buildEmptyState(context)
                          else
                            _buildRegisterTable(
                              context,
                              data.packages,
                              isCompact,
                            ),
                          if (pageCount > 1) ...[
                            const SizedBox(height: 28),
                            _buildPagination(context, pageCount),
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

  Widget _buildPageHeader(BuildContext context, bool isCompact) {
    final l10n = context.l10n;
    final p = context.palette;
    final query = widget.searchQuery?.trim();
    final hasQuery = query != null && query.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          hasQuery ? l10n.searchResultsFor(query) : l10n.packagesNav,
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
        Text(
          l10n.packagesSubtitle,
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            height: 1.45,
            color: p.mossInk,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterRow(BuildContext context, ListApi data, bool isCompact) {
    final l10n = context.l10n;
    final p = context.palette;
    final counts = data.counts;

    final Widget filterBar;
    if (_isPrivileged) {
      filterBar = Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: p.leaf,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: p.rule),
        ),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            _FilterTab(
              label: l10n.filterAll(data.count),
              selected: _selectedVisibility == 'all',
              onTap: () => _selectVisibility('all'),
            ),
            _FilterTab(
              label: l10n.tierCatalog,
              selected: _selectedVisibility == 'catalog',
              onTap: () => _selectVisibility('catalog'),
            ),
            _FilterTab(
              label: l10n.tierDependency,
              selected: _selectedVisibility == 'dependency',
              onTap: () => _selectVisibility('dependency'),
            ),
            _FilterTab(
              label: l10n.tierInternal,
              selected: _selectedVisibility == 'internal',
              onTap: () => _selectVisibility('internal'),
            ),
          ],
        ),
      );
    } else if (_isCustomer && counts != null) {
      filterBar = Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: p.leaf,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: p.rule),
        ),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            _FilterTab(
              label: l10n.filterAll(counts.all),
              selected: _selectedAccess == 'all',
              onTap: () => _selectAccess('all'),
            ),
            _FilterTab(
              label: l10n.filterMyAccess(counts.active),
              selected: _selectedAccess == 'active',
              onTap: () => _selectAccess('active'),
            ),
            _FilterTab(
              label: l10n.filterCanRequest(counts.requestable),
              selected: _selectedAccess == 'requestable',
              onTap: () => _selectAccess('requestable'),
            ),
          ],
        ),
      );
    } else {
      filterBar = Text(
        l10n.packageCount(data.count),
        style: TextStyle(
          fontFamily: kUiFontFamily,
          fontSize: 15,
          color: p.mossInk,
        ),
      );
    }

    final sortDropdown = Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: p.leaf,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: p.rule),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedSort,
          // Phones: fill the row and truncate rather than overflow.
          isExpanded: isCompact,
          icon: Icon(Icons.expand_more, size: 16, color: p.mossInk),
          style: TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: p.ink,
          ),
          dropdownColor: p.leaf,
          items: [
            DropdownMenuItem(
              value: 'updatedAt',
              child: Text(l10n.sortedByLastUpdated),
            ),
            DropdownMenuItem(
              value: 'download',
              child: Text(l10n.sortedByDownloads),
            ),
            DropdownMenuItem(value: 'name', child: Text(l10n.sortedByName)),
          ],
          onChanged: (value) {
            if (value != null && value != _selectedSort) {
              setState(() => _selectedSort = value);
              _load();
            }
          },
        ),
      ),
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [filterBar, const SizedBox(height: 10), sortDropdown],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      // The tabs flex (and wrap) so they never push the sort off the row.
      children: [
        Flexible(child: filterBar),
        const SizedBox(width: 16),
        sortDropdown,
      ],
    );
  }

  void _selectVisibility(String key) {
    if (_selectedVisibility != key) {
      setState(() => _selectedVisibility = key);
      _load();
    }
  }

  void _selectAccess(String key) {
    if (_selectedAccess != key) {
      setState(() => _selectedAccess = key);
      _load();
    }
  }

  Widget _buildRegisterTable(
    BuildContext context,
    List<ListApiPackage> packages,
    bool isCompact,
  ) {
    final l10n = context.l10n;
    final p = context.palette;

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(color: p.ink, height: 1, thickness: 1),
          for (final package in packages) _buildCompactRow(context, package),
        ],
      );
    }

    final headerStyle = TextStyle(
      fontFamily: kUiFontFamily,
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: p.mossInk,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.ink, width: 1)),
          ),
          child: Row(
            children: [
              Expanded(child: Text(l10n.columnPackage, style: headerStyle)),
              const SizedBox(width: 16),
              SizedBox(
                width: 100,
                child: Text(l10n.columnLatest, style: headerStyle),
              ),
              const SizedBox(width: 16),
              if (_isCustomer) ...[
                SizedBox(
                  width: 110,
                  child: Text(l10n.columnUpdated, style: headerStyle),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 165,
                  child: Text(l10n.columnYourAccess, style: headerStyle),
                ),
              ] else ...[
                SizedBox(width: 110, child: Text('Tier', style: headerStyle)),
                const SizedBox(width: 16),
                SizedBox(
                  width: 110,
                  child: Text(l10n.columnUpdated, style: headerStyle),
                ),
              ],
            ],
          ),
        ),
        for (final package in packages) _buildDesktopRow(context, package),
      ],
    );
  }

  Widget _buildDesktopRow(BuildContext context, ListApiPackage package) {
    final p = context.palette;
    final l10n = context.l10n;
    final description = package.description?.trim();

    return RegisterRow(
      onTap: () => context.go('/packages/${Uri.encodeComponent(package.name)}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  package.name,
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: p.kingfisher,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description != null && description.isNotEmpty
                      ? description
                      : l10n.noDescription,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontSize: 15,
                    height: 1.45,
                    color: p.mossInk,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 100,
            child: Text(
              package.latest,
              style: TextStyle(
                fontFamily: kMonoFontFamily,
                fontSize: 15,
                color: p.ink,
              ),
            ),
          ),
          const SizedBox(width: 16),
          if (_isCustomer) ...[
            SizedBox(
              width: 110,
              child: Text(
                relativeTime(context.l10n, package.updatedAt),
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontSize: 15,
                  color: p.mossInk,
                ),
              ),
            ),
            const SizedBox(width: 16),
            SizedBox(width: 165, child: _buildAccessCell(context, package)),
          ] else ...[
            SizedBox(
              width: 110,
              child: Text(
                _tierLabel(context, package.visibility),
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontSize: 15,
                  color: p.ink,
                ),
              ),
            ),
            const SizedBox(width: 16),
            SizedBox(
              width: 110,
              child: Text(
                relativeTime(context.l10n, package.updatedAt),
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontSize: 15,
                  color: p.mossInk,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompactRow(BuildContext context, ListApiPackage package) {
    final p = context.palette;
    final l10n = context.l10n;
    final description = package.description?.trim();

    return RegisterRow(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      onTap: () => context.go('/packages/${Uri.encodeComponent(package.name)}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            package.name,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: p.kingfisher,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description != null && description.isNotEmpty
                ? description
                : l10n.noDescription,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              height: 1.45,
              color: p.mossInk,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                package.latest,
                style: TextStyle(
                  fontFamily: kMonoFontFamily,
                  fontSize: 15,
                  color: p.ink,
                ),
              ),
              if (_isCustomer) ...[
                Text(
                  relativeTime(context.l10n, package.updatedAt),
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontSize: 15,
                    color: p.mossInk,
                  ),
                ),
                _buildAccessCell(context, package),
              ] else ...[
                Text(
                  _tierLabel(context, package.visibility),
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontSize: 15,
                    color: p.ink,
                  ),
                ),
                Text(
                  relativeTime(context.l10n, package.updatedAt),
                  style: TextStyle(
                    fontFamily: kUiFontFamily,
                    fontSize: 15,
                    color: p.mossInk,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAccessCell(BuildContext context, ListApiPackage package) {
    final p = context.palette;
    final l10n = context.l10n;
    final access = package.access ?? 'none';

    if (access == 'active') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: p.moss, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              l10n.accessActive,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.ink,
              ),
            ),
          ),
        ],
      );
    }

    if (access == 'requested') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.mossInk, width: 1.5),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              l10n.accessRequested,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 15,
                color: p.mossInk,
              ),
            ),
          ),
        ],
      );
    }

    // Hug the label at the cell's start, like "Active" and "Requested".
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      child: AviaryButton(
        label: l10n.requestAccess,
        variant: AviaryButtonVariant.text,
        foregroundColor: p.kingfisher,
        // Inline with the other access states: no inset, 24px target.
        padding: EdgeInsets.zero,
        minHeight: 24,
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final ok = await context.read<PackageListCubit>().requestAccess(
            packageName: package.name,
          );
          if (!ok) {
            messenger.showSnackBar(
              SnackBar(content: Text(l10n.requestSubmitFailed)),
            );
          }
        },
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

  Widget _buildEmptyState(BuildContext context) {
    final p = context.palette;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        children: [
          Text(
            'No packages found',
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.searchQuery != null && widget.searchQuery!.isNotEmpty
                ? 'No packages matching "${widget.searchQuery}" for the selected filter.'
                : 'No packages found matching the selected visibility filter.',
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 15,
              color: p.mossInk,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          AviaryButton(
            label: context.l10n.clearFilters,
            variant: AviaryButtonVariant.outlined,
            onPressed: () {
              setState(() => _selectedVisibility = 'all');
              context.go('/packages');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPagination(BuildContext context, int pageCount) {
    final p = context.palette;

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var index = 0; index < pageCount; index++)
          if (index == widget.page)
            Container(
              constraints: const BoxConstraints(minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: p.leaf,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: p.ink, width: 1.5),
              ),
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  fontFamily: kUiFontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                  height: 1.2,
                ),
              ),
            )
          else
            AviaryButton(
              label: '${index + 1}',
              variant: AviaryButtonVariant.outlined,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              onPressed: () {
                final query = widget.searchQuery?.trim();
                final params = <String, String>{'page': '$index'};
                if (query != null && query.isNotEmpty) {
                  params['q'] = query;
                }
                context.go(
                  Uri(path: '/packages', queryParameters: params).toString(),
                );
              },
            ),
      ],
    );
  }
}

class _FilterTab extends StatefulWidget {
  const _FilterTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_FilterTab> createState() => _FilterTabState();
}

class _FilterTabState extends State<_FilterTab> {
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
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.ink
                : (_hovered ? p.paper : Colors.transparent),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontFamily: kUiFontFamily,
              fontSize: 13,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              color: widget.selected ? p.paper : p.mossInk,
            ),
          ),
        ),
      ),
    );
  }
}
