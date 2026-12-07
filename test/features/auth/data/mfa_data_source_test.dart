import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/auth/social_auth_client.dart';
import 'package:sacdia_app/core/auth/social_credential.dart';
import 'package:sacdia_app/core/constants/app_constants.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/core/network/interceptors/error_interceptor.dart';
import 'package:sacdia_app/core/storage/secure_storage.dart';
import 'package:sacdia_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:sacdia_app/features/auth/domain/entities/mfa.dart';

import '../../family/family_test_harness.dart';

/// R5-06: con la verificación en dos pasos activa, el login entrega un token
/// restringido y `/auth/me` responde 403 `GUARD_MFA_REQUIRED`. La sesión NO
/// se borra (hace falta para enviar el código) y `POST /auth/mfa/verify`
/// reemplaza el token por el completo.

class _MemorySecureStorage implements SecureStorage {
  final store = <String, String>{};

  @override
  Future<void> write(String key, String value) async => store[key] = value;
  @override
  Future<String?> read(String key) async => store[key];
  @override
  Future<bool> contains(String key) async => store.containsKey(key);
  @override
  Future<void> delete(String key) async => store.remove(key);
  @override
  Future<void> deleteAll() async => store.clear();
  @override
  Future<Map<String, String>> readAll() async => Map.unmodifiable(store);
}

class _NoSocialAuthClient implements SocialAuthClient {
  @override
  Future<SocialCredential?> signIn(SocialProvider provider) async => null;
  @override
  bool supports(SocialProvider provider) => false;
}

class _JsonAdapter implements HttpClientAdapter {
  _JsonAdapter(this.status, this.body);

  final int status;
  final Object body;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? _,
    Future<void>? __,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

({AuthRemoteDataSourceImpl source, _MemorySecureStorage storage}) _build(
  _JsonAdapter adapter,
) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000'))
    ..httpClientAdapter = adapter
    // El mismo interceptor que la app: debe conservar el cuerpo del error.
    ..interceptors.add(ErrorInterceptor());
  final storage = _MemorySecureStorage()
    ..store[AppConstants.tokenKey] = 'aal1-token'
    ..store[AppConstants.refreshTokenKey] = 'refresh-token';
  return (
    source: AuthRemoteDataSourceImpl(
      dio: dio,
      baseUrl: 'http://localhost:3000',
      secureStorage: storage,
      socialAuth: _NoSocialAuthClient(),
    ),
    storage: storage,
  );
}

Map<String, dynamic> _error(String code, int status) => {
      'status': 'error',
      'statusCode': status,
      'code': code,
      'message': 'RAW SERVER TEXT',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  group('/auth/me with a session pending the second step', () {
    test('403 GUARD_MFA_REQUIRED throws the code and keeps the tokens',
        () async {
      final built =
          _build(_JsonAdapter(403, _error(kMfaRequiredErrorCode, 403)));

      await expectLater(
        built.source.getCurrentUser(),
        throwsA(
          isA<AuthException>()
              .having((e) => e.errorCode, 'errorCode', kMfaRequiredErrorCode)
              .having((e) => e.code, 'code', 403),
        ),
      );
      expect(built.storage.store[AppConstants.tokenKey], 'aal1-token');
      expect(
          built.storage.store[AppConstants.refreshTokenKey], 'refresh-token');
    });

    test('any other 403 still clears the session', () async {
      final built = _build(_JsonAdapter(403, _error('GUARD_FORBIDDEN', 403)));

      expect(await built.source.getCurrentUser(), isNull);
      expect(built.storage.store[AppConstants.tokenKey], isNull);
    });
  });

  group('verifyMfa', () {
    test('a verified code stores the full token and keeps the refresh token',
        () async {
      final adapter =
          _JsonAdapter(201, {'verified': true, 'accessToken': 'aal2-token'});
      final built = _build(adapter);

      final result = await built.source.verifyMfa('123456');

      expect(result, MfaVerifyResult.verified);
      expect(adapter.lastRequest?.uri.path, endsWith('/auth/mfa/verify'));
      expect(adapter.lastRequest?.data, {'code': '123456'});
      expect(
        adapter.lastRequest?.headers['Authorization'],
        'Bearer aal1-token',
      );
      expect(built.storage.store[AppConstants.tokenKey], 'aal2-token');
      expect(
          built.storage.store[AppConstants.refreshTokenKey], 'refresh-token');
    });

    test('also reads a response wrapped in `data`', () async {
      final built = _build(_JsonAdapter(201, {
        'status': 'success',
        'data': {'verified': true, 'accessToken': 'aal2-token'},
      }));

      expect(await built.source.verifyMfa('123456'), MfaVerifyResult.verified);
      expect(built.storage.store[AppConstants.tokenKey], 'aal2-token');
    });

    test('a wrong code is invalidCode and leaves the restricted token',
        () async {
      final built = _build(_JsonAdapter(201, {'verified': false}));

      expect(
        await built.source.verifyMfa('000000'),
        MfaVerifyResult.invalidCode,
      );
      expect(built.storage.store[AppConstants.tokenKey], 'aal1-token');
    });

    test('a lock (429 AUTH_MFA_LOCKED) surfaces its code', () async {
      final built = _build(_JsonAdapter(429, _error(kMfaLockedErrorCode, 429)));

      await expectLater(
        built.source.verifyMfa('123456'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.errorCode, 'errorCode', kMfaLockedErrorCode)
              .having((e) => e.code, 'code', 429),
        ),
      );
      expect(built.storage.store[AppConstants.tokenKey], 'aal1-token');
    });

    test('without a stored token it fails as an expired session', () async {
      final built = _build(_JsonAdapter(201, {'verified': true}));
      built.storage.store.remove(AppConstants.tokenKey);

      await expectLater(
        built.source.verifyMfa('123456'),
        throwsA(isA<AuthException>().having((e) => e.code, 'code', 401)),
      );
    });
  });
}
