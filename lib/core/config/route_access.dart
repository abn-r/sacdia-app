import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import 'device_route_policy.dart';

/// Qué puede abrir la sesión actual. Las pantallas de los adultos las usa
/// también el teléfono vinculado de un menor (una sola app); lo que cambia es
/// qué enlaces y acciones muestran. Se pregunta aquí, no con `isLinkedDevice`
/// suelto: la respuesta sale de la misma lista blanca que aplica el router
/// (`device_route_policy.dart`), así un enlace oculto y una ruta rebotada
/// nunca se desincronizan.
class RouteAccess {
  const RouteAccess({this.isLinkedDevice = false});

  final bool isLinkedDevice;

  /// ¿Puede esta sesión abrir [path] (con o sin query)? Solo el teléfono
  /// vinculado tiene límites; el resto lo decide el guard del router.
  bool canOpen(String path) => !isLinkedDevice || isAllowedForDevice(path);

  /// ¿Puede inscribirse en una clase? El teléfono no tiene `classes:write`.
  bool get canEnrollClass => !isLinkedDevice;

  // Agenda: el teléfono solo tiene `agenda:read` (lista, serie y detalle). Los
  // permisos de rol (`activities:*`, capacidades) no lo cubren: el principal
  // del dispositivo no los puede ejercer aunque su rol los tenga.

  /// ¿Puede crear, editar, borrar (también imagen y series) y tomar asistencia?
  /// Faltan `activities:*` y `attendance:*`.
  bool get canManageActivities => !isLinkedDevice;

  /// ¿Puede decir «voy / no voy» a una actividad virtual? Falta `member:write`
  /// (y leer su respuesta pide `member:read`).
  bool get canRsvp => !isLinkedDevice;

  /// ¿Ve quién asistió? Falta `member:read` y el servidor quita las listas de
  /// asistentes del payload del teléfono.
  bool get canSeeAttendees => !isLinkedDevice;

  /// ¿Puede cambiar de club o sección desde el inicio? El teléfono no: tiene el
  /// club de su sesión y falta el permiso de cambiar el contexto
  /// (`PATCH /auth/me/context` responde 403).
  bool get canSwitchClubContext => !isLinkedDevice;

  // Perfil y Ajustes: el teléfono tiene `self:read`, `honors:write` (solo del
  // propio menor), `achievements:read`, `certificates:import` y
  // `credential:read`. Todo lo que escribe el perfil y la cuenta responde 403
  // `PRINCIPAL_SCOPE_DENIED`.

  /// ¿Puede editar su perfil (datos, foto)? `PATCH /users/:id` está negado.
  bool get canEditProfile => !isLinkedDevice;

  /// ¿Puede ver o editar su ficha médica? Alergias, enfermedades, medicinas y
  /// contactos de emergencia están negados.
  bool get canSeeMedicalInfo => !isLinkedDevice;

  /// ¿Puede proponer (o retirar) un instructor de una especialidad aprobada?
  /// `POST`/`DELETE /users/:id/honors/:honorId/instructor-proposal` piden
  /// `member:write`; el resto de las especialidades (inscribirse, avance,
  /// evidencias con `honors:write`, enviar a revisión con `evidence:submit`)
  /// funciona igual que para un adulto.
  bool get canProposeInstructor => !isLinkedDevice;

  /// ¿Puede abrir la configuración de notificaciones? Las preferencias
  /// (`/users/me/notification-preferences`) piden `self:preferences`.
  bool get canManageNotificationPreferences => !isLinkedDevice;

  /// ¿Tiene seguridad de cuenta (contraseña, sesiones, biométrico de acceso)?
  /// El teléfono no tiene contraseña ni credenciales que guardar.
  bool get hasAccountSecurity => !isLinkedDevice;

  /// ¿Puede abrir «Mis datos», pedir un cambio de club o escanear asistencia
  /// (exportar y borrar cuenta, `POST /transfers`, `POST /qr/validate`)? Todo
  /// eso está negado al teléfono.
  bool get canUseAccountTools => !isLinkedDevice;

  /// ¿Puede enviar un reporte de problema? `POST /support/reports` no tiene
  /// alcance para el teléfono (la ayuda y el correo siguen disponibles).
  bool get canReportProblem => !isLinkedDevice;

  @override
  bool operator ==(Object other) =>
      other is RouteAccess && other.isLinkedDevice == isLinkedDevice;

  @override
  int get hashCode => isLinkedDevice.hashCode;
}

final routeAccessProvider = Provider.autoDispose<RouteAccess>((ref) {
  final isLinkedDevice = ref.watch(
    authNotifierProvider.select((v) => v.value?.isLinkedDevice ?? false),
  );
  return RouteAccess(isLinkedDevice: isLinkedDevice);
});
