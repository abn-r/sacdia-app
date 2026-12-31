import '../config/route_names.dart';
import '../../features/auth/domain/entities/user_entity.dart';

/// `data.type` del push que avisa de la fecha límite de los seguros de una
/// sección. Trae `club_section_id`, `year` y `moment` (`d30`, `d7`, `d0` o
/// `after`), pero NO una ruta: el destino lo decide la app.
const String insuranceDeadlineReminderPushType = 'insurance_deadline_reminder';

/// Prefijo del `source` de la misma notificación en la bandeja; le sigue el
/// momento (`insurance:deadline_reminder:d30`, `:d7`, `:d0` o `:after`).
const String insuranceDeadlineReminderSourcePrefix =
    'insurance:deadline_reminder';

/// Momentos del aviso que el backend puede enviar.
const Set<String> _insuranceReminderMoments = {'d30', 'd7', 'd0', 'after'};

/// ¿El push es el recordatorio de la fecha límite de seguros?
bool isInsuranceDeadlineReminderPushType(String? type) =>
    type?.trim() == insuranceDeadlineReminderPushType;

/// ¿La notificación de la bandeja es el recordatorio de la fecha límite de
/// seguros, en cualquiera de sus cuatro momentos?
bool isInsuranceDeadlineReminderSource(String? source) {
  final normalized = source?.trim().toLowerCase();
  if (normalized == null) return false;
  const prefix = '$insuranceDeadlineReminderSourcePrefix:';
  if (!normalized.startsWith(prefix)) return false;
  return _insuranceReminderMoments
      .contains(normalized.substring(prefix.length));
}

/// Destino del recordatorio: Seguros de la sección activa del usuario.
///
/// Los seguros son asunto del personal del club: sin sesión, con cuenta
/// limitada (adolescente, restringida o sin edad) o mientras se actúa por un
/// menor no hay destino (el aviso solo informa). Un teléfono vinculado nunca
/// llega aquí: lo resuelve `deviceRouteForPush`.
String? insuranceReminderRouteFor(UserEntity? user, {required bool acting}) {
  if (user == null || acting || user.isLimitedAccount) return null;
  return RouteNames.homeInsurance;
}
