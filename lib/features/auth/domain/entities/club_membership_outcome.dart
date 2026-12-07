import 'package:equatable/equatable.dart';

/// Cómo terminó la última solicitud de ingreso a un club cuando ya no sigue
/// viva (`/auth/me.last_club_membership_outcome`).
enum ClubMembershipOutcomeStatus { rejected, expired }

/// La última solicitud de ingreso terminó rechazada o vencida y no hay otra
/// más nueva. El servidor reabre la selección de club en ese caso, así que la
/// app lo muestra en el paso 3 («Encuentra tu club»).
///
/// Solo para mostrar: no da permisos. Se deriva en cada carga y nunca se
/// cachea. Ausente (servidor anterior) o `null` = nada que avisar.
class ClubMembershipOutcome extends Equatable {
  final ClubMembershipOutcomeStatus status;
  final String? clubName;
  final String? clubTypeName;

  /// Motivo que escribió la directiva; solo en un rechazo.
  final String? reason;
  final DateTime? decidedAt;

  const ClubMembershipOutcome({
    required this.status,
    this.clubName,
    this.clubTypeName,
    this.reason,
    this.decidedAt,
  });

  @override
  List<Object?> get props => [
        status,
        clubName,
        clubTypeName,
        reason,
        decidedAt,
      ];
}
