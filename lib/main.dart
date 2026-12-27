import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' as rendering;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as widgets;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' as intl;
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/analytics/pairing_redaction.dart';
import 'core/analytics/posthog_analytics.dart';
import 'core/auth/session_mode.dart';
import 'core/config/cache_config.dart';
import 'core/l10n/locale_change_rebuilder.dart';
import 'core/l10n/sunday_first_material_localizations.dart';
import 'core/config/router.dart';
import 'core/onboarding/sac_onboarding.dart';
import 'core/providers/app_provider_retry.dart';
import 'core/storage/install_marker.dart';
import 'core/storage/secure_storage.dart';
import 'core/network/network_info.dart';
import 'core/realtime/realtime_invalidation_handler.dart';
import 'core/realtime/realtime_ref.dart';
import 'core/theme/accent_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/utils/app_logger.dart';
import 'core/widgets/dismiss_keyboard_on_tap_outside.dart';
import 'features/accessibility/presentation/providers/accessibility_provider.dart';
import 'features/auth/presentation/providers/auth_providers.dart';
import 'features/auth/presentation/widgets/acting_notice_listener.dart';
import 'features/biometric/presentation/providers/biometric_provider.dart';
import 'features/biometric/presentation/widgets/biometric_gate.dart';
import 'features/family/presentation/widgets/acting_for_banner.dart';
import 'features/family/presentation/widgets/family_prompt_host.dart';
import 'features/home_widgets/data/next_activity_widget_bridge.dart';
import 'features/teen/presentation/widgets/supervision_info_notice_host.dart';
import 'features/home_widgets/presentation/next_activity_widget_launch.dart';
import 'features/certifications/data/local/certification_draft_local_data_source.dart';
import 'firebase_options.dart';
import 'providers/storage_provider.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_review_refresher.dart';
import 'package:sacdia_app/features/notifications/presentation/providers/unread_notifications_count_provider.dart';

const _sentryDsn =
    'https://48ff634d9f5d4213de75a751c2838383@o4510840511528960.ingest.us.sentry.io/4511270132645888';

/// Credentials and session tokens — never log these.
const _sensitiveHeaders = <String>{
  'authorization',
  'cookie',
  'x-session-token',
  'x-refresh-token',
};

/// PII and medical fields — scrubbed from event body, extra, contexts,
/// and breadcrumbs. Covers all field-name variants seen in the API contract.
const _sensitiveFields = <String>{
  // Auth / tokens
  'password',
  'refresh_token',
  'refreshToken',
  'access_token',
  'accessToken',
  // Token de un solo uso del QR de vinculación (FP3-51).
  'pairing_token',
  'pairingToken',
  // Medical
  'blood',
  'birthday',
  'birthDate',
  'birth_date',
  'birthdate',
  'allergies',
  'diseases',
  'medicines',
  // Identity & contact
  'email',
  'phone',
  'phoneNumber',
  'mobile',
  'name',
  'firstName',
  'first_name',
  'lastName',
  'last_name',
  'fullName',
  'full_name',
  'displayName',
  'display_name',
  // User IDs
  'user_id',
  'userId',
  // Address / location
  'address',
  'street',
  'city',
  'state',
  'zip',
  'postalCode',
  'postal_code',
  // National identifiers (Mexican context)
  'birthplace',
  'birthPlace',
  'dni',
  'documentNumber',
  'document_number',
  'nationalId',
  'national_id',
  'curp',
  'rfc',
};

/// Recursively walks [data] and replaces values whose keys appear in [keys]
/// with '[REDACTED]'. Only operates on [Map] nodes; lists are traversed for
/// nested maps. Non-Map values are left untouched.
void _scrubMapRecursive(dynamic data, Set<String> keys) {
  if (data is Map) {
    for (final key in data.keys.toList()) {
      if (key is String && keys.contains(key)) {
        data[key] = '[REDACTED]';
      } else {
        _scrubMapRecursive(data[key], keys);
      }
    }
  } else if (data is List) {
    for (final item in data) {
      _scrubMapRecursive(item, keys);
    }
  }
}

