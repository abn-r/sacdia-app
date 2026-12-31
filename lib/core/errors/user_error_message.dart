import 'package:easy_localization/easy_localization.dart';

import 'exceptions.dart';
import 'failures.dart';

/// Mensaje traducido y apto para el usuario a partir de cualquier error.
///
/// Nunca devuelve `toString()` ni el texto crudo del servidor (p. ej.
/// `AppException: ... (Code: null)`). Orden:
/// 1. Código de negocio con traducción `errors.<codigo_en_minusculas>`
///    (`ACTING_FOR_SCOPE_DENIED`, `GUARDIANSHIP_*`, ...).
/// 2. Sin red / timeout → mensaje de conexión.
/// 3. Cualquier otra cosa → [fallbackKey] (por defecto `common.error_generic`).
///
/// Solo se lee el `code` de negocio; `details` NUNCA (ruling #11528).
String userErrorMessage(
  Object? error, {
  String fallbackKey = 'common.error_generic',
}) {
  final code = switch (error) {
    AppException(:final errorCode) => errorCode,
    Failure(:final errorCode) => errorCode,
    _ => null,
  };
  if (code != null && code.isNotEmpty) {
    final key = 'errors.${code.toLowerCase()}';
    final message = key.tr();
    if (message != key) return message;
  }
  if (isConnectivityError(error)) {
    return 'errors.connection_error'.tr();
  }
  return fallbackKey.tr();
}

/// `true` cuando el error es de conectividad (sin red, timeout o servidor
/// inalcanzable). Las vistas lo usan para mostrar un estado «sin conexión».
///
/// Muchos repositorios convierten la falta de red en un `ServerFailure` sin
/// código HTTP y solo conservan el texto que puso `ErrorInterceptor`: ese texto
/// también cuenta. Con código HTTP hubo respuesta, así que nunca es de red.
bool isConnectivityError(Object? error) {
  if (error is ConnectionException ||
      error is ConnectionFailure ||
      error is NetworkFailure) {
    return true;
  }
  final (message, code) = switch (error) {
    AppException(:final message, :final code) => (message, code),
    Failure(:final message, :final code) => (message, code),
    // Algunos notifiers publican solo el texto del fallo, o lo envuelven en un
    // `Exception`.
    String() || Exception() => (error.toString(), null),
    _ => (null, null),
  };
  if (message == null || message.isEmpty || code != null) return false;
  return _connectivityMessageKeys.any((key) => message.contains(key.tr()));
}

const _connectivityMessageKeys = [
  'errors.connection_error',
  'errors.connection_timeout',
  'errors.no_internet',
  'common.error_network',
];
