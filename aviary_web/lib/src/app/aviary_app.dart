import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:aviary_web/l10n/app_localizations.dart';

import '../core/theme/aviary_theme.dart';
import '../core/theme/theme_cubit.dart';
import '../features/admin/data/admin_repository.dart';
import 'app_dependencies.dart';
import 'app_router.dart';

Future<void> runAviaryApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = AppDependencies();
  await dependencies.authSession.restoreSession();
  runApp(AviaryApp(dependencies: dependencies));
}

class AviaryApp extends StatelessWidget {
  const AviaryApp({required this.dependencies, super.key});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) {
    final router = createAppRouter(dependencies);

    return RepositoryProvider<AdminRepository>.value(
      value: dependencies.adminRepository,
      child: BlocProvider.value(
        value: dependencies.themeCubit,
        child: BlocBuilder<ThemeCubit, ThemeMode>(
          bloc: dependencies.themeCubit,
          builder: (context, themeMode) {
            return MaterialApp.router(
              title: 'Aviary',
              debugShowCheckedModeBanner: false,
              routerConfig: router,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              themeMode: themeMode,
              theme: AviaryTheme.light(),
              darkTheme: AviaryTheme.dark(),
            );
          },
        ),
      ),
    );
  }
}
