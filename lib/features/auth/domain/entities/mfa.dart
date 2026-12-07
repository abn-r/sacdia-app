import '../../../../core/errors/failures.dart';

/// Código del servidor cuando la sesión aún no pasó la verificación en dos
/// pasos: el login con TOTP activo entrega un token restringido (aal1) y
/// `/auth/me` responde 403 con este código hasta `POST /auth/mfa/verify`.
const kMfaRequiredErrorCode = 'GUARD_MFA_REQUIRED';

/// Demasiados códigos incorrectos para la cuenta (429, bloqueo progresivo).
const kMfaLockedErrorCode = 'AUTH_MFA_LOCKED';

/// `true` si el fallo dice que falta el segundo paso (no es un error de la
/// sesión: los tokens se conservan para verificar el código).
bool isMfaRequiredFailure(Failure? failure) =>
    failure != null && failure.errorCode == kMfaRequiredErrorCode;

/// Resultado de enviar un código de verificación.
enum MfaVerifyResult {
  /// Código aceptado; el token completo ya quedó guardado.
  verified,

  /// Código incorrecto o vencido.
  invalidCode,
}
