import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../core/theme/aviary_theme.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/aviary_logo.dart';
import '../../../../shared/widgets/fade_slide_in.dart';
import '../bloc/login_cubit.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({required this.authSession, required this.from, super.key});

  final AuthSession authSession;
  final String? from;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  int _activeTab = 0; // 0: Token, 1: Password
  bool _obscureToken = true;
  bool _obscurePassword = true;
  late final TextEditingController _tokenController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;

  @override
  void initState() {
    super.initState();
    _tokenController = TextEditingController();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AviaryColors.darkCard : AviaryColors.lightCard;
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textSecondary = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return BlocProvider(
      create: (_) => LoginCubit(widget.authSession),
      child: BlocListener<LoginCubit, LoginState>(
        listenWhen: (previous, current) => previous.success != current.success,
        listener: (context, state) {
          if (state.success) {
            context.go(widget.from ?? '/dashboard');
          }
        },
        child: AppScaffold(
          authSession: widget.authSession,
          searchQuery: null,
          onSearch: (value) => _search(context, value),
          body: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle ambient glow centered behind auth card
              IgnorePointer(
                child: Container(
                  width: 520,
                  height: 520,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AviaryColors.primary.withValues(
                          alpha: isDark ? 0.12 : 0.05,
                        ),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),

              // Centered Authentication Card
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 36,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: FadeSlideIn(
                      duration: const Duration(milliseconds: 320),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 36,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: border, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? Colors.black.withValues(alpha: 0.4)
                                  : Colors.black.withValues(alpha: 0.06),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: BlocBuilder<LoginCubit, LoginState>(
                          builder: (context, state) {
                            final cubit = context.read<LoginCubit>();
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Monogram / Logo Mark
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AviaryColors.primary.withValues(
                                          alpha: 0.35,
                                        ),
                                        blurRadius: 16,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const AviaryLogoMark(
                                    size: 52,
                                    borderRadius: 16,
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // Title & Subtitle
                                Text(
                                  'Sign in to Aviary',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: -0.5,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "Access your organization's private Dart & Flutter SDK packages.",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.45,
                                    color: textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 24),

                                // Segmented Auth Mode Switcher
                                _buildModeToggle(isDark),
                                const SizedBox(height: 22),

                                // Error Banner (if any)
                                if (state.errorType != null) ...[
                                  _buildErrorBanner(state.errorType!, isDark),
                                  const SizedBox(height: 18),
                                ],

                                // Active Form (Token vs Password)
                                if (_activeTab == 0)
                                  _buildTokenForm(cubit, state, isDark)
                                else
                                  _buildPasswordForm(cubit, state, isDark),

                                const SizedBox(height: 24),

                                // Footer Helper Notice
                                Text(
                                  'Need an access token? Contact your Aviary workspace administrator or engineering lead.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    height: 1.4,
                                    color: isDark
                                        ? AviaryColors.darkTextMuted
                                        : AviaryColors.lightTextMuted,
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeToggle(bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final inactiveBg = isDark
        ? const Color(0xFF0F172A)
        : const Color(0xFFF1F5F9);
    final activeBg = isDark ? const Color(0xFF334155) : const Color(0xFFFFFFFF);
    final textMuted = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: inactiveBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TabButton(
              label: 'Access Token',
              icon: Icons.vpn_key_outlined,
              isSelected: _activeTab == 0,
              activeBg: activeBg,
              textMuted: textMuted,
              onTap: () => setState(() => _activeTab = 0),
            ),
          ),
          Expanded(
            child: _TabButton(
              label: 'Email & Password',
              icon: Icons.lock_outline_rounded,
              isSelected: _activeTab == 1,
              activeBg: activeBg,
              textMuted: textMuted,
              onTap: () => setState(() => _activeTab = 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTokenForm(LoginCubit cubit, LoginState state, bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final inputBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textMuted = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'PERSONAL OR DEPLOY TOKEN',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: textMuted,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'CLI / CI-CD',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                fontFamily: 'JetBrains Mono',
                color: textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _tokenController,
          obscureText: _obscureToken,
          onChanged: cubit.onTokenChanged,
          onSubmitted: (_) {
            if (!state.loading) cubit.loginWithToken();
          },
          style: TextStyle(
            fontSize: 13,
            fontFamily: 'JetBrains Mono',
            color: textPrimary,
          ),
          decoration: InputDecoration(
            hintText: 'avy_live_948f219b...',
            hintStyle: TextStyle(
              fontSize: 13,
              fontFamily: 'JetBrains Mono',
              color: textMuted.withValues(alpha: 0.7),
            ),
            fillColor: inputBg,
            filled: true,
            prefixIcon: Icon(Icons.key_rounded, size: 18, color: textMuted),
            suffixIcon: IconButton(
              tooltip: _obscureToken ? 'Show token' : 'Hide token',
              icon: Icon(
                _obscureToken
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
                color: textMuted,
              ),
              onPressed: () => setState(() => _obscureToken = !_obscureToken),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: AviaryColors.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Hint Pill: Configured via `dart pub token add`
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E1B4B).withValues(alpha: 0.6)
                : const Color(0xFFEEF2FF),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF3730A3).withValues(alpha: 0.6)
                  : const Color(0xFFC7D2FE),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: isDark ? const Color(0xFF818CF8) : AviaryColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RichText(
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF334155),
                    ),
                    children: [
                      const TextSpan(text: 'Configured via '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF312E81)
                                : const Color(0xFFE0E7FF),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'dart pub token add',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'JetBrains Mono',
                              color: isDark
                                  ? const Color(0xFFC7D2FE)
                                  : AviaryColors.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Submit Button
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton(
            onPressed: state.loading ? null : cubit.loginWithToken,
            style: ElevatedButton.styleFrom(
              backgroundColor: AviaryColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            child: state.loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Authenticate with Token',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordForm(LoginCubit cubit, LoginState state, bool isDark) {
    final border = isDark ? AviaryColors.darkBorder : AviaryColors.lightBorder;
    final inputBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final textPrimary = isDark
        ? AviaryColors.darkTextPrimary
        : AviaryColors.lightTextPrimary;
    final textMuted = isDark
        ? AviaryColors.darkTextSecondary
        : AviaryColors.lightTextSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ACCOUNT EMAIL',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: textMuted,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          onChanged: cubit.onEmailChanged,
          onSubmitted: (_) {
            if (!state.loading) cubit.login();
          },
          style: TextStyle(fontSize: 13, color: textPrimary),
          decoration: InputDecoration(
            hintText: 'name@company.com',
            hintStyle: TextStyle(
              fontSize: 13,
              color: textMuted.withValues(alpha: 0.7),
            ),
            fillColor: inputBg,
            filled: true,
            prefixIcon: Icon(
              Icons.alternate_email_rounded,
              size: 18,
              color: textMuted,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: AviaryColors.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'PASSWORD',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: textMuted,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          onChanged: cubit.onPasswordChanged,
          onSubmitted: (_) {
            if (!state.loading) cubit.login();
          },
          style: TextStyle(fontSize: 13, color: textPrimary),
          decoration: InputDecoration(
            hintText: '••••••••',
            hintStyle: TextStyle(
              fontSize: 13,
              color: textMuted.withValues(alpha: 0.7),
            ),
            fillColor: inputBg,
            filled: true,
            prefixIcon: Icon(
              Icons.lock_outline_rounded,
              size: 18,
              color: textMuted,
            ),
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
                color: textMuted,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: AviaryColors.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton(
            onPressed: state.loading ? null : cubit.login,
            style: ElevatedButton.styleFrom(
              backgroundColor: AviaryColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            child: state.loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Sign In with Password',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(LoginErrorType errorType, bool isDark) {
    String message;
    switch (errorType) {
      case LoginErrorType.emptyCredentials:
        message = 'Please enter your account email and password.';
        break;
      case LoginErrorType.emptyToken:
        message = 'Please enter your personal or deploy access token.';
        break;
      case LoginErrorType.invalidCredentials:
        message = 'Invalid email or password. Please verify credentials.';
        break;
      case LoginErrorType.invalidToken:
        message = 'Invalid, revoked, or expired token.';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AviaryColors.statusError.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AviaryColors.statusError.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AviaryColors.statusError,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? const Color(0xFFFCA5A5)
                    : AviaryColors.statusError,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.activeBg,
    required this.textMuted,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final Color activeBg;
  final Color textMuted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeTextColor = isDark ? Colors.white : const Color(0xFF0F172A);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? AviaryColors.primary : textMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? activeTextColor : textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
