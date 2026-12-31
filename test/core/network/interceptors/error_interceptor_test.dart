import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/core/network/interceptors/error_interceptor.dart';

/// Responde siempre con el estado y el cuerpo JSON configurados. Sin red.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Object? body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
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

Dio _dioWith(int status, Object? body) {
  return Dio(BaseOptions(baseUrl: 'http://localhost:3000'))
    ..httpClientAdapter = _FakeAdapter(status, body)
    ..interceptors.add(ErrorInterceptor());
}

Future<DioException> _failure(Dio dio) async {
  try {
    await dio.get<Object?>('/x');
  } on DioException catch (e) {
    return e;
  }
  fail('expected a DioException');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ErrorInterceptor.messageFromResponse', () {
    test('should return the string when it is non-empty', () {
      expect(ErrorInterceptor.messageFromResponse('boom'), 'boom');
    });

    test('should return null when the string is empty', () {
      expect(ErrorInterceptor.messageFromResponse(''), isNull);
    });

    test('should return the first element when it is a list of strings', () {
      expect(
        ErrorInterceptor.messageFromResponse(['first', 'second']),
        'first',
      );
    });

    test('should return null when the list is empty', () {
      expect(ErrorInterceptor.messageFromResponse(<String>[]), isNull);
    });

    test('should return null when the first list element is not a string', () {
      expect(ErrorInterceptor.messageFromResponse([42, 'x']), isNull);
    });

    test('should return null when the value is null', () {
      expect(ErrorInterceptor.messageFromResponse(null), isNull);
    });

    test('should return null when the value is a map', () {
      expect(ErrorInterceptor.messageFromResponse({'a': 'b'}), isNull);
    });
  });

  group('ErrorInterceptor.onError (badResponse)', () {
    // Los data sources caen a «Sin conexión» cuando `DioException.message` es
    // null: con respuesta del servidor el motivo tiene que viajar en él.
    for (final status in [403, 422, 409, 500]) {
      test('should expose the server reason on the DioException for $status',
          () async {
        final err = await _failure(
          _dioWith(status, {'code': 'X', 'message': 'No tienes permiso'}),
        );

        expect(err.message, 'No tienes permiso');
      });
    }

    test(
        'should keep the response and use the first message when the '
        'message is a list (VALIDATION_FAILED)', () async {
      final dio = _dioWith(400, {
        'status': 'error',
        'code': 'VALIDATION_FAILED',
        'message': ['email must be an email'],
      });

      final err = await _failure(dio);

      expect(err.response, isNotNull);
      expect(err.response!.statusCode, 400);
      expect(err.error, isA<ServerException>());
      expect((err.error as ServerException).message, 'email must be an email');
    });

    test('should use the message when it is a string', () async {
      final dio = _dioWith(400, {
        'status': 'error',
        'code': 'SOME_CODE',
        'message': 'Something went wrong',
      });

      final err = await _failure(dio);

      expect(err.response?.statusCode, 400);
      expect(err.error, isA<ServerException>());
      expect((err.error as ServerException).message, 'Something went wrong');
    });

    test('should fall back to the generic message when message is missing',
        () async {
      final dio = _dioWith(500, {'status': 'error'});

      final err = await _failure(dio);

      expect(err.response?.statusCode, 500);
      expect(err.error, isA<ServerException>());
      expect((err.error as ServerException).message, isNotEmpty);
    });

    test('should map 401 to AuthException', () async {
      final dio = _dioWith(401, {
        'status': 'error',
        'code': 'UNAUTHORIZED',
        'message': 'Invalid credentials',
      });

      final err = await _failure(dio);

      expect(err.response?.statusCode, 401);
      expect(err.error, isA<AuthException>());
      expect((err.error as AuthException).message, 'Invalid credentials');
    });
  });
}
