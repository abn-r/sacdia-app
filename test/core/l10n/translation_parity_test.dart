import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _locales = ['es', 'en', 'fr', 'pt-BR'];

/// Llaves que ya faltaban en fr y pt-BR antes de Mi familia. No se añaden más:
/// cualquier llave nueva que falte en un idioma rompe el test.
const _knownGaps = {
  'camporees.detail.resources',
  'dashboard.quick_access.materials',
};

Map<String, String> _flatten(Map<String, dynamic> map, [String prefix = '']) {
  final out = <String, String>{};
  map.forEach((key, value) {
    final path = prefix.isEmpty ? key : '$prefix.$key';
    if (value is Map<String, dynamic>) {
      out.addAll(_flatten(value, path));
    } else {
      out[path] = value.toString();
    }
  });
  return out;
}

Map<String, String> _load(String locale) {
  final raw = File('assets/translations/$locale.json').readAsStringSync();
  return _flatten(jsonDecode(raw) as Map<String, dynamic>);
}

/// Códigos de error nuevos de Phase 2 (2a) que la app debe traducir (FP-68).
const _phase2ErrorCodes = [
  'USER_BIRTHDAY_REQUIRED',
  'GUARDIANSHIP_NOT_FOUND',
  'GUARDIANSHIP_DEPENDENT_AGE_OUT_OF_RANGE',
  'GUARDIANSHIP_GUARDIAN_NOT_ADULT',
  'GUARDIANSHIP_GUARDIAN_BIRTHDAY_REQUIRED',
  'GUARDIANSHIP_DEPENDENT_LIMIT_REACHED',
  'GUARDIANSHIP_GUARDIAN_LIMIT_REACHED',
  'GUARDIANSHIP_LINK_CODE_INVALID',
  'GUARDIANSHIP_LINK_CODE_LOCKED',
  'GUARDIANSHIP_LINK_CODE_SELF_REDEEM',
  'GUARDIANSHIP_ALREADY_GUARDIAN',
  'GUARDIANSHIP_REVOKE_FORBIDDEN',
  'GUARDIANSHIP_RELATIONSHIP_TYPE_INVALID',
  'ACTING_FOR_HEADER_INVALID',
  'ACTING_FOR_FORBIDDEN',
  'ACTING_FOR_SCOPE_DENIED',
  'AUTH_DELETE_DEPENDENTS_ACK_REQUIRED',
  'AUTH_REGISTRATION_AGE_BELOW_MINIMUM',
  'USER_SELF_ACCOUNT_BELOW_MINIMUM_AGE',
  'POST_REG_GUARDIAN_ONLY_REQUIRES_ADULT',
  'MR_CONSENT_NOT_VERIFIED',
];

/// Códigos del `POST .../roles` al agregar un directivo de Guías Mayores a una
/// sección de Aventureros o Conquistadores (la app los traduce por `code`).
/// Códigos de la clase agrupada (consejeros por clase y tope de archivos).
const _groupedClassErrorCodes = [
  'CLASS_COUNSELOR_PRIMARY_EXISTS',
  'CLASS_COUNSELOR_ASSISTANT_EXISTS',
  'CLASS_COUNSELOR_GUIDE_MAJOR_REQUIRED',
  'CLASS_EVIDENCE_MAX_FILES_REACHED',
];

const _gmRoleErrorCodes = [
  'CLUB_ROLE_SLOT_LIMIT_REACHED',
  'CLUB_ROLE_EXCLUSIVE_CONFLICT',
  'CLUB_ROLE_GM_MEMBERSHIP_REQUIRED',
  'CLUB_ROLE_ALREADY_HELD',
  'CLUB_ROLE_SELF_ASSIGNMENT',
  'CLUB_ROLE_REQUIREMENT_MISSING',
  'MR_CONSENT_NOT_VERIFIED',
];

