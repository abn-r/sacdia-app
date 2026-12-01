import 'route_names.dart';

/// Rutas de los ADULTOS que el teléfono vinculado de un menor puede abrir
/// (FP3-52). SACDIA es una sola app: el teléfono vive en la misma cáscara, con
/// las mismas pestañas y pantallas que un adulto; solo cambian las compuertas.
/// LISTA BLANCA estricta: todo lo demás vuelve al inicio (`/home/dashboard`),
/// también los enlaces profundos y los push.
///
/// Permitido: las pestañas Inicio, Clases, Actividades y Perfil, la bandeja de
/// avisos, `/class/:id` (y su módulo), `/activity/:id`, el catálogo de
/// especialidades y sus pantallas (`/honor/...`), los logros, la carga por
/// certificado (`/certificate-import...`), `/access-denied`, y las dos
/// pantallas de bloqueo propias del teléfono (términos pendientes y registro
/// incompleto). Ajustes y la credencial se abren con `Navigator.push` desde el
/// perfil, no son rutas. NO se abre: Coordinación ni Supervisión, Mi familia,
/// certificaciones, especialidades maestras, miembros, unidades, finanzas,
/// «Clases por club» (catálogo), investidura, perfil médico, constancias,
/// exportación ni borrado de cuenta.
///
/// El servidor es la autoridad (alcances `self:read`, `honors:write`,
/// `evidence:*`, `achievements:read`, `certificates:import`, `push:register`,
/// `agenda:read`, `credential:read`); esto solo evita pantallas que acabarían
/// en 403.
const Set<String> _deviceAllowedExact = {
  RouteNames.homeDashboard,
  RouteNames.homeClasses,
  RouteNames.homeActivities,
  RouteNames.homeProfile,
  RouteNames.notificationsInbox,
  // Especialidades (`honors:write` del propio menor y catálogo público), logros
  // (`achievements:read`) y carga por certificado (`certificates:import`).
  RouteNames.homeHonors,
  RouteNames.homeAchievements,
  RouteNames.certificateImportUpload,
  // Destino del guard de rutas por catálogo: ningún modo la rebota.
  RouteNames.accessDenied,
};

/// Las pantallas de detalle de los adultos que el teléfono comparte:
/// `/class/:id`, `/class/:id/module/:id` (la clase propia; el servidor decide
/// el resto) y `/activity/:id` (el detalle de la agenda; el servidor quita las
/// listas de asistentes).
final List<RegExp> _deviceAllowedPatterns = [
  RegExp(r'^/class/\d+$'),
  RegExp(r'^/class/\d+/module/\d+$'),
  RegExp(r'^/activity/\d+$'),
  // Especialidad: detalle, evidencia, celebración y requisitos.
  RegExp(r'^/honor/\d+$'),
  RegExp(r'^/honor/\d+/(evidence|completion|requirements)/\d+$'),
  // Carga por certificado: revisión, estado y comprobante de un lote.
  RegExp(r'^/certificate-import/[\w-]+/(review|status)$'),
  RegExp(r'^/certificate-import/[\w-]+/proof/[\w-]+$'),
];

String _normalize(String path) {
  final queryAt = path.indexOf('?');
  final bare = queryAt < 0 ? path : path.substring(0, queryAt);
  return bare.length > 1 && bare.endsWith('/')
      ? bare.substring(0, bare.length - 1)
      : bare;
}

/// ¿Puede el teléfono vinculado abrir [path] (con sesión ya cargada y sin
/// pendientes)?
bool isAllowedForDevice(String path) {
  final normalized = _normalize(path);
  if (_deviceAllowedExact.contains(normalized)) return true;
  return _deviceAllowedPatterns.any((p) => p.hasMatch(normalized));
}

/// Destino de inicio del dispositivo según lo que le falte.
///
/// - Términos pendientes: el teléfono no puede aceptarlos (no tiene
///   `legal:accept`); su tutor lo hace actuando por el menor.
/// - Registro incompleto: el teléfono NUNCA entra al post-registro; muestra una
///   pantalla que pide al tutor terminarlo.
String deviceHomeFor({
  required bool legalPending,
  required bool needsRegistration,
}) {
  if (legalPending) return RouteNames.deviceLegalBlock;
  if (needsRegistration) return RouteNames.deviceRegistrationPending;
  return RouteNames.homeDashboard;
}

/// A dónde llevar al teléfono vinculado desde [path], o `null` si puede seguir.
///
/// Orden: términos pendientes > registro incompleto > lista blanca. Las
/// pantallas de bloqueo no son destino de nadie más: sin su causa vuelven al
/// inicio.
String? deviceRouteRedirect({
  required String path,
  required bool legalPending,
  required bool needsRegistration,
}) {
  final normalized = _normalize(path);
  if (legalPending) {
    return normalized == RouteNames.deviceLegalBlock
        ? null
        : RouteNames.deviceLegalBlock;
  }
  if (needsRegistration) {
    return normalized == RouteNames.deviceRegistrationPending
        ? null
        : RouteNames.deviceRegistrationPending;
  }
  if (normalized == RouteNames.deviceLegalBlock ||
      normalized == RouteNames.deviceRegistrationPending) {
    return RouteNames.homeDashboard;
  }
  return isAllowedForDevice(normalized) ? null : RouteNames.homeDashboard;
}
