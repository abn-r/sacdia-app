import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_logger.dart';
import 'secure_storage.dart';

/// Marca de instalación en `SharedPreferences` (R1-01).
///
/// En iOS el Keychain SOBREVIVE a desinstalar la app, pero `SharedPreferences`
/// (UserDefaults) no. Sin esta marca, una reinstalación restauraba la sesión
/// con los tokens que quedaron en el Keychain.
///
/// - Es de DISPOSITIVO, no de cuenta: cerrar sesión, expirar la sesión o borrar
///   la cuenta NUNCA la tocan (todos borran llaves concretas, no hacen
///   `prefs.clear()`).
/// - No guarda nada sobre nadie.
const String kAppInstallMarkerKey = 'app_install_marker';

/// Si esta instalación es nueva, borra TODO el almacenamiento seguro (tokens,
/// modo de sesión, cachés del usuario) y deja la marca.
///
/// Debe ejecutarse al principio de `main()`, antes de cualquier lectura de
/// tokens o del modo de sesión. Devuelve `true` si limpió.
///
/// Una instalación es "nueva" cuando falta la marca Y `SharedPreferences` está
/// vacío (la desinstalación lo vació). Una app que ya estaba instalada antes de
/// que existiera la marca tiene otras llaves: solo recibe la marca y conserva su
/// sesión (si no, cada actualización cerraría la sesión de todos).
///
/// Si el borrado falla no se escribe la marca, para reintentar en el siguiente
/// arranque; el error nunca rompe el arranque.
Future<bool> ensureFreshInstallCleanup({
  required SharedPreferences prefs,
  required SecureStorage secureStorage,
}) async {
  if (prefs.getBool(kAppInstallMarkerKey) ?? false) return false;

  var cleaned = false;
  if (prefs.getKeys().isEmpty) {
    try {
      await secureStorage.deleteAll();
      cleaned = true;
    } catch (e) {
      AppLogger.w(
        'No se pudo limpiar el almacenamiento seguro en la primera ejecución',
        tag: 'InstallMarker',
        error: e,
      );
      return false;
    }
  }
  await prefs.setBool(kAppInstallMarkerKey, true);
  return cleaned;
}
