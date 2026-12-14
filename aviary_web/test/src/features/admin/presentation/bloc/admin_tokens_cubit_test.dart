import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/features/admin/data/admin_repository.dart';
import 'package:aviary_web/src/features/admin/presentation/bloc/admin_tokens_cubit.dart';

void main() {
  test(
    'createToken sends name and expiry_days without can_download or can_publish',
    () async {
      Map<String, dynamic>? capturedBody;
      final client = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/admin/tokens') {
          capturedBody = json.decode(request.body) as Map<String, dynamic>;
          return http.Response(
            json.encode({
              'data': {'token': 'tok_123'},
            }),
            200,
          );
        }
        return http.Response(json.encode({'data': <dynamic>[]}), 200);
      });

      final apiClient = ApiClient(
        baseUrl: 'https://aviary.test/',
        client: client,
      );
      final repository = AdminRepository(apiClient);
      final cubit = AdminTokensCubit(adminRepository: repository);
      addTearDown(() async {
        await cubit.close();
        apiClient.close();
      });

      final states = <AdminTokensState>[];
      final sub = cubit.stream.listen(states.add);
      addTearDown(sub.cancel);

      cubit.setTokenName('ci-token');
      cubit.setExpiryDays('30');
      await cubit.createToken();

      expect(capturedBody, isNotNull);
      expect(capturedBody!['name'], 'ci-token');
      expect(capturedBody!['expiry_days'], 30);
      expect(capturedBody!.containsKey('can_download'), isFalse);
      expect(capturedBody!.containsKey('can_publish'), isFalse);
      expect(cubit.state.createdToken, 'tok_123');
      expect(
        states.any((s) => s.notice?.type == AdminNoticeType.tokenCreated),
        isTrue,
      );
      expect(cubit.state.errorMessage, isNull);
    },
  );

  test('createToken surfaces 403 error message from server', () async {
    const serverMessage =
        'No active subscription. Request access to a package first.';
    final client = MockClient((request) async {
      if (request.method == 'POST' && request.url.path == '/admin/tokens') {
        return http.Response(
          json.encode({
            'error': {'message': serverMessage},
          }),
          403,
        );
      }
      return http.Response(json.encode({'data': <dynamic>[]}), 200);
    });

    final apiClient = ApiClient(
      baseUrl: 'https://aviary.test/',
      client: client,
    );
    final repository = AdminRepository(apiClient);
    final cubit = AdminTokensCubit(adminRepository: repository);
    addTearDown(() async {
      await cubit.close();
      apiClient.close();
    });

    cubit.setTokenName('customer-token');
    await cubit.createToken();

    expect(cubit.state.loading, isFalse);
    expect(cubit.state.createdToken, isNull);
    expect(cubit.state.errorMessage, serverMessage);
  });

  test('createToken validates required token name and expiry range', () async {
    final client = MockClient(
      (_) async => http.Response(json.encode({'data': <dynamic>[]}), 200),
    );
    final apiClient = ApiClient(
      baseUrl: 'https://aviary.test/',
      client: client,
    );
    final repository = AdminRepository(apiClient);
    final cubit = AdminTokensCubit(adminRepository: repository);
    addTearDown(() async {
      await cubit.close();
      apiClient.close();
    });

    await cubit.createToken();
    expect(cubit.state.errorMessage, 'Token name is required');

    cubit.setTokenName('valid-name');
    cubit.setExpiryDays('0');
    await cubit.createToken();
    expect(cubit.state.errorMessage, 'Expiry days must be 1-3650');
  });
}
