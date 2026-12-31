import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../entities/mfa.dart';
import '../repositories/auth_repository.dart';

/// Parámetros para [VerifyMfa]. El código nunca se registra.
class VerifyMfaParams extends Equatable {
  final String code;

  const VerifyMfaParams({required this.code});

  @override
  List<Object?> get props => [code];
}

/// Completa el segundo paso del login (`POST /auth/mfa/verify`). Tras
/// [MfaVerifyResult.verified] el llamador relee `/auth/me` con el token nuevo.
class VerifyMfa implements UseCase<MfaVerifyResult, VerifyMfaParams> {
  final AuthRepository repository;

  VerifyMfa(this.repository);

  @override
  Future<Either<Failure, MfaVerifyResult>> call(VerifyMfaParams params) {
    return repository.verifyMfa(params.code);
  }
}
