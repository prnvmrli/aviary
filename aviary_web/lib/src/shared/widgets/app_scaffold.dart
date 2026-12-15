import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/aviary_theme.dart';
import '../../l10n/app_localizations_ext.dart';
import 'top_header.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    required this.authSession,
    required this.searchQuery,
    required this.onSearch,
    required this.body,
    this.pendingRequestsCount,
    super.key,
  });

  final AuthSession authSession;
  final String? searchQuery;
  final ValueChanged<String> onSearch;
  final Widget body;
  final int? pendingRequestsCount;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Scaffold(
      backgroundColor: p.paper,
      body: Column(
        children: [
          TopHeader(
            authSession: authSession,
            searchQuery: searchQuery,
            onSearch: onSearch,
            pendingRequestsCount: pendingRequestsCount,
          ),
          Expanded(child: body),
          if (MediaQuery.sizeOf(context).width >= kCompactWidth)
            const _Footer(),
        ],
      ),
    );
  }
}

/// Quiet desktop footer: the product name only, no status (the person's
/// choice; there is no health check behind a status dot). Phones have none.
class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.rule)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              context.l10n.footerName,
              style: TextStyle(
                fontFamily: kUiFontFamily,
                fontSize: 13,
                color: p.mossInk,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
