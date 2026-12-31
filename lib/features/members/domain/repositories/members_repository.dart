import 'package:dartz/dartz.dart';

import '../../../../core/consent/consent_evidence.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/usecases/cancellation_token.dart';
import '../entities/annual_continuation.dart';
import '../entities/assignable_role.dart';
import '../entities/claim_code.dart';
import '../entities/club_member.dart';
import '../entities/consent_verification_result.dart';
import '../entities/create_minor.dart';
import '../entities/join_request.dart';
import '../entities/role_candidate.dart';

/// Interfaz del repositorio de miembros
abstract class MembersRepository {
  /// Obtiene la lista de miembros de una sección del club
  Future<Either<Failure, List<ClubMember>>> getClubMembers({
    required int clubId,
    required int sectionId,
    RequestCancelToken? cancelToken,
  });

  /// Obtiene el detalle de un miembro específico del club
  Future<Either<Failure, ClubMember>> getMemberDetail(String userId,
      {RequestCancelToken? cancelToken});

  /// Obtiene la lista de solicitudes de ingreso al club
  Future<Either<Failure, List<JoinRequest>>> getJoinRequests({
    required int clubId,
    required int sectionId,
    RequestCancelToken? cancelToken,
  });

  /// Aprueba una solicitud de ingreso
  Future<Either<Failure, JoinRequest>> approveJoinRequest(
    String assignmentId, {
    bool declaredAgeConfirmed = false,
  });

  /// Rechaza una solicitud de ingreso
  Future<Either<Failure, JoinRequest>> rejectJoinRequest(
    String assignmentId, {
    required String reason,
  });

  /// Asigna un rol de club a un miembro
  Future<Either<Failure, bool>> assignClubRole({
    required int clubId,
    required int sectionId,
    required String userId,
    required String role,
  });

  /// Roles de club con su elegibilidad para un usuario en la sección
  Future<Either<Failure, AssignableRolesResult>> getAssignableRoles({
    required int clubId,
    required int sectionId,
    required String userId,
  });

  /// Remueve un rol de club de un miembro
  Future<Either<Failure, bool>> removeClubRole(String assignmentId);

  /// No inscritos del año vigente para la sección destino.
  Future<Either<Failure, List<AnnualContinuation>>> getAnnualContinuations(
      int sectionId);

  /// Inscribe no inscritos. Resultados por usuario.
  Future<Either<Failure, ContinuationBatchResult>> submitAnnualContinuations({
    required int sectionId,
    required List<String> userIds,
  });

  /// Sube la ficha de consentimiento firmada de un menor (director). No verifica.
  Future<Either<Failure, ConsentEvidenceReceipt>> uploadConsentEvidence({
    required String assignmentId,
    required ConsentEvidenceLocalFile file,
  });

  /// Ficha vigente con URL firmada (15 min).
  Future<Either<Failure, ConsentEvidenceAccess>> getConsentEvidence(
      String assignmentId);

  /// Verifica el consentimiento (y opcionalmente aprueba la solicitud).
  Future<Either<Failure, ConsentVerificationResult>> verifyConsent({
    required String assignmentId,
    required bool approve,
  });

  /// Devuelve la ficha al tutor con un motivo: la ficha deja de estar vigente y
  /// el tutor recibe el aviso para subir otra.
  Future<Either<Failure, Unit>> returnConsent({
    required String assignmentId,
    required String reason,
  });

  /// Un director registra a un menor sin cuenta bajo custodia del club (solicitud
  /// pendiente, consentimiento pendiente). Conserva el `code` de negocio.
  Future<Either<Failure, CreatedMinor>> createMinor(CreateMinorInput input);

  /// Código de 7 días para que la familia reclame a un menor bajo custodia.
  Future<Either<Failure, IssuedClaimCode>> issueClaimCode({
    required int clubSectionId,
    required String dependentUserId,
  });

  /// Guías Mayores del club con cupos y elegibilidad para un cargo en la sección.
  Future<Either<Failure, RoleCandidatesPage>> getRoleCandidates({
    required int clubId,
    required int sectionId,
    String search = '',
    RoleCandidatesFilter filter = RoleCandidatesFilter.available,
    int page = 1,
    int limit = 20,
    RequestCancelToken? cancelToken,
  });

  /// Detalle de un candidato a un cargo.
  Future<Either<Failure, RoleCandidateDetail>> getRoleCandidateDetail({
    required int clubId,
    required int sectionId,
    required String userId,
    RequestCancelToken? cancelToken,
  });
}
