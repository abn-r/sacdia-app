import '../../features/auth/domain/entities/user_entity.dart';
import '../../features/auth/domain/utils/authorization_utils.dart';
import 'judge_route_access.dart';
import 'pastor_route_access.dart';
import 'route_names.dart';
import 'supervision_route_access.dart';

/// Rutas que puede abrir un coordinador sin club (ver `isCoordinatorWithoutClub`).
///
/// Su inicio es `/home/dashboard`, que dibuja el panel de coordinación
/// (`CoordinatorHubView`). Además del panel y de sus submódulos (clubes
/// asignados, revisión de evidencias, fichas de consentimiento, tiempo de
/// respuesta SLA y reportes de club), puede abrir su perfil, la bandeja de
/// notificaciones y «Mi familia» (se llega desde el perfil, si además es
/// tutor). Quedan fuera las pestañas y pantallas de un miembro de club:
/// honores, clases, clubes propios, miembros, actividades de club, investiduras
/// propias, etc. Editar el perfil, los ajustes y cerrar sesión se abren con
/// `Navigator.push` desde el perfil, así que no pasan por el router.
const Set<String> _coordinatorExactPaths = {
  RouteNames.homeDashboard,
  RouteNames.homeProfile,
  RouteNames.homeMedicalInfo,
  RouteNames.notificationsInbox,
  // Destino del guard de rutas por catálogo: ningún modo la rebota.
  RouteNames.accessDenied,
  // Panel de coordinación y sus pantallas, una a una: no hay prefijo
  // `/coordinator/...` abierto, así una ruta retirada (actividades, perfil de
  // coordinador, aprobaciones de camporee) no se cuela por él.
  RouteNames.coordinator,
  RouteNames.coordinatorClubs,
  RouteNames.coordinatorSla,
  RouteNames.coordinatorReports,
  RouteNames.coordinatorEvidenceReview,
  RouteNames.coordinatorConsentReview,
  // Cola de constancias de servicio (el panel la ofrece con la capacidad
  // `service_credentials.review`; el detalle cuelga del prefijo de abajo).
  RouteNames.serviceCredentialsReview,
  // Cola de inscripciones de club: la misma pantalla de supervisión, que el
  // coordinador valida en sus secciones (`club_enrollments.validate`).
  RouteNames.supervisionEnrollments,
};

/// Subárboles completos: el detalle de evidencia
/// (`/coordinator/evidence-review/:type/:id`), Mi familia (`/family/...`) y el
/// detalle de una constancia por revisar.
const List<String> _coordinatorPrefixes = [
  RouteNames.coordinatorEvidenceReview,
  RouteNames.family,
  RouteNames.serviceCredentialsReview,
];

/// ¿Puede el coordinador sin club abrir [path]? (ruta ya resuelta, sin query).
bool isCoordinatorAllowedPath(String path) {
  final normalized = path.length > 1 && path.endsWith('/')
      ? path.substring(0, path.length - 1)
      : path;
  if (_coordinatorExactPaths.contains(normalized)) return true;
  if (isCamporeeJudgePath(normalized)) return true;
  return _coordinatorPrefixes.any(
    (prefix) => normalized == prefix || normalized.startsWith('$prefix/'),
  );
}

/// Destino al que se manda a [user] si [path] está fuera de su alcance sin
/// club, o `null` si puede abrirla (o si no es un usuario sin club).
///
/// Un coordinador sin club vuelve a su inicio (el panel de coordinación). Si
/// además autoriza investiduras (`investiture.authorize_requests`: pastor,
/// director-lf, assistant-lf), conserva también las rutas de «Autorizaciones»
/// (se llega por notificación o enlace; su inicio es la coordinación). Un
/// pastor sin club que no coordina vuelve a su inicio (`/home/dashboard`, que
/// dibuja el listado de autorizaciones dentro de las pestañas).
///
/// Un supervisor territorial sin club (`supervision.app_view`) manda sobre los
/// dos: su inicio es el hub de supervisión (`/home/dashboard`). Si además tiene
/// `coordination.hub_view` conserva también las rutas del panel de coordinación
/// (lista combinada), y las de autorizaciones si autoriza investiduras.
String? clubLessRouteRedirect(UserEntity? user, String path) {
  if (isSupervisorWithoutClub(user)) {
    if (isSupervisionAllowedPath(path)) return null;
    if (hasCapability(user, 'coordination.hub_view') &&
        isCoordinatorAllowedPath(path)) {
      return null;
    }
    if (hasCapability(user, 'investiture.authorize_requests') &&
        isPastorAllowedPath(path)) {
      return null;
    }
    return RouteNames.homeDashboard;
  }
  if (isCoordinatorWithoutClub(user)) {
    if (isCoordinatorAllowedPath(path)) return null;
    if (hasCapability(user, 'investiture.authorize_requests') &&
        isPastorAllowedPath(path)) {
      return null;
    }
    return RouteNames.homeDashboard;
  }
  // Home, not `/investiture/authorize`: that route sits outside the tab
  // shell, so a redirect there left the pastor with no tabs and no way back.
  if (isPastorWithoutClub(user) && !isPastorAllowedPath(path)) {
    return RouteNames.homeDashboard;
  }
  return null;
}
