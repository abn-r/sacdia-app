import '../../features/auth/domain/entities/user_entity.dart';

/// Destino de un recordatorio de sección (finanzas, seguros) y, si hace falta,
/// a qué asignación cambiar antes.
class SectionReminderDestination {
  const SectionReminderDestination(this.route, {this.switchToAssignmentId});

  final String route;

  /// Asignación de club que debe volverse la activa antes de navegar. `null` =
  /// se abre el contexto actual sin cambiar nada.
  final String? switchToAssignmentId;
}

/// Destino de un recordatorio de la sección [clubSectionId] (`club_section_id`
/// del push, `target_id` en la bandeja).
///
/// [routeFor] conserva la compuerta de cada recordatorio (sin sesión, cuenta
/// limitada o actuando por un menor no hay destino): si devuelve `null`, nunca
/// se cambia de sección.
///
/// - Sin sección, sin autorización o la misma que la del contexto activo: la
///   ruta de siempre sobre el contexto actual.
/// - Otra sección: se cambia a ella SOLO si el usuario tiene una asignación
///   activa en esa sección. El backend envía estos avisos únicamente a roles
///   que ven la pantalla, así que basta cualquier asignación activa ahí. Sin
///   asignación nunca se escala a una sección ajena.
SectionReminderDestination? sectionReminderDestinationFor(
  UserEntity? user, {
  required bool acting,
  required String? Function(UserEntity? user, {required bool acting}) routeFor,
  int? clubSectionId,
}) {
  final current = routeFor(user, acting: acting);
  if (current == null) return null;
  final currentDestination = SectionReminderDestination(current);

  final authorization = user?.authorization;
  if (clubSectionId == null || authorization == null) {
    return currentDestination;
  }
  if (authorization.activeGrant?.sectionId == clubSectionId) {
    return currentDestination;
  }

  for (final grant in authorization.clubAssignments) {
    final assignmentId = grant.assignmentId;
    if (assignmentId == null ||
        grant.sectionId != clubSectionId ||
        !grant.isActive) {
      continue;
    }
    return SectionReminderDestination(
      current,
      switchToAssignmentId: assignmentId,
    );
  }
  return currentDestination;
}

/// Resuelve la ruta del recordatorio y, si el aviso es de otra sección con
/// asignación activa del usuario, cambia primero el contexto con
/// [switchContext] (el mismo mecanismo del selector de sección). Si el cambio
/// falla o lanza, se cae al contexto actual. Devuelve `null` si no hay destino.
Future<String?> resolveSectionReminderRoute({
  required UserEntity? Function() readUser,
  required bool acting,
  required Future<bool> Function(String assignmentId) switchContext,
  required String? Function(UserEntity? user, {required bool acting}) routeFor,
  int? clubSectionId,
}) async {
  final destination = sectionReminderDestinationFor(
    readUser(),
    acting: acting,
    routeFor: routeFor,
    clubSectionId: clubSectionId,
  );
  if (destination == null) return null;

  final assignmentId = destination.switchToAssignmentId;
  if (assignmentId == null) return destination.route;

  var switched = false;
  try {
    switched = await switchContext(assignmentId);
  } catch (_) {
    switched = false;
  }
  if (switched) return destination.route;
  return routeFor(readUser(), acting: acting);
}
