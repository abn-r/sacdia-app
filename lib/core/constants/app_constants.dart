import 'package:flutter/foundation.dart';

/// Constantes generales de la aplicación
class AppConstants {
  AppConstants._();

  // API
  static const String apiBaseUrlDefineKey = 'API_BASE_URL';
  static const String googleServerClientIdDefineKey = 'GOOGLE_SERVER_CLIENT_ID';

  /// Client ID **Web** de Google Cloud. Es la `aud` del idToken que valida el
  /// backend (`GOOGLE_OAUTH_AUDIENCES`). Sin él, el botón de Google se oculta.
  /// Pasar con `--dart-define=GOOGLE_SERVER_CLIENT_ID=...apps.googleusercontent.com`.
  static const String googleServerClientId =
      String.fromEnvironment(googleServerClientIdDefineKey);

  static const String googleIosClientIdDefineKey = 'GOOGLE_IOS_CLIENT_ID';

  /// Client ID **iOS** de Google Cloud. google_sign_in_ios solo construye su
  /// configuración (y por tanto solo respeta `serverClientId`) si recibe el
  /// client ID en runtime o `GoogleService-Info.plist` trae `CLIENT_ID`; el
  /// plist es local y no lo trae. En iOS, sin él el botón de Google se oculta.
  /// Pasar con `--dart-define=GOOGLE_IOS_CLIENT_ID=...apps.googleusercontent.com`.
  static const String googleIosClientId =
      String.fromEnvironment(googleIosClientIdDefineKey);

  /// Fallback SOLO para debug/profile. Los builds de release exigen
  /// `--dart-define=API_BASE_URL=https://...` y fallan al arrancar si falta.
  static const String defaultBaseUrl = 'http://localhost:3000/api/v1';

  static final String baseUrl = resolveBaseUrl();

  static String resolveBaseUrl({String? override, bool? releaseMode}) {
    final candidate =
        (override ?? const String.fromEnvironment(apiBaseUrlDefineKey)).trim();
    final isRelease = releaseMode ?? kReleaseMode;

    if (isRelease) {
      if (candidate.isEmpty) {
        throw StateError(
          'Release builds require --dart-define=API_BASE_URL=https://<host>/api/v1',
        );
      }
      if (!candidate.startsWith('https://')) {
        throw StateError('Production builds must use HTTPS');
      }
      return candidate;
    }

    return candidate.isEmpty ? defaultBaseUrl : candidate;
  }

  // Timeouts (en segundos)
  static const int connectTimeout = 10;
  static const int receiveTimeout = 15;
  static const int sendTimeout = 15;

  // Cache keys for SharedPreferences-backed local cache
  static const String catalogRelationshipTypesCacheKey =
      'catalog_relationship_types';
  static const String catalogAllergiesCacheKey = 'catalog_allergies';
  static const String catalogDiseasesCacheKey = 'catalog_diseases';
  static const String catalogMedicinesCacheKey = 'catalog_medicines';
  static const String catalogClubTypesCacheKey = 'catalog_club_types';
  static const String catalogActivityTypesCacheKey = 'catalog_activity_types';
  static const String catalogDistrictsCacheKey = 'catalog_districts';
  static const String catalogChurchesCacheKey = 'catalog_churches';
  static const String catalogEcclesiasticalYearsCacheKey =
      'catalog_ecclesiastical_years';
  static const String catalogCurrentEcclesiasticalYearCacheKey =
      'catalog_current_ecclesiastical_year';
  static const String dashboardSummaryCacheKeyPrefix = 'dashboard_summary';

  // Almacenamiento local
  static const String tokenKey = 'auth_token';
  static const String refreshTokenKey = 'auth_refresh_token';
  static const String expiresAtKey = 'auth_expires_at';
  static const String tokenTypeKey = 'auth_token_type';
  static const String userKey = 'user_data';
  static const String themeKey = 'app_theme';
  static const String accentKey = 'app_accent';
  static const String localeKey = 'app_locale';

  /// Bandera `device` del teléfono vinculado de un menor (almacenamiento
  /// seguro, junto a los tokens). Ver `core/auth/session_mode.dart`.
  static const String sessionModeKey = 'session_mode';

  // Accessibility (MVP: SharedPreferences only)
  static const String accessibilityTextSizeKey = 'app_a11y_text_size';
  static const String accessibilityHighContrastKey = 'app_a11y_high_contrast';
  static const String accessibilityReduceMotionKey = 'app_a11y_reduce_motion';

  // Caché de PII de usuario (SecureStorage)
  static const String cachedUserId = 'cached_user_id';

  /// `onboarding_mode` del tutor/cuenta (SharedPreferences, no es PII): junto
  /// a `cached_post_register_complete` decide el inicio al restaurar sin red.
  /// Ausente o desconocido = `club`.
  static const String cachedOnboardingMode = 'cached_onboarding_mode';
  static const String cachedUserEmail = 'cached_user_email';
  static const String cachedUserName = 'cached_user_name';
  static const String cachedUserAvatar = 'cached_user_avatar';

  // Caché del grant activo (SecureStorage) — elimina la race condition en cold start
  static const String cachedActiveAssignmentId = 'cached_active_assignment_id';
  static const String cachedActiveRoleName = 'cached_active_role_name';
  static const String cachedActiveClubName = 'cached_active_club_name';
  static const String cachedActiveClubType = 'cached_active_club_type';
  static const String cachedActivePermissions = 'cached_active_permissions';
  static const String cachedActiveClubId = 'cached_active_club_id';
  static const String cachedActiveSectionId = 'cached_active_section_id';
  static const String cachedActiveClubTypeId = 'cached_active_club_type_id';

  // Caché de la autorización (SecureStorage): capacidades calculadas por el
  // servidor (JSON) y momento de la última respuesta fresca de `/auth/me`
  // (ISO-8601). Una sesión restaurada sin red las lee y queda marcada
  // `authorizationStale` hasta el siguiente `/auth/me`.
  static const String cachedAuthorizationCapabilities =
      'cached_authorization_capabilities';
  static const String cachedAuthorizationFetchedAt =
      'cached_authorization_fetched_at';
  // Territorio del actor (`authorization.territory`, JSON con el formato de
  // `/auth/me`): sin red, el inicio de supervisión sigue mostrando su nombre.
  static const String cachedAuthorizationTerritory =
      'cached_authorization_territory';

  // Biometric auth (SharedPreferences)
  // MVP: opt-in only, boolean flag + ISO-8601 enrolledAt; no biometric data stored.
  static const String biometricEnabledKey = 'biometric_enabled';
  static const String biometricEnrolledAtKey = 'biometric_enrolled_at';

  /// First-run pre-login carousel. Device-level, not per-account. Logout
  /// must not clear this; reinstall does.
  static const String welcomeCarouselSeenKey = 'welcome_carousel_seen_v7';

  // Dimensiones
  static const double paddingXS = 4.0;
  static const double paddingS = 8.0;
  static const double paddingM = 16.0;
  static const double paddingL = 24.0;
  static const double paddingXL = 32.0;

  // URLs
  static const String privacyPolicyUrl = 'https://sacdia.com/privacy';
  static const String termsUrl = 'https://sacdia.com/terms';
  static const String supportUrl = 'https://sacdia.com/support';

  /// Inbox of the support team (Ayuda y soporte → Escribir a soporte).
  static const String supportEmail = 'sacdia.app@gmail.com';
}
