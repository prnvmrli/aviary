import 'package:flutter_test/flutter_test.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/features/admin/presentation/bloc/login_cubit.dart';

void main() {
  test(
    'LoginCubit emits emptyCredentials when email/password are missing',
    () async {
      final authSession = _FakeAuthSession(nextPasswordLoginResult: true);
      final cubit = LoginCubit(authSession);
      addTearDown(cubit.close);

      await cubit.login();

      expect(cubit.state.errorType, LoginErrorType.emptyCredentials);
      expect(cubit.state.success, false);
    },
  );

  test(
    'LoginCubit emits invalidCredentials when auth rejects password login',
    () async {
      final authSession = _FakeAuthSession(nextPasswordLoginResult: false);
      final cubit = LoginCubit(authSession);
      addTearDown(cubit.close);

      cubit.onEmailChanged('dev@example.com');
      cubit.onPasswordChanged('bad-password');
      await cubit.login();

      expect(authSession.lastEmail, 'dev@example.com');
      expect(authSession.lastPassword, 'bad-password');
      expect(cubit.state.loading, false);
      expect(cubit.state.errorType, LoginErrorType.invalidCredentials);
      expect(cubit.state.success, false);
    },
  );

  test('LoginCubit emits success when auth accepts password login', () async {
    final authSession = _FakeAuthSession(nextPasswordLoginResult: true);
    final cubit = LoginCubit(authSession);
    addTearDown(cubit.close);

    cubit.onEmailChanged('dev@example.com');
    cubit.onPasswordChanged('secret');
    await cubit.login();

    expect(authSession.lastEmail, 'dev@example.com');
    expect(authSession.lastPassword, 'secret');
    expect(cubit.state.loading, false);
    expect(cubit.state.errorType, isNull);
    expect(cubit.state.success, true);
  });

  test('LoginCubit emits emptyToken when token is missing', () async {
    final authSession = _FakeAuthSession(nextTokenLoginResult: true);
    final cubit = LoginCubit(authSession);
    addTearDown(cubit.close);

    await cubit.loginWithToken();

    expect(cubit.state.errorType, LoginErrorType.emptyToken);
    expect(cubit.state.success, false);
  });

  test('LoginCubit emits invalidToken when auth rejects token login', () async {
    final authSession = _FakeAuthSession(nextTokenLoginResult: false);
    final cubit = LoginCubit(authSession);
    addTearDown(cubit.close);

    cubit.onTokenChanged('bad-token');
    await cubit.loginWithToken();

    expect(authSession.lastToken, 'bad-token');
    expect(cubit.state.loading, false);
    expect(cubit.state.errorType, LoginErrorType.invalidToken);
    expect(cubit.state.success, false);
  });

  test('LoginCubit emits success when auth accepts token login', () async {
    final authSession = _FakeAuthSession(nextTokenLoginResult: true);
    final cubit = LoginCubit(authSession);
    addTearDown(cubit.close);

    cubit.onTokenChanged('valid-token');
    await cubit.loginWithToken();

    expect(authSession.lastToken, 'valid-token');
    expect(cubit.state.loading, false);
    expect(cubit.state.errorType, isNull);
    expect(cubit.state.success, true);
  });
}

class _FakeAuthSession extends AuthSession {
  _FakeAuthSession({
    this.nextPasswordLoginResult = true,
    this.nextTokenLoginResult = true,
  }) : super(ApiClient());

  final bool nextPasswordLoginResult;
  final bool nextTokenLoginResult;
  String? lastEmail;
  String? lastPassword;
  String? lastToken;

  @override
  Future<bool> loginWithPassword({
    required String email,
    required String password,
  }) async {
    lastEmail = email;
    lastPassword = password;
    return nextPasswordLoginResult;
  }

  @override
  Future<bool> loginWithToken(String token) async {
    lastToken = token;
    return nextTokenLoginResult;
  }
}
