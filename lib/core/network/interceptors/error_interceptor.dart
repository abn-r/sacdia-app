import 'dart:io';
import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../errors/exceptions.dart';

/// Interceptor para transformar errores de Dio en excepciones de la aplicación
class ErrorInterceptor extends Interceptor {
  /// Reads the server's `message`, which is a String for business errors and
  /// a List of strings for `VALIDATION_FAILED` (class-validator). Anything
  /// else returns null so the caller keeps its generic text. Never throws: a
  /// throw inside `onError` turns the 400 into a response-less DioException,
  /// which the data sources report as a connection error.
  static String? messageFromResponse(Object? raw) {
    if (raw is String && raw.isNotEmpty) return raw;
    if (raw is List && raw.isNotEmpty) {
      final first = raw.first;
      if (first is String && first.isNotEmpty) return first;
    }
    return null;
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // Transformar errores de Dio en excepciones manejables de la aplicación
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            message: tr('errors.connection_timeout'),
            error: ConnectionException(
              message: tr('errors.connection_timeout'),
              stackTrace: err.stackTrace,
            ),
            type: err.type,
          ),
        );

      case DioExceptionType.badResponse:
        final statusCode = err.response?.statusCode;
        final responseData = err.response?.data;
        String message = tr('errors.server_error');

        if (responseData is Map<String, dynamic>) {
          message = messageFromResponse(responseData['message']) ?? message;
        }

        if (statusCode == 401 || statusCode == 403) {
          return handler.reject(
            DioException(
              requestOptions: err.requestOptions,
              message: message,
              error: AuthException(
                message: message,
                code: statusCode,
                stackTrace: err.stackTrace,
              ),
              type: err.type,
              response: err.response,
            ),
          );
        } else if (statusCode == 422) {
          // Errores de validación
          Map<String, String>? fieldsErrors;
          if (responseData is Map<String, dynamic> &&
              responseData.containsKey('errors') &&
              responseData['errors'] is Map) {
            fieldsErrors = (responseData['errors'] as Map).map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            );
          }

          return handler.reject(
            DioException(
              requestOptions: err.requestOptions,
              message: message,
              error: ValidationException(
                message: message,
                fieldsErrors: fieldsErrors,
                stackTrace: err.stackTrace,
              ),
              type: err.type,
              response: err.response,
            ),
          );
        } else {
          return handler.reject(
            DioException(
              requestOptions: err.requestOptions,
              message: message,
              error: ServerException(
                message: message,
                code: statusCode,
                stackTrace: err.stackTrace,
              ),
              type: err.type,
              response: err.response,
            ),
          );
        }

      case DioExceptionType.cancel:
        return handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            error: ServerException(
              message: tr('errors.request_cancelled'),
              stackTrace: err.stackTrace,
            ),
            type: err.type,
          ),
        );

      case DioExceptionType.connectionError:
        return handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            message: tr('errors.connection_error'),
            error: ConnectionException(
              message: tr('errors.connection_error'),
              stackTrace: err.stackTrace,
            ),
            type: err.type,
          ),
        );

      case DioExceptionType.unknown:
        if (err.error is SocketException) {
          return handler.reject(
            DioException(
              requestOptions: err.requestOptions,
              message: tr('errors.no_internet'),
              error: ConnectionException(
                message: tr('errors.no_internet'),
                stackTrace: err.stackTrace,
              ),
              type: err.type,
            ),
          );
        }
        return handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            error: ServerException(
              message: tr('errors.unexpected',
                  namedArgs: {'details': err.message ?? ''}),
              stackTrace: err.stackTrace,
            ),
            type: err.type,
          ),
        );

      case DioExceptionType.badCertificate:
        return handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            error: ServerException(
              message: tr('errors.ssl_invalid'),
              stackTrace: err.stackTrace,
            ),
            type: err.type,
          ),
        );
    }
  }
}