SentryEvent? _scrubEvent(SentryEvent event, Hint hint) {
  // Scrub HTTP request headers and body.
  final request = event.request;
  if (request != null) {
    _scrubMapRecursive(request.headers, _sensitiveHeaders);
    final data = request.data;
    if (data is Map) _scrubMapRecursive(data, _sensitiveFields);
  }

  // Scrub breadcrumb data — each crumb may capture navigation or network
  // payloads that could include PII in structured form.
  final breadcrumbs = event.breadcrumbs;
  if (breadcrumbs != null) {
    for (final crumb in breadcrumbs) {
      _scrubMapRecursive(crumb.data, _sensitiveHeaders);
      _scrubMapRecursive(crumb.data, _sensitiveFields);
      redactPairingBreadcrumb(crumb);
    }
  }

  return event;
}

/// Debug-only profiling flags controlled by dart-defines.
///
/// Example:
/// `flutter run --dart-define=SAC_DEBUG_PROFILE_BUILDS=true`
/// `flutter run --dart-define=SAC_DEBUG_PROFILE_PAINTS=true`
/// `flutter run --dart-define=SAC_DEBUG_REPAINT_RAINBOW=true`
///
/// The assignments live inside assert(), so release/profile builds keep the
/// default Flutter behavior unless DevTools toggles these service extensions.
void _configureDebugPerformanceFlags() {
  assert(() {
    const profileBuilds = bool.fromEnvironment('SAC_DEBUG_PROFILE_BUILDS');
    widgets.debugProfileBuildsEnabled = profileBuilds;
    widgets.debugProfileBuildsEnabledUserWidgets = profileBuilds;
    rendering.debugProfilePaintsEnabled =
        bool.fromEnvironment('SAC_DEBUG_PROFILE_PAINTS');
    rendering.debugRepaintRainbowEnabled =
        bool.fromEnvironment('SAC_DEBUG_REPAINT_RAINBOW');
    return true;
  }());
}

/// Punto de entrada principal de la aplicación
Future<void> main() async {
  await SentryFlutter.init(
    (options) {
      options.dsn = _sentryDsn;
      options.environment = kReleaseMode ? 'production' : 'development';
      options.tracesSampleRate = kReleaseMode ? 0.1 : 1.0;
      // ignore: experimental_member_use
      options.profilesSampleRate = kReleaseMode ? 0.1 : 1.0;
      options.sendDefaultPii = false;
      options.debug = kDebugMode;
      options.beforeSend = _scrubEvent;
      // El token de un enlace de vinculación (`sacdia://pair?t=...`) nunca
      // llega a un breadcrumb (FP3-51).
      options.beforeBreadcrumb =
          (crumb, hint) => redactPairingBreadcrumb(crumb);
    },
    appRunner: () async {
      // Aseguramos que las dependencias de Flutter estén inicializadas
      WidgetsFlutterBinding.ensureInitialized();
      // Primera ejecución tras (re)instalar: el Keychain de iOS sobrevive a la
      // desinstalación, así que se vacía ANTES de leer cualquier token o el
      // modo de sesión (R1-01).
      await ensureFreshInstallCleanup(
        prefs: await SharedPreferences.getInstance(),
        secureStorage: SecureStorageImpl(),
      );
      // Teléfono vinculado de un menor de 13: PostHog ni se inicializa
      // (privacidad §6.1, FP3-52). FCM sí se inicializa más adelante.
      if (await readPersistedSessionMode() == SessionMode.device) {
        blockAnalyticsForDevice();
      }
      await setupPosthog();
      _configureDebugPerformanceFlags();
      // EasyLocalization lee los catálogos en assets/translations/* y expone
      // `context.tr` una vez que el widget se monta. ensureInitialized debe
      // ejecutarse antes del primer runApp para tener el locale resuelto.
      await EasyLocalization.ensureInitialized();
      // Date symbols for es/en/fr/pt_BR must exist before the first frame.
      await initializeDateFormatting();
      await NextActivityWidgetBridge.configure();

      // Paralelizamos operaciones independientes: orientación, SharedPreferences y
      // Firebase.initializeApp() — este último DEBE ocurrir antes de runApp().
      final results = await Future.wait([
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]),
        SharedPreferences.getInstance(),
        Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        ),
      ]);

      final sharedPreferences = results[1] as SharedPreferences;

      await Hive.initFlutter();
      final certificationDraftBox = await Hive.openBox<String>(
        CertificationDraftLocalDataSource.boxName,
      );

      // Catalog images (badges, class art) share this store. Profile photos
      // use SacProfileCacheManager instead, so signed avatar URLs do not
      // evict the honors catalog.
      CachedNetworkImageProvider.defaultCacheManager = SacCacheManager.instance;

      // Diferimos la activación de AppCheck al post-frame: no bloquea el primer
      // frame y el handshake con el servidor de AppCheck puede tomar ~1-2 s.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initializeFirebaseExtras();
      });

      // Ejecutamos la aplicación con la configuración inicial
      runApp(
        EasyLocalization(
          supportedLocales: const [
            Locale('es'),
            Locale('pt', 'BR'),
            Locale('en'),
            Locale('fr'),
          ],
          path: 'assets/translations',
          fallbackLocale: const Locale('es'),
          useOnlyLangCode: false,
          child: SentryWidget(
            child: ProviderScope(
              // Reintento desactivado a propósito (ver `appProviderRetry`).
              retry: appProviderRetry,
              overrides: [
                // Proporcionamos la instancia de SharedPreferences a la aplicación
                sharedPreferencesProvider.overrideWithValue(sharedPreferences),
                certificationDraftBoxProvider.overrideWithValue(
                  certificationDraftBox,
                ),
              ],
              child: const MyApp(),
            ),
          ),
        ),
      );
    },
  );
}

