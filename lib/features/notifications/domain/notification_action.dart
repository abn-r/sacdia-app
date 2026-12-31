import '../../../core/config/route_names.dart';

/// Acción de navegación que ofrece el detalle de una notificación.
class NotificationAction {
  /// Clave de traducción del texto del botón.
  final String labelKey;

  /// Ruta de destino (debe existir en el router).
  final String route;

  const NotificationAction({required this.labelKey, required this.route});
}

const Set<String> _guardianSources = {
  'family:security',
  'family:evidence_uploaded',
  'family:consent_returned',
  'family:consent_verified',
  'family:age_nudge',
  'family:majority:notice',
};

/// Resuelve la acción de una notificación del historial a partir de su
/// `source`.
///
/// El historial (`notification_logs`) no guarda el payload de datos del push
/// (`route`, mes, año), así que la acción se deduce del origen.
NotificationAction? notificationActionFor(String? source) {
  final normalized = source?.trim().toLowerCase() ?? '';

  // Recordatorios del informe mensual (`monthly_reports:reminder`): todos se
  // resuelven en la pantalla Reportes, igual que el `route` del push.
  if (normalized.startsWith('monthly_reports:')) {
    return const NotificationAction(
      labelKey: 'notifications.inbox.detail_open_reports',
      route: RouteNames.homeReports,
    );
  }

  // The review result of an honor: its screen says what to correct.
  if (isHonorReviewedSource(normalized)) {
    return const NotificationAction(
      labelKey: 'notifications.inbox.detail_open_honors',
      route: RouteNames.homeHonors,
    );
  }

  // The answer to a club change: its screen keeps the state and the reason.
  if (normalized == 'requests:transfer_approved' ||
      normalized == 'requests:transfer_rejected') {
    return const NotificationAction(
      labelKey: 'notifications.inbox.detail_open_transfer',
      route: RouteNames.transferRequests,
    );
  }

  // Avisos al tutor sobre un menor: se resuelven en Mi familia. La bandeja no
  // guarda de qué menor es el aviso.
  if (_guardianSources.contains(normalized)) {
    return const NotificationAction(
      labelKey: 'notifications.inbox.detail_open_family',
      route: RouteNames.family,
    );
  }

  return null;
}

/// Whether the notification tells the member how a reviewer decided one of
/// their honors (`validation:honor_approved`, `validation:honor_rejected`).
bool isHonorReviewedSource(String? source) {
  final normalized = source?.trim().toLowerCase();
  return normalized == 'validation:honor_approved' ||
      normalized == 'validation:honor_rejected';
}
