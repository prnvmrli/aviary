import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../core/theme/aviary_theme.dart';
import '../../../../l10n/app_localizations_ext.dart';
import '../../../../shared/widgets/aviary_button.dart';
import '../../../../shared/widgets/aviary_logo.dart';
import '../bloc/login_cubit.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({required this.authSession, required this.from, super.key});

  final AuthSession authSession;
  final String? from;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _passwordHidden = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;

    return BlocProvider(
      create: (_) => LoginCubit(widget.authSession),
      child: BlocListener<LoginCubit, LoginState>(
        listenWhen: (previous, current) => previous.success != current.success,
        listener: (context, state) {
          if (state.success) {
            context.go(widget.from ?? '/dashboard');
          }
        },
        child: Scaffold(
          backgroundColor: p.paper,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: BlocBuilder<LoginCubit, LoginState>(
                  builder: (context, state) {
                    final cubit = context.read<LoginCubit>();
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: AviaryLogoMark(size: 40, borderRadius: 8),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          l10n.signInToAviary,
                          style: TextStyle(
                            fontFamily: kUiFontFamily,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            height: 1.2,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.signInSubtitle,
                          style: TextStyle(
                            fontFamily: kUiFontFamily,
                            fontSize: 13,
                            height: 1.45,
                            color: p.mossInk,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          l10n.emailLabel,
                          style: TextStyle(
                            fontFamily: kUiFontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _emailController,
                          onChanged: cubit.onEmailChanged,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          style: TextStyle(
                            fontFamily: kUiFontFamily,
                            fontSize: 15,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.passwordLabel,
                          style: TextStyle(
                            fontFamily: kUiFontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _passwordController,
                          onChanged: cubit.onPasswordChanged,
                          obscureText: _passwordHidden,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            suffixIcon: IconButton(
                              tooltip: _passwordHidden
                                  ? l10n.showPassword
                                  : l10n.hidePassword,
                              icon: Icon(
                                _passwordHidden
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: p.mossInk,
                              ),
                              onPressed: () => setState(
                                () => _passwordHidden = !_passwordHidden,
                              ),
                            ),
                          ),
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => cubit.login(),
                          style: TextStyle(
                            fontFamily: kUiFontFamily,
                            fontSize: 15,
                            color: p.ink,
                          ),
                        ),
                        if (state.errorType != null) ...[
                          const SizedBox(height: 12),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              _errorMessage(state.errorType!),
                              style: TextStyle(
                                fontFamily: kUiFontFamily,
                                fontSize: 13,
                                height: 1.45,
                                color: p.rust,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        AviaryButton(
                          label: l10n.signInCta,
                          expanded: true,
                          busy: state.loading,
                          onPressed: state.loading ? null : cubit.login,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.signInHelp,
                          style: TextStyle(
                            fontFamily: kUiFontFamily,
                            fontSize: 13,
                            height: 1.45,
                            color: p.mossInk,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _errorMessage(LoginErrorType type) {
    switch (type) {
      case LoginErrorType.emptyCredentials:
        return 'Enter both email and password.';
      case LoginErrorType.invalidCredentials:
        return 'Invalid email or password.';
      case LoginErrorType.emptyToken:
        return 'Enter a token.';
      case LoginErrorType.invalidToken:
        return 'Invalid token.';
    }
  }
}