/// Activación de FirebaseAppCheck diferida al post-frame.
///
/// AppCheck no es requerido antes del primer frame; diferirlo elimina ~1-2 s
/// del cold start. FCM (permisos, token, listeners) es manejado íntegramente
/// por [PushNotificationService.initialize()] después de que el usuario
/// se autentica — no se duplica aquí.
Future<void> _initializeFirebaseExtras() async {
  const tag = 'FirebaseExtras';
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
      providerApple: kDebugMode
          ? const AppleDebugProvider()
          : const AppleAppAttestProvider(),
    );
    if (kDebugMode) AppLogger.i('FirebaseAppCheck activado', tag: tag);
  } catch (e) {
    if (kDebugMode) {
      AppLogger.w('FirebaseAppCheck no pudo activarse', tag: tag, error: e);
    }
  }
}

/// Unified scroll behavior — platform-aware physics (bouncing on iOS/macOS, clamping on Android).
class _AppScrollBehavior extends ScrollBehavior {
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics());
      default:
        return const ClampingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics());
    }
  }
}

/// Widget principal de la aplicación
///
/// Converted to [ConsumerStatefulWidget] to attach a [WidgetsBindingObserver]
/// that drains pending realtime invalidations when the app resumes from
/// background. All other logic is identical to the previous [ConsumerWidget].
class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  late final void Function() _unbindWidgetLaunches;
  StreamSubscription<bool>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _unbindWidgetLaunches = bindNextActivityWidgetLaunches(ref);
    // Una sesión restaurada sin red queda en solo lectura (autorización de la
    // caché) hasta que `/auth/me` responda: al recuperar la red se vuelve a
    // pedir sin esperar al siguiente `resumed`. Con la autorización fresca no
    // hace nada. Un fallo del canal de conectividad nunca rompe la app.
    _connectivitySubscription = connectionChanges().listen(
      (online) {
        if (!online) return;
        unawaited(
          ref.read(authNotifierProvider.notifier).onConnectivityRestored(),
        );
      },
      onError: (Object e) => AppLogger.w(
        'No se pudo observar la conectividad',
        tag: 'MyApp',
        error: e,
      ),
    );
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _unbindWidgetLaunches();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// When the app returns to the foreground, drain any INVALIDATE messages that
  /// arrived while the app was backgrounded and were staged to SharedPreferences.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Hora de salida para volver a pedir biometría tras un rato (R2-02).
      ref.read(biometricProvider.notifier).onAppBackgrounded();
    }
    if (state == AppLifecycleState.resumed) {
      ref.read(biometricProvider.notifier).onAppResumed();
      // El usuario pudo enrolar o quitar huellas en Ajustes del sistema.
      ref.invalidate(biometricCapabilityProvider);
      final auth = ref.read(authNotifierProvider.notifier);
      // Un adolescente cuyo tutor se verificó (o se fue) mientras la app estaba
      // en segundo plano cambia de pantalla sin reiniciar. No hace nada para
      // adultos ni mientras se actúa por un menor.
      unawaited(auth.refreshSupervision());
      // Los permisos pudieron cambiar en segundo plano (y una sesión restaurada
      // sin red sigue en solo lectura hasta que `/auth/me` responda). Para
      // todos los modos; no depende del push ni de su bandera.
      unawaited(auth.refreshAuthorization());
      // Avisos llegados mientras tanto: sin esto la campana sigue con el número
      // anterior hasta abrir la bandeja.
      if (ref.read(authNotifierProvider).value != null) {
        unawaited(
          ref.read(unreadNotificationsCountProvider.notifier).refresh(),
        );
      }
      // Una especialidad en revisión pudo decidirse mientras tanto.
      refreshHonorsUnderReview(
        read: ref.read,
        invalidate: ref.invalidate,
        exists: ref.exists,
      );
      // Lo encolado por el handler en segundo plano: un `authorization` (que
      // refresca sin esperar el intervalo mínimo) siempre; los recursos de
      // club solo si su bandera está activa. Lo decide el handler.
      unawaited(
        RealtimeInvalidationHandler.drainPending(
          RealtimeRef.fromWidgetRef(ref),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeNotifierProvider);
    final accent = ref.watch(accentNotifierProvider);
    final router = ref.watch(routerProvider);
    final accessibility = ref.watch(accessibilityProvider);

    // Dates follow the app language: keep intl's default locale in sync with
    // easy_localization (pt-BR -> pt_BR). Reading context.locale subscribes
    // this widget, so a language change rebuilds the tree.
    intl.Intl.defaultLocale = intl.Intl.canonicalizedLocale(
      context.locale.toString(),
    );

    // Adaptar iconos del status bar al tema actual.
    // AnnotatedRegion is the declarative alternative to SystemChrome.setSystemUIOverlayStyle()
    // inside build() — it only propagates when the widget tree actually changes instead of
    // issuing a platform channel call on every rebuild.
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final overlayStyle = isDark
        ? SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
          )
        : SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
          );

    // Accessibility MediaQuery override — fusiona preferencias del usuario
    // con el MediaQuery provisto por el sistema. Se propaga a TODA la app
    // porque envuelve a MaterialApp.router.
    //
    // IMPORTANTE: este widget DEBE vivir INSIDE EasyLocalization (provisto
    // en main()) y AROUND MaterialApp.router. Orden exigido:
    //   EasyLocalization > ProviderScope > MediaQuery(override) > MyApp(MaterialApp.router)
    final baseMediaQuery = MediaQuery.of(context);
    final effectiveMediaQueryData = mergedAccessibilityMediaQueryData(
      baseMediaQuery,
      accessibility,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: MediaQuery(
        data: effectiveMediaQueryData,
        child: ScrollConfiguration(
          behavior: _AppScrollBehavior(),
          child: MaterialApp.router(
            title: 'Sacdia App',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.themeFor(
              brightness: Brightness.light,
              highContrast: accessibility.highContrast,
              reduceMotion: accessibility.reduceMotion,
              accent: accent,
            ),
            darkTheme: AppTheme.themeFor(
              brightness: Brightness.dark,
              highContrast: accessibility.highContrast,
              reduceMotion: accessibility.reduceMotion,
              accent: accent,
            ),
            themeMode: themeMode,
            routerConfig: router,
            locale: context.locale,
            localizationsDelegates: [
              const SundayFirstMaterialLocalizationsDelegate(),
              ...context.localizationDelegates,
            ],
            supportedLocales: context.supportedLocales,
            // BiometricGate envuelve el árbol del router para que la pantalla
            // de AppLock se renderee por encima de TODAS las rutas cuando
            // biometría está habilitada y la sesión no ha sido desbloqueada
            // en este cold start. Si está deshabilitada, es un passthrough.
            //
            // DismissKeyboardOnTapOutside va por fuera de todo: tocar fuera
            // del campo enfocado cierra el teclado en cualquier ruta, hoja o
            // diálogo.
            //
            // LocaleChangeRebuilder: al cambiar de idioma repinta también los
            // widgets que no se suscriben a él.
            builder: (context, child) => LocaleChangeRebuilder(
              child: DismissKeyboardOnTapOutside(
                child: SacOnboardingScope(
                  child: ActingNoticeListener(
                    child: FamilyPromptHost(
                      // Nota de transparencia del adolescente con tutor (una vez).
                      child: SupervisionInfoNoticeHost(
                        // El bloqueo tapa también el banner "Viendo como
                        // {nombre}": sin desbloquear no se ve el nombre del
                        // menor ni se puede volver al perfil del tutor.
                        child: BiometricGate(
                          // Banner "Viendo como {nombre}" sobre TODO el
                          // navegador.
                          child: ActingForBannerHost(
                            child: child ?? const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