/// Códigos de la inscripción anual de la sección que la app muestra al guardar
/// (o que otros clientes revisores comparten); se traducen por `code`.
const _enrollmentErrorCodes = [
  'CE_SECRETARY_TREASURER_EXCLUSIVE',
  'CE_SELF_REVIEW',
  'CE_ENROLLMENT_NOT_PENDING',
];

/// Códigos de las constancias de servicio (`/users/me/service-credentials` y
/// `/service-credentials/review`); la app los traduce por `code`.
const _serviceCredentialErrorCodes = [
  'SERVICE_CREDENTIAL_NOT_FOUND',
  'SERVICE_CREDENTIAL_NOT_PENDING',
  'SERVICE_CREDENTIAL_SELF_REVIEW',
  'SERVICE_CREDENTIAL_PENDING_EXISTS',
  'SERVICE_CREDENTIAL_FILE_INVALID',
  'SERVICE_CREDENTIAL_UPLOAD_MISSING',
  'SERVICE_CREDENTIAL_DATE_INVALID',
  'SERVICE_CREDENTIAL_APPROVED_LOCKED',
];

/// Códigos nuevos de Phase 2c (verificación del consentimiento) que la app
/// debe traducir (FP-68), más los que puede mostrar el director al subir y
/// verificar.
const _phase2cErrorCodes = [
  'GUARDIANSHIP_EVIDENCE_NOT_FOUND',
  'GUARDIANSHIP_EVIDENCE_REQUIRED',
  'GUARDIANSHIP_EVIDENCE_UNAVAILABLE',
  'GUARDIANSHIP_CUSTODIAN_SELF_VERIFY',
  'MR_CONSENT_CONFIRMATION_REQUIRED',
  'MR_NOT_FOUND',
  'MR_ALREADY_PENDING',
  'GUARD_PERMISSION_DENIED',
  'FILE_REQUIRED',
  'FILE_TYPE_INVALID',
  'FILE_TOO_LARGE',
  // Fix batch 2c backend (rulings W1/W2).
  'GUARDIANSHIP_CONSENT_ALREADY_VERIFIED',
  'GUARDIANSHIP_GUARDIAN_SELF_VERIFY',
];

/// Códigos nuevos de la Fase 3a (login supervisado, resumen, modo pendiente)
/// que la app debe traducir en los 4 idiomas (FP3-34).
const _phase3aErrorCodes = [
  'AUTH_INVALID_CREDENTIALS',
  'AUTH_LOGIN_LOCKED',
  'AUTH_SUPERVISED_LOGIN_DISABLED',
  'AUTH_ACCOUNT_FROZEN',
  'AUTH_ACCOUNT_DISABLED',
  'AUTH_SUPERVISED_ACCESS_REVOKED',
  'PRINCIPAL_SCOPE_DENIED',
  'USER_BIRTHDAY_CHANGE_REQUIRES_GUARDIAN',
  'SUPERVISED_LOGIN_NOT_ELIGIBLE',
  'SUPERVISED_LOGIN_AGE_OUT_OF_RANGE',
  'SUPERVISED_LOGIN_ALREADY_ENABLED',
  'SUPERVISED_LOGIN_NOT_FOUND',
  'SUPERVISED_LOGIN_EMAIL_UNAVAILABLE',
  'SUPERVISED_LOGIN_PASSWORD_INVALID',
  'GUARDIANSHIP_CONSENT_NOT_VERIFIED',
  'FAMILY_FEATURE_DISABLED',
];

/// Códigos nuevos de la Fase 3b (teléfono vinculado) que la app debe traducir
/// en los 4 idiomas (FP3-34). Los dos grupos de nombres (spec y diseño) se
/// traducen: el servidor puede usar cualquiera.
const _phase3bErrorCodes = [
  'AUTH_DEVICE_REVOKED',
  'AUTH_DEVICE_SESSION_EXPIRED',
  'DEVICE_PAIRING_TOKEN_INVALID',
  'DEVICE_PAIRING_NOT_ELIGIBLE',
  'DEVICE_LIMIT_REACHED',
  'LINKED_DEVICE_LIMIT_REACHED',
  'LINKED_DEVICE_AGE_OUT_OF_RANGE',
  'DEVICE_NOT_FOUND',
  'LINKED_DEVICE_NOT_FOUND',
];

