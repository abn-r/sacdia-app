import 'package:flutter_riverpod/legacy.dart';

/// Avisos de una sola vez que la pantalla de login muestra tras perder la
/// sesión por una causa que la persona debe entender.
enum LoginNotice {
  /// 401 `AUTH_SUPERVISED_ACCESS_REVOKED`: el tutor desactivó, restableció o
  /// cambió el acceso del menor (FP3-32).
  supervisedAccessRevoked,

  /// La persona cambió su contraseña: el servidor revocó todas las sesiones y
  /// la app cerró la local a propósito (R1-18).
  passwordChanged,
}

/// Aviso pendiente para el login. Vive en memoria; lo escribe el cierre de
/// sesión por acceso revocado y lo limpia el login al empezar un intento o la
/// propia vista al descartarlo. No es estado de perfil: se escribe JUSTO al
/// cerrar la sesión y debe sobrevivir a la purga de perfil.
final loginNoticeProvider = StateProvider<LoginNotice?>((ref) => null);

/// Correo o usuario que la persona escribió en el último intento de login.
///
/// Mientras el login corre el router manda a `/splash` y la pantalla de login
/// se desmonta; al volver con un error sus campos nacerían vacíos. Se guarda
/// SOLO en memoria (nunca la contraseña) y se limpia en cuanto el login termina
/// bien. La pantalla lo usa para rellenar el campo.
final lastLoginIdentifierProvider = StateProvider<String>((ref) => '');

/// `true` mientras el login espera el código de verificación en dos pasos: el
/// servidor ya creó la sesión (token restringido, `mfa_pending`) pero
/// `/auth/me` responde `GUARD_MFA_REQUIRED` hasta `POST /auth/mfa/verify`. No
/// hay usuario cargado; el router lleva a [RouteNames.mfaChallenge]. Solo en
/// memoria y sin datos de la persona: lo escribe `AuthNotifier` y se baja al
/// verificar, al cancelar y al cerrar sesión.
final mfaChallengeProvider = StateProvider<bool>((ref) => false);
