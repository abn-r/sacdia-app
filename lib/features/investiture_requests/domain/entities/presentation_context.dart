import 'package:equatable/equatable.dart';

import 'investiture_request.dart';

/// Ventana del Campo para presentar o agregar personas.
class WindowState extends Equatable {
  const WindowState({
    this.startDate,
    this.endDate,
    required this.openToday,
    this.timeZoneInvalid = false,
  });

  /// Fechas civiles (sin zona). Pueden ser nulas si el Campo no configuró la ventana.
  final DateTime? startDate;
  final DateTime? endDate;
  final bool openToday;

  /// La zona horaria guardada del Campo no es válida: `openToday` es falso.
  final bool timeZoneInvalid;

  @override
  List<Object?> get props => [startDate, endDate, openToday, timeZoneInvalid];
}

/// Último rechazo de una persona en el año, por el autorizador o el sistema.
class LastRejection extends Equatable {
  const LastRejection({this.reason, this.rejectedAt});

  final String? reason;
  final DateTime? rejectedAt;

  @override
  List<Object?> get props => [reason, rejectedAt];
}

/// Persona de la sección que la directiva puede (o no) presentar.
class PresentationCandidate extends Equatable {
  const PresentationCandidate({
    required this.enrollmentId,
    required this.userId,
    this.userName,
    required this.classId,
    this.className,
    required this.overallProgress,
    required this.eligible,
    this.blockedCode,
    this.pendingPersonId,
    this.missingRequirementsCount,
    this.lastRejection,
  });

  final int enrollmentId;
  final String userId;
  final String? userName;
  final int classId;
  final String? className;
  final num overallProgress;
  final bool eligible;

  /// Código de error del backend que explica por qué no puede presentarse.
  final String? blockedCode;

  /// Presente cuando la persona ya está PENDING en la solicitud abierta.
  final String? pendingPersonId;

  /// Requisitos que faltan; `null` si la persona ya es elegible.
  final int? missingRequirementsCount;

  /// Presente si ya la rechazaron este año y puede volver a presentarse.
  final LastRejection? lastRejection;

  @override
  List<Object?> get props => [
        enrollmentId,
        userId,
        userName,
        classId,
        className,
        overallProgress,
        eligible,
        blockedCode,
        pendingPersonId,
        missingRequirementsCount,
        lastRejection,
      ];
}

/// Contexto para presentar personas a investidura en una sección y año.
class PresentationContext extends Equatable {
  const PresentationContext({
    required this.clubSectionId,
    required this.ecclesiasticalYearId,
    required this.window,
    required this.yearOpen,
    this.openRequestId,
    this.authorizers = const [],
    required this.candidates,
  });

  final int clubSectionId;
  final int ecclesiasticalYearId;
  final WindowState window;
  final bool yearOpen;
  final String? openRequestId;

  /// Quienes revisarán la solicitud (pastores del distrito); puede ser vacío.
  final List<InvestitureActor> authorizers;
  final List<PresentationCandidate> candidates;

  @override
  List<Object?> get props => [
        clubSectionId,
        ecclesiasticalYearId,
        window,
        yearOpen,
        openRequestId,
        authorizers,
        candidates,
      ];
}
