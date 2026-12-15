import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/aviary_theme.dart';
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
        ],
      ),
    );
  }
}
