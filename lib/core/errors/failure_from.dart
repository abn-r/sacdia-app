import 'exceptions.dart';
import 'failures.dart';

/// The [Failure] of a repository call that threw [error].
///
/// Keeps what the screen needs to explain it: the business `errorCode` of the
/// server and whether there was no connection. Pair it with
/// `businessErrorFrom` in the data source.
Failure failureFrom(Object error) => switch (error) {
      ConnectionException(:final message) =>
        ConnectionFailure(message: message),
      AuthException(:final message, :final code, :final errorCode) =>
        AuthFailure(message: message, code: code, errorCode: errorCode),
      NotFoundException(:final message, :final code) =>
        NotFoundFailure(message: message, code: code),
      AppException(:final message, :final code, :final errorCode) =>
        ServerFailure(message: message, code: code, errorCode: errorCode),
      _ => UnexpectedFailure(message: error.toString()),
    };
