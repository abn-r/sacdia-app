import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/auth/social_auth_client.dart';
import 'package:sacdia_app/core/auth/social_credential.dart';
import 'package:sacdia_app/core/constants/app_constants.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/core/storage/secure_storage.dart';
import 'package:sacdia_app/features/auth/data/datasources/auth_remote_data_source.dart';

import '../../../support/http_adapters.dart';

class _MemorySecureStorage implements SecureStorage {
  final _store = <String, String>{AppConstants.tokenKey: 'tok'};

  @override
  Future<void> write(String key, String value) async => _store[key] = value;
  @override
  Future<String?> read(String key) async => _store[key];
  @override
  Future<bool> contains(String key) async => _store.containsKey(key);
  @override
  Future<void> delete(String key) async => _store.remove(key);
  @override
  Future<void> deleteAll() async => _store.clear();
  @override
  Future<Map<String, String>> readAll() async => Map.unmodifiable(_store);
}

class _NoSocialAuthClient implements SocialAuthClient {
  @override
  Future<SocialCredential?> signIn(SocialProvider provider) async => null;
  @override
  bool supports(SocialProvider provider) => false;
}

AuthRemoteDataSourceImpl _build(HttpClientAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000'))
    ..httpClientAdapter = adapter;
  return AuthRemoteDataSourceImpl(
    dio: dio,
    baseUrl: 'http://localhost:3000',
    secureStorage: _MemorySecureStorage(),
    socialAuth: _NoSocialAuthClient(),
  );
}

void main() {
  test('success only posts: no /auth/me with the revoked token', () async {
    final adapter = JsonAdapter(200, {'success': true});
    await _build(adapter).updatePassword('old', 'New-pass-12345');

    expect(adapter.lastRequest?.uri.path, endsWith('/auth/update-password'));
  });

  test('a business code from the server is propagated as errorCode', () async {
    final adapter = JsonAdapter(400, {
      'code': 'AUTH_INVALID_PASSWORD',
      'message': 'Invalid password',
    });

    await expectLater(
      _build(adapter).updatePassword('bad', 'New-pass-12345'),
      throwsA(
        isA<AuthException>()
            .having((e) => e.errorCode, 'errorCode', 'AUTH_INVALID_PASSWORD')
            .having((e) => e.code, 'code', 400),
      ),
    );
  });
}
