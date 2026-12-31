import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/usecase.dart';
import '../repositories/members_repository.dart';

class ReturnConsentParams extends Equatable {
  const ReturnConsentParams({required this.assignmentId, required this.reason});

  final String assignmentId;

  /// Lo que el tutor debe corregir (5 a 500 caracteres).
  final String reason;

  @override
  List<Object?> get props => [assignmentId, reason];
}

/// `POST .../return-consent`: la ficha no sirve y el tutor debe subir otra.
class ReturnConsent implements UseCase<Unit, ReturnConsentParams> {
  const ReturnConsent(this.repository);

  final MembersRepository repository;

  @override
  Future<Either<Failure, Unit>> call(ReturnConsentParams params) =>
      repository.returnConsent(
        assignmentId: params.assignmentId,
        reason: params.reason,
      );
}