/// Códigos nuevos de la Fase 4 (liberación al cumplir la mayoría de edad) que la
/// app traduce por `code` en los 4 idiomas (FP4-45). Las llaves de pantalla
/// `release.*`, `adult_claim.*` y `family.history.*` las cubre el test de
/// llaves idénticas (y los placeholders de `family.*`/`errors.*`).
const _phase4ErrorCodes = [
  'FAMILY_RELEASE_NOT_PENDING',
  'FAMILY_RELEASE_EMAIL_UNAVAILABLE',
  'FAMILY_RELEASE_EMAIL_ALREADY_SET',
  'FAMILY_ADULT_CLAIM_EMAIL_UNAVAILABLE',
  'FAMILY_ADULT_CLAIM_NOT_RELEASED',
];

void main() {
  final translations = {for (final l in _locales) l: _load(l)};
  final base = translations['es']!;

  test('every locale has exactly the keys of es (known gaps aside)', () {
    for (final locale in _locales.skip(1)) {
      final keys = translations[locale]!.keys.toSet();
      final missing = base.keys.toSet().difference(keys).difference(_knownGaps);
      final extra = keys.difference(base.keys.toSet());
      expect(missing, isEmpty, reason: '$locale is missing keys');
      expect(extra, isEmpty, reason: '$locale has keys es does not');
    }
  });

  test('no translation is empty', () {
    for (final locale in _locales) {
      final empty = translations[locale]!
          .entries
          .where((e) => e.value.trim().isEmpty)
          .map((e) => e.key);
      expect(empty, isEmpty, reason: locale);
    }
  });

  test('placeholders match across locales for the family keys', () {
    final placeholder = RegExp(r'\{[a-z_]+\}');
    for (final entry in base.entries.where(
      (e) =>
          e.key.startsWith('family.') ||
          e.key.startsWith('errors.') ||
          e.key.startsWith('members.consent.') ||
          e.key.startsWith('core.consent.'),
    )) {
      final expected =
          placeholder.allMatches(entry.value).map((m) => m.group(0)).toSet();
      for (final locale in _locales.skip(1)) {
        final value = translations[locale]![entry.key];
        if (value == null) continue;
        final actual =
            placeholder.allMatches(value).map((m) => m.group(0)).toSet();
        expect(actual, expected, reason: '${entry.key} in $locale');
      }
    }
  });

  test('every Phase 2 error code has an errors.* translation in all locales',
      () {
    for (final code in _phase2ErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('every Phase 4 error code has an errors.* translation in all locales',
      () {
    for (final code in _phase4ErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('the Phase 4 screen namespaces exist and match across locales', () {
    const prefixes = ['release.', 'adult_claim.', 'family.history.'];
    for (final prefix in prefixes) {
      final expected = base.keys.where((k) => k.startsWith(prefix)).toSet();
      expect(expected, isNotEmpty, reason: prefix);
      for (final locale in _locales.skip(1)) {
        final actual = translations[locale]!
            .keys
            .where((k) => k.startsWith(prefix))
            .toSet();
        expect(actual, expected, reason: '$prefix in $locale');
      }
    }
  });

  test('no Phase 4 text promises an automatic deletion (R6)', () {
    // La cuenta congelada nunca se borra sola: ningún texto de la liberación
    // puede decir que se eliminará o borrará por no completar el paso.
    final banned = RegExp(
      r'(se eliminar|se borrar|will be deleted|will be removed|sera supprim|'
      r'será excluí|será exclu|sera effac|será apagad)',
      caseSensitive: false,
    );
    for (final locale in _locales) {
      for (final entry in translations[locale]!.entries.where(
            (e) =>
                e.key.startsWith('release.') ||
                e.key.startsWith('adult_claim.') ||
                e.key.startsWith('family.history.'),
          )) {
        expect(banned.hasMatch(entry.value), isFalse,
            reason: '${entry.key} in $locale');
      }
    }
  });

  test('every annual enrollment error code has an errors.* key', () {
    for (final code in _enrollmentErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('every grouped-class error code has an errors.* key', () {
    for (final code in _groupedClassErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('every board-member (GM candidate) error code has an errors.* key', () {
    for (final code in _gmRoleErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('every service-credential error code has an errors.* key', () {
    for (final code in _serviceCredentialErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('every Phase 2c error code has an errors.* translation in all locales',
      () {
    for (final code in _phase2cErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test(
      'the consent trees (members.consent.*, core.consent.*) exist in all '
      'locales', () {
    for (final prefix in ['members.consent.', 'core.consent.']) {
      final keys = base.keys.where((k) => k.startsWith(prefix)).toList();
      expect(keys.length, greaterThan(15), reason: prefix);
      for (final locale in _locales) {
        for (final key in keys) {
          expect(
            translations[locale]!.containsKey(key),
            isTrue,
            reason: '$key missing in $locale',
          );
        }
      }
    }
  });

  test('every Phase 3a error code has an errors.* translation in all locales',
      () {
    for (final code in _phase3aErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('the 3a login and teen trees keep their placeholders in all locales',
      () {
    final placeholder = RegExp(r'\{[a-z_]+\}');
    for (final entry in base.entries.where(
      (e) =>
          e.key.startsWith('auth.login.') ||
          e.key.startsWith('teen.') ||
          e.key == 'errors.auth_login_locked_wait',
    )) {
      final expected =
          placeholder.allMatches(entry.value).map((m) => m.group(0)).toSet();
      for (final locale in _locales.skip(1)) {
        final value = translations[locale]![entry.key];
        expect(value, isNotNull, reason: '${entry.key} in $locale');
        final actual =
            placeholder.allMatches(value!).map((m) => m.group(0)).toSet();
        expect(actual, expected, reason: '${entry.key} in $locale');
      }
    }
  });

  test('the family.* tree exists in all locales', () {
    final familyKeys = base.keys.where((k) => k.startsWith('family.')).toList();
    expect(familyKeys.length, greaterThan(50));
    for (final locale in _locales) {
      for (final key in familyKeys) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('every Phase 3b error code has an errors.* translation in all locales',
      () {
    for (final code in _phase3bErrorCodes) {
      final key = 'errors.${code.toLowerCase()}';
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test(
      'every device.* and family.devices.* key used in lib exists in all '
      'locales', () {
    final used = <String>{};
    final pattern =
        RegExp(r"'((?:family\.)?device(?:s)?\.[a-z_]+(?:\.[a-z_]+)*)'");
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      for (final m in pattern.allMatches(entity.readAsStringSync())) {
        used.add(m.group(1)!);
      }
    }
    // Piso bajado de 68 a 64: la cáscara propia del teléfono (pestañas
    // `device.tabs.*`, `device.classes.error`) ya no existe y sus llaves se
    // quitaron de los cuatro idiomas; las demás siguen en uso.
    expect(used.length, greaterThan(64));
    for (final key in used) {
      for (final locale in _locales) {
        expect(
          translations[locale]!.containsKey(key),
          isTrue,
          reason: '$key missing in $locale',
        );
      }
    }
  });

  test('device.* placeholders match across locales', () {
    final placeholder = RegExp(r'\{[a-z_]+\}');
    for (final entry
        in base.entries.where((e) => e.key.startsWith('device.'))) {
      final expected =
          placeholder.allMatches(entry.value).map((m) => m.group(0)).toSet();
      for (final locale in _locales.skip(1)) {
        final actual = placeholder
            .allMatches(translations[locale]![entry.key]!)
            .map((m) => m.group(0))
            .toSet();
        expect(actual, expected, reason: '${entry.key} in $locale');
      }
    }
  });
}
