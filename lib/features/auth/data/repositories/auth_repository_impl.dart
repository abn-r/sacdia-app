import 'package:easy_localization/easy_localization.dart';
import 'package:dartz/dartz.dart';

import '../../../../core/auth/social_credential.dart';
import '../../../../core/errors/exceptions.dart' as core_exceptions;
import '../../../../core/errors/failures.dart';
import '../../../../core/network/network_info.dart';
import '../../domain/entities/delete_account_reauth.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../../domain/entities/mfa.dart';

/// Implementación del repositorio de autenticación
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource remoteDataSource;
  final NetworkInfo networkInfo;

  AuthRepositoryImpl({
    required this.remoteDataSource,
    required this.networkInfo,
  });

  @override
  Stream<bool> get authStateChanges => remoteDataSource.authStateChanges;

  @override
  Future<Either<Failure, UserEntity?>> getCurrentUser() async {
    if (!await networkInfo.isConnected) {
      return Left(NetworkFailure(message: tr('errors.no_internet')));
    }

    try {
      final userModel = await remoteDataSource.getCurrentUser();
      return Right(userModel);
    } on core_exceptions.ConnectionException catch (e) {
      return Left(NetworkFailure(message: e.message, stackTrace: e.stackTrace));
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(
        message: e.message,
        code: e.code,
        errorCode: e.errorCode,
      ));
    } on core_exceptions.ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithIdentifier({
    required String identifier,
    required String password,
  }) async {
    try {
      final user = await remoteDataSource.signInWithIdentifier(
        identifier: identifier,
        password: password,
      );
      return Right(user);
    } on core_exceptions.ConnectionException catch (e) {
      return Left(NetworkFailure(message: e.message, stackTrace: e.stackTrace));
    } on core_exceptions.AuthException catch (e) {
      // Se conserva el `code` de negocio y el Retry-After: la pantalla de login
      // distingue bloqueo, acceso desactivado y cuenta congelada por ellos.
      return Left(AuthFailure(
        message: e.message,
        code: e.code,
        errorCode: e.errorCode,
        retryAfterSeconds: e.retryAfterSeconds,
      ));
    } on core_exceptions.ServerException catch (e) {
      return Left(ServerFailure(
        message: e.message,
        code: e.code,
        errorCode: e.errorCode,
      ));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String name,
    required String paternalSurname,
    required String maternalSurname,
    required String acceptedTermsVersion,
    required String acceptedPrivacyVersion,
    String? birthday,
  }) async {
    try {
      final user = await remoteDataSource.signUpWithEmailAndPassword(
        email: email,
        password: password,
        name: name,
        paternalSurname: paternalSurname,
        maternalSurname: maternalSurname,
        acceptedTermsVersion: acceptedTermsVersion,
        acceptedPrivacyVersion: acceptedPrivacyVersion,
        birthday: birthday,
      );
      return Right(user);
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(
        message: e.message,
        code: e.code,
        errorCode: e.errorCode,
      ));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    // Logout is fail-safe: always clear local session regardless of network
    // state or server response. We still attempt the API call when online,
    // but a network error must never block the user from logging out.
    try {
      await remoteDataSource.signOut();
    } catch (_) {
      // Swallow any exception — local state is already cleared inside signOut.
    }
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> resetPassword(String email) async {
    try {
      await remoteDataSource.resetPassword(email);
      return const Right(null);
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updatePassword(
      String currentPassword, String newPassword) async {
    try {
      await remoteDataSource.updatePassword(currentPassword, newPassword);
      return const Right(null);
    } on core_exceptions.AuthException catch (e) {
      return Left(
        AuthFailure(message: e.message, code: e.code, errorCode: e.errorCode),
      );
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithGoogle() async {
    try {
      final user = await remoteDataSource.signInWithGoogle();
      return Right(user);
    } on core_exceptions.SocialSignInCancelledException {
      return Left(SocialSignInCancelledFailure());
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithApple() async {
    try {
      final user = await remoteDataSource.signInWithApple();
      return Right(user);
    } on core_exceptions.SocialSignInCancelledException {
      return Left(SocialSignInCancelledFailure());
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<bool> hasLocalToken() async {
    return remoteDataSource.hasLocalToken();
  }

  @override
  Future<Either<Failure, void>> switchContext(String assignmentId) async {
    try {
      await remoteDataSource.switchContext(assignmentId);
      return const Right(null);
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, MfaVerifyResult>> verifyMfa(String code) async {
    try {
      return Right(await remoteDataSource.verifyMfa(code));
    } on core_exceptions.ConnectionException catch (e) {
      return Left(NetworkFailure(message: e.message, stackTrace: e.stackTrace));
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(
        message: e.message,
        code: e.code,
        errorCode: e.errorCode,
        retryAfterSeconds: e.retryAfterSeconds,
      ));
    } on core_exceptions.ServerException catch (e) {
      return Left(ServerFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, bool>> getCompletionStatus() async {
    try {
      final status = await remoteDataSource.getCompletionStatus();
      return Right(status);
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> deleteAccount(
      DeleteAccountReauth reauth) async {
    try {
      await remoteDataSource.deleteAccount(reauth);
      return const Right(null);
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(
        message: e.message,
        code: e.code,
        errorCode: e.errorCode,
      ));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<SocialProvider>>> getConnectedProviders() async {
    try {
      return Right(await remoteDataSource.getConnectedProviders());
    } on core_exceptions.AuthException catch (e) {
      return Left(AuthFailure(message: e.message, code: e.code));
    } catch (e) {
      return Left(ServerFailure(message: e.toString()));
    }
  }
}
