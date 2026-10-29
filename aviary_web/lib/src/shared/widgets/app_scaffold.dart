import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/aviary_theme.dart';
import 'master_footer.dart';
import 'top_header.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    required this.authSession,
    required this.searchQuery,
    required this.onSearch,
    required this.body,
    this.showFooter = true,
    super.key,
  });

  final AuthSession authSession;
  final String? searchQuery;
  final ValueChanged<String> onSearch;
  final Widget body;
  final bool showFooter;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvas = isDark ? AviaryColors.darkCanvas : AviaryColors.lightCanvas;

    return Scaffold(
      backgroundColor: canvas,
      body: Column(
        children: [
          TopHeader(
            authSession: authSession,
            searchQuery: searchQuery,
            onSearch: onSearch,
          ),
          Expanded(child: body),
          if (showFooter) const MasterFooter(),
        ],
      ),
    );
  }
}
