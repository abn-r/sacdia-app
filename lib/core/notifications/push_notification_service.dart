import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/acting_for_session.dart';
import '../auth/session_mode.dart';
import '../config/pending_navigation.dart';
import '../config/route_names.dart';
import '../config/dashboard_drill_in.dart';
import '../network/interceptors/authorization_stale_interceptor.dart';
import '../realtime/realtime_invalidation_handler.dart';
import '../realtime/realtime_ref.dart';
import '../theme/sac_colors.dart';
import '../utils/app_logger.dart';
import 'dependent_push_tap_handler.dart';
import 'device_push_route.dart';
import 'enrollment_review_push_route.dart';
import 'finances_reminder_push_route.dart';
import 'insurance_reminder_push_route.dart';
import 'section_reminder_route.dart';
import 'family_push_route.dart';
import 'push_banner_tokens.dart';
import 'fcm_registrar.dart';
import '../../features/achievements/domain/entities/achievement.dart';
import '../../features/achievements/presentation/providers/achievements_providers.dart';
import '../../features/auth/domain/entities/user_entity.dart';
import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/family/presentation/providers/family_providers.dart';
import '../../features/teen/presentation/providers/teen_providers.dart';
import '../../features/investiture_requests/presentation/utils/investiture_notification_routes.dart';
import '../../features/dashboard/presentation/providers/dashboard_providers.dart';
import '../../features/enrollment/presentation/providers/enrollment_providers.dart';
import '../../features/finances/presentation/providers/finances_providers.dart';
import '../../features/insurance/presentation/providers/insurance_providers.dart';
import '../../features/members/presentation/utils/member_requests_notification_route.dart';
import '../../features/honors/presentation/widgets/honor_review_refresher.dart';
import '../../features/master_honors/presentation/providers/master_honor_modal_queue_provider.dart';
import '../../features/master_honors/presentation/providers/master_honors_providers.dart';
import '../../features/master_honors/presentation/widgets/master_honor_change_modal.dart';
import '../../features/notifications/domain/entities/notification_item.dart';
import '../../features/notifications/presentation/providers/notifications_providers.dart';
import '../../features/notifications/presentation/providers/unread_notifications_count_provider.dart';
import '../../features/notifications/presentation/widgets/notification_type_badge.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import '../theme/app_colors.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';

/// Top-level background message handler.
///
/// Must be a top-level function (not a class method or closure) because
/// Firebase Messaging calls it in an isolate separate from the main app.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // INVALIDATE data messages must be staged BEFORE the notification-null guard
  // below because they carry no notification object by design. Riverpod is NOT
  // accessible from this isolate — we write to SharedPreferences and drain on
  // the next app resume (see RealtimeInvalidationHandler.drainPending). The
  // handler decides what to stage: `authorization` always, the club resources
  // only behind their feature flag.
  if (message.data['type'] == 'cache_invalidate') {
    await RealtimeInvalidationHandler.stagePending(message);
    return;
  }

  // Firebase is already initialized by the time this is called.
  // Just log in debug — the OS notification tray handles display.
  if (kDebugMode) {
    AppLogger.i(
      'Background message: ${message.messageId} — ${message.notification?.title}',
      tag: 'FCM',
    );
  }
}

/// Service that owns the full FCM lifecycle:
/// - Requesting permission (iOS)
/// - Registering the Firebase Installation ID (FID) with the backend
/// - Handling foreground messages (snackbar)
/// - Handling notification taps (navigation)
/// - Unregistering the device on logout
///
/// Push target: since `firebase_messaging` 17 the app sends the FID
/// (`{ token: fid, kind: 'fid' }`), not the legacy FCM registration token.
class PushNotificationService {
  static const _tag = 'PushNotificationService';

  /// Last value registered with the backend: the FID (kind `fid`) or, for
  /// installs that predate the FID migration, the legacy FCM token.
  static const _tokenPrefKey = 'fcm_registered_token';

  /// Kind of the value stored in [_tokenPrefKey]: `fid` or `token`. Absent
  /// means `token` (written before the FID migration).
  static const _kindPrefKey = 'fcm_registered_kind';
  static const _kindFid = 'fid';
  static const _kindToken = 'token';

  /// ID del registro devuelto por el backend al registrar el token.
  /// Necesario para el DELETE /users/me/fcm-tokens/:tokenId.
  static const _tokenIdPrefKey = 'fcm_registered_token_id';

  final Dio _dio;

  /// Seam over the FCM token lifecycle (register / unregister / FID streams).
  final FcmRegistrar _registrar;
  final _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  /// Riverpod Ref — used to read/mutate notification providers from FCM events.
  final Ref _ref;

  /// Optional navigator key used to show snackbars and navigate on
  /// notification tap. Set this from your MaterialApp's navigatorKey or
  /// from GoRouter's navigatorKey so the service can reach the UI without
  /// needing a BuildContext.
  final GlobalKey<NavigatorState>? navigatorKey;

  PushNotificationService({
    required Dio dio,
    required Ref ref,
    this.navigatorKey,
    // ignore: avoid_unused_constructor_parameters
    SharedPreferences? prefs,
    FcmRegistrar? registrar,
  })  : _dio = dio,
        _ref = ref,
        _registrar = registrar ?? const FirebaseFcmRegistrar();

  /// Toques en pushes que el servidor reenvió al tutor en nombre de un menor.
  late final DependentPushTapHandler _dependentTap = DependentPushTapHandler(
    ref: _ref,
    navigatorKey: navigatorKey,
  );

  // ── StreamSubscription references ─────────────────────────────────────────

  StreamSubscription<String>? _registeredSub;

  /// Serializes backend registrations so a re-emitted FID can't race the
  /// previous POST (which would duplicate the request).
  Future<void> _registerChain = Future<void>.value();
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Initialize FCM. Call this AFTER the user is authenticated.
  ///
  /// Safe to call multiple times — `register()` re-emits the same FID through
  /// `onRegistered` and a FID already stored with kind `fid` is not re-sent.
  Future<void> initialize() async {
    AppLogger.i('Inicializando FCM', tag: _tag);

    // Cancel any previous listeners before re-subscribing to prevent
    // duplicate handlers accumulating across login/logout/OAuth cycles.
    await _cancelSubscriptions();

    // Register the background handler first.
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // 1. Request permission (required on iOS; Android 13+ also needs it).
    await _requestPermission();

    // 2. Handle messages arriving while app is in the foreground. Before the
    // registration: waiting for APNS can take several seconds, and a notice
    // that arrived meanwhile was lost.
    _onMessageSub =
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // 3. Handle taps on notifications when app is in background (not terminated).
    _onMessageOpenedAppSub =
        FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    // 4. Handle tap on notification that launched the app from terminated state.
    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      // Defer navigation until the widget tree is fully built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleNotificationTap(initialMessage);
      });
    }

    // 5. Listen for the FID and ask Firebase to register this instance.
    await _startRegistration();

    AppLogger.i('FCM inicializado correctamente', tag: _tag);
  }

  /// Unregister the device from the backend and from Firebase. Call this on
  /// logout, before the auth tokens are cleared (the DELETE needs the Bearer).
  ///
  /// The backend DELETE is the one that matters; the Firebase `unregister()`
  /// is best-effort and bounded, so it can never block or break the logout.
  Future<void> unregisterToken() async {
    try {
      await _unregisterFromBackend();
    } finally {
      await _unregisterFromFirebase();
    }
  }

  Future<void> _unregisterFromBackend() async {
    final token = await _secureStorage.read(key: _tokenPrefKey);
    final tokenId = await _secureStorage.read(key: _tokenIdPrefKey);

    if ((token == null || token.isEmpty) &&
        (tokenId == null || tokenId.isEmpty)) {
      AppLogger.i(
        'No hay token FCM registrado, saltando unregister',
        tag: _tag,
      );
      return;
    }

    try {
      AppLogger.i('Desregistrando token FCM del backend', tag: _tag);

      // Se ejecuta al cerrar sesión: también con la autorización de la caché
      // (sesión restaurada sin red), si no el token quedaría registrado en el
      // servidor. No es una acción de negocio, así que se exime del
      // `AuthorizationStaleInterceptor`.
      final options = Options(extra: {kAllowWhileAuthorizationStale: true});
      if (tokenId != null && tokenId.isNotEmpty) {
        // Ruta preferida: DELETE /users/me/fcm-tokens/:tokenId
        await _dio.delete('/users/me/fcm-tokens/$tokenId', options: options);
      } else if (token != null && token.isNotEmpty) {
        // Fallback para tokens registrados antes de persistir el ID:
        // DELETE /fcm-tokens/by-token con el token en el body.
        await _dio.delete(
          '/fcm-tokens/by-token',
          data: {'token': token},
          options: options,
        );
      }

      await _clearStoredRegistration();
      AppLogger.i('Token FCM desregistrado', tag: _tag);
    } on DioException catch (e) {
      // Non-critical: a stale token in the backend won't cause harm.
      AppLogger.w(
        'Error al desregistrar token FCM (${e.response?.statusCode})',
        tag: _tag,
        error: e,
      );
      // Still remove locally so we don't keep retrying a bad token.
      await _clearStoredRegistration();
    } catch (e) {
      AppLogger.w('Error inesperado al desregistrar token',
          tag: _tag, error: e);
      await _clearStoredRegistration();
    }
  }

  Future<void> _clearStoredRegistration() async {
    await _secureStorage.delete(key: _tokenPrefKey);
    await _secureStorage.delete(key: _tokenIdPrefKey);
    await _secureStorage.delete(key: _kindPrefKey);
  }

  /// Best-effort `unregister()` against Firebase. Network call: bounded so a
  /// stalled connection can't hold the logout / "deleting account" UI.
  Future<void> _unregisterFromFirebase() async {
    try {
      await _registrar.unregister().timeout(const Duration(seconds: 3));
    } catch (e) {
      AppLogger.w('Error al desregistrar el dispositivo en Firebase',
          tag: _tag, error: e);
    }
  }

  /// Limpieza solo local del registro push, sin llamar al backend. Para cuando
  /// la cuenta acaba de borrarse: la cascada del servidor ya desactivó sus
  /// tokens FCM y la sesión ya no existe, así que un `DELETE` fallaría con 401
  /// y dispararía el cierre de sesión del interceptor a mitad de la UI.
  ///
  /// Borra el FID/token, el id y el tipo guardados, cancela las suscripciones y
  /// pide a Firebase que desregistre la instancia (`unregister()`, best-effort).
  Future<void> clearLocalRegistration() async {
    try {
      await _clearStoredRegistration();
    } catch (e) {
      AppLogger.w('Error al borrar el token FCM local', tag: _tag, error: e);
    }
    await _cancelSubscriptions();
    await _unregisterFromFirebase();
  }

  /// Cancels all active stream subscriptions and releases resources.
  ///
  /// Call this on logout so listeners accumulated across sessions are cleaned up.
  Future<void> dispose() async {
    await _cancelSubscriptions();
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  Future<void> _cancelSubscriptions() async {
    await _registeredSub?.cancel();
    _registeredSub = null;
    await _onMessageSub?.cancel();
    _onMessageSub = null;
    await _onMessageOpenedAppSub?.cancel();
    _onMessageOpenedAppSub = null;
  }

  /// Listens for the FID BEFORE calling register() so no emission is missed
  /// (register() re-emits the current FID on every call), then registers.
  ///
  /// On iOS the APNS token is resolved asynchronously by the OS and may not be
  /// available right after permission is granted. Strategy: wait for APNS with
  /// a short retry loop; if it never arrives within the deadline, log a warning
  /// and skip — the next initialize() retries and the onRegistered listener
  /// still catches a late emission.
  Future<void> _startRegistration() async {
    _registeredSub = _registrar.onRegistered.listen(
      (fid) {
        AppLogger.i('FID de FCM emitido, registrando', tag: _tag);
        _enqueueFidRegistration(fid);
      },
      onError: (Object e) {
        AppLogger.w('Error en onRegistered', tag: _tag, error: e);
      },
    );
    await _registerWithFirebaseSafely();
  }

  @visibleForTesting
  Future<void> startRegistrationForTesting() async {
    await _cancelSubscriptions();
    await _startRegistration();
  }

  /// Completes when every queued FID registration has finished.
  @visibleForTesting
  Future<void> get registrationIdleForTesting => _registerChain;

  /// Registers this app instance with FCM in a crash-safe way.
  ///
  /// On iOS, Firebase still needs the APNS token before it can register, even
  /// for FIDs. That handshake is asynchronous and can lag several seconds after
  /// the permission prompt, especially on first launch or after reinstall.
  ///
  /// This method:
  ///  1. On iOS only — polls [FcmRegistrar.getAPNSToken] up to
  ///     [_apnsMaxRetries] times with [_apnsRetryDelay] between attempts.
  ///  2. Wraps [FcmRegistrar.register] in a try-catch on all platforms.
  ///  3. Returns without throwing if the APNS token never arrives; the FID is
  ///     delivered through `onRegistered` and sent by
  ///     [_enqueueFidRegistration].
  static const int _apnsMaxRetries = 5;
  static const Duration _apnsRetryDelay = Duration(seconds: 2);

  /// Returns true when the app is running inside the iOS Simulator.
  ///
  /// The Simulator never delivers an APNS token — this is an Apple OS
  /// limitation that cannot be worked around. Detecting it early avoids
  /// the full retry wait on every dev launch.
  ///
  /// Detection strategy: `SIMULATOR_DEVICE_NAME` is always set in the
  /// process environment when running inside Xcode Simulator, and is
  /// never present on real hardware or Android.
  bool get _isIOSSimulator =>
      Platform.isIOS &&
      Platform.environment.containsKey('SIMULATOR_DEVICE_NAME');

  Future<void> _registerWithFirebaseSafely() async {
    if (Platform.isIOS) {
      // iOS Simulator never provides an APNS token — bail out immediately
      // so we don't waste 10 s on every dev launch.
      if (_isIOSSimulator) {
        AppLogger.i(
          'Push notifications no disponibles en iOS Simulator. '
          'Usa un dispositivo físico para probar FCM.',
          tag: _tag,
        );
        return;
      }

      String? apnsToken;
      for (var attempt = 1; attempt <= _apnsMaxRetries; attempt++) {
        apnsToken = await _registrar.getAPNSToken();
        if (apnsToken != null) {
          AppLogger.i(
            'APNS token disponible (intento $attempt)',
            tag: _tag,
          );
          break;
        }
        AppLogger.w(
          'APNS token no disponible aún (intento $attempt/$_apnsMaxRetries), '
          'reintentando en ${_apnsRetryDelay.inSeconds}s…',
          tag: _tag,
        );
        await Future<void>.delayed(_apnsRetryDelay);
      }

      if (apnsToken == null) {
        AppLogger.w(
          'APNS token no llegó tras $_apnsMaxRetries intentos. '
          'El FID se registrará en el próximo initialize() o vía onRegistered.',
          tag: _tag,
        );
        return;
      }
    }

    try {
      // The FID arrives through onRegistered (listener set in initialize()).
      await _registrar.register();
    } catch (e) {
      // Non-fatal: the next initialize() retries.
      AppLogger.w(
        'No se pudo registrar la instancia en FCM ahora.',
        tag: _tag,
        error: e,
      );
    }
  }

  /// The explanation on screen; a second [initialize] waits for the same one.
  Future<void>? _permissionReason;

  /// Says what the notices are for before the system asks: iOS only lets the
  /// app ask once.
  Future<void> _explainPermission() {
    final context = navigatorKey?.currentContext;
    if (context == null) return Future.value();
    return _permissionReason ??= SacDialog.present<void>(
      context,
      barrierDismissible: false,
      builder: (dialogContext) => SacDialog(
        icon: HugeIcons.strokeRoundedNotification01,
        title: 'notifications.permission.title'.tr(),
        content: 'notifications.permission.body'.tr(),
        actions: [
          SacDialogAction(
            label: 'notifications.permission.continue'.tr(),
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      ),
    ).whenComplete(() => _permissionReason = null);
  }

  Future<void> _requestPermission() async {
    final settings = await FirebaseMessaging.instance.getNotificationSettings();

    // If already determined, don't re-prompt.
    if (settings.authorizationStatus != AuthorizationStatus.notDetermined) {
      AppLogger.i(
        'Permiso FCM ya determinado: ${settings.authorizationStatus.name}',
        tag: _tag,
      );
      return;
    }

    await _explainPermission();
    final result = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    AppLogger.i(
      'Permiso FCM solicitado: ${result.authorizationStatus.name}',
      tag: _tag,
    );
  }

  /// Queues the FID so registrations run one at a time.
  void _enqueueFidRegistration(String fid) {
    _registerChain = _registerChain
        .then((_) => _registerFidWithBackend(fid))
        .catchError((Object e) {
      AppLogger.w('Error inesperado al registrar el FID', tag: _tag, error: e);
    });
  }

  Future<void> _registerFidWithBackend(String fid) async {
    // El dispositivo y sus notificaciones son del tutor: nunca se registra
    // mientras se actúa por un dependiente (FP-49). register() re-emite el
    // FID en el próximo initialize(), al salir de actuar.
    if (_ref.read(actingForSessionProvider).isActing) {
      AppLogger.i('FID no registrado: se actúa por un dependiente', tag: _tag);
      return;
    }

    final savedToken = await _secureStorage.read(key: _tokenPrefKey);
    final savedKind =
        await _secureStorage.read(key: _kindPrefKey) ?? _kindToken;

    // Avoid re-registering the same FID unnecessarily.
    if (savedToken == fid && savedKind == _kindFid) {
      AppLogger.i('FID de FCM ya registrado, sin cambios', tag: _tag);
      return;
    }

    // Previous registration to remove once the new FID is in: a legacy token
    // (pre-FID install) or an older FID that rotated.
    final savedId = await _secureStorage.read(key: _tokenIdPrefKey);
    final hadPrevious = savedToken != fid &&
        ((savedToken != null && savedToken.isNotEmpty) ||
            (savedId != null && savedId.isNotEmpty));

    try {
      AppLogger.i('Registrando FID de FCM en backend', tag: _tag);
      final response = await _dio.post(
        '/users/me/fcm-tokens',
        data: {'token': fid, 'kind': _kindFid},
      );

      // Persistir el FID localmente.
      await _secureStorage.write(key: _tokenPrefKey, value: fid);
      await _secureStorage.write(key: _kindPrefKey, value: _kindFid);

      // El backend devuelve el ID del registro — persiste para poder hacer DELETE
      // por ID al desregistrar (más confiable que buscar por valor).
      final responseData = response.data;
      final tokenId = responseData is Map<String, dynamic>
          ? (responseData['fcm_token_id'] as dynamic)?.toString() ??
              (responseData['id'] as dynamic)?.toString() ??
              (responseData['data'] is Map<String, dynamic>
                  ? ((responseData['data']['fcm_token_id'] as dynamic)
                          ?.toString() ??
                      (responseData['data']['id'] as dynamic)?.toString())
                  : null)
          : null;

      if (tokenId != null && tokenId.isNotEmpty) {
        await _secureStorage.write(key: _tokenIdPrefKey, value: tokenId);
        AppLogger.i('FID de FCM registrado exitosamente (id=$tokenId)',
            tag: _tag);
      } else {
        // Sin id nuevo no se deja el id del registro anterior apuntando al FID.
        await _secureStorage.delete(key: _tokenIdPrefKey);
        AppLogger.i('FID de FCM registrado exitosamente (sin id en respuesta)',
            tag: _tag);
      }

      if (hadPrevious) {
        await _removePreviousRegistration(
          token: savedToken,
          tokenId: savedId,
          newTokenId: tokenId,
        );
      }
    } on DioException catch (e) {
      AppLogger.w(
        'Error al registrar FID de FCM (${e.response?.statusCode})',
        tag: _tag,
        error: e,
      );
    } catch (e) {
      AppLogger.w('Error inesperado al registrar FID', tag: _tag, error: e);
    }
  }

  /// Borra en el backend el registro anterior (token FCM legacy o un FID que
  /// rotó) una vez que el FID nuevo quedó registrado, para que la fila vieja no
  /// siga acumulándose. Best-effort.
  Future<void> _removePreviousRegistration({
    required String? token,
    required String? tokenId,
    required String? newTokenId,
  }) async {
    try {
      if (tokenId != null && tokenId.isNotEmpty) {
        // Si el backend reutilizó la misma fila, borrarla mataría el FID.
        if (tokenId == newTokenId) return;
        await _dio.delete('/users/me/fcm-tokens/$tokenId');
      } else if (token != null && token.isNotEmpty) {
        await _dio.delete('/fcm-tokens/by-token', data: {'token': token});
      }
      AppLogger.i('Registro FCM anterior desregistrado', tag: _tag);
    } catch (e) {
      AppLogger.w('No se pudo desregistrar el registro FCM anterior',
          tag: _tag, error: e);
    }
  }

  void _handleForegroundMessage(RemoteMessage message) {
    AppLogger.i(
      'Mensaje FCM en foreground: ${message.notification?.title}',
      tag: _tag,
    );

    // cache_invalidate data messages are intercepted BEFORE the notification-null
    // guard because they intentionally carry no notification payload.
    // They are handled silently — no inbox entry, no badge, no snackbar. The
    // handler decides what to process: `authorization` always, the club
    // resources only behind their feature flag.
    if (message.data['type'] == 'cache_invalidate') {
      RealtimeInvalidationHandler.handleForeground(
        message,
        RealtimeRef.fromRef(_ref),
      );
      return;
    }

    // El contador, la bandeja y los avisos propios (logros, maestrías) son los
    // del PERFIL QUE SE ESTÁ VIENDO. Un push solo los toca si su destinatario es
    // ese perfil (S2): el reenviado al tutor en nombre de un menor ("Ana · ...")
    // vive en la bandeja del MENOR, y el propio del tutor, mientras se actúa
    // por Ana, no es de Ana. En ambos casos solo se muestra el aviso etiquetado
    // y, al tocarlo, se decide el perfil (FP-64).
    final belongsToCurrentProfile = _belongsToCurrentProfile(message.data);

    final type = message.data['type'] as String?;
    // A reviewer decided: the cached list still says «under review».
    if (belongsToCurrentProfile &&
        type == 'validation' &&
        message.data['entity_type'] == 'honor') {
      refreshHonorsUnderReview(
        read: _ref.read,
        invalidate: _ref.invalidate,
        exists: _ref.exists,
      );
    }
    if (belongsToCurrentProfile && type == 'achievement_unlocked') {
      _handleAchievementUnlockedForeground(message);
      return;
    }
    if (belongsToCurrentProfile && type == 'master_honor_changed') {
      _handleMasterHonorChangedForeground(message);
      return;
    }

    final notification = message.notification;
    if (notification == null) return;

    if (belongsToCurrentProfile) {
      // Increment unread count optimistically and refresh inbox if it is alive.
      _ref.read(unreadNotificationsCountProvider.notifier).increment();
      _ref.invalidate(notificationsInboxProvider);
    }

    final context = navigatorKey?.currentContext;
    if (context == null) return;

    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final sourceHint = _foregroundSourceHint(message);

    messenger.showSnackBar(
      SnackBar(
        key: const Key('foreground-notification-banner'),
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
        padding: EdgeInsets.zero,
        elevation: 0,
        backgroundColor: Colors.transparent,
        dismissDirection: DismissDirection.horizontal,
        content: _ForegroundNotificationBanner(
          title: notification.title ??
              tr('notifications.foreground.fallback_title'),
          body: notification.body,
          source: sourceHint,
          onTap: () {
            messenger.hideCurrentSnackBar();
            _handleNotificationTap(message);
          },
        ),
      ),
    );
  }

  /// `true` si el destinatario del push es el perfil que se ve ahora: el tutor
  /// (push sin `dependent_user_id` y sin actuar) o el menor por el que se actúa
  /// (`dependent_user_id` igual al de la sesión).
  bool _belongsToCurrentProfile(Map<String, dynamic> data) {
    // Un teléfono vinculado no tiene otros perfiles: todo lo que le llega es
    // suyo, aunque el push traiga `dependent_user_id` (el niño es el menor).
    if (_isDeviceMode) return true;
    final recipient = DependentPushTapHandler.dependentIdOf(data);
    return recipient == _ref.read(actingForSessionProvider).dependentUserId;
  }

  @visibleForTesting
  void handleForegroundMessageForTesting(RemoteMessage message) {
    _handleForegroundMessage(message);
  }

  @visibleForTesting
  void handleNotificationTapForTesting(RemoteMessage message) {
    _handleNotificationTap(message);
  }

  @visibleForTesting
  String achievementRouteForTesting(Map<String, dynamic> data) {
    return _achievementUnlockedRoute(data);
  }

  @visibleForTesting
  String masterHonorChangedRouteForTesting(Map<String, dynamic> data) {
    return _masterHonorsNotificationRoute();
  }

  @visibleForTesting
  bool usesGoNavigationForTesting(String route) {
    return _shouldUseGoNavigation(route);
  }

  void _handleAchievementUnlockedForeground(RemoteMessage message) {
    final data = message.data;

    _ref.read(unreadNotificationsCountProvider.notifier).increment();
    _ref.invalidate(notificationsInboxProvider);
    _ref.invalidate(userAchievementsProvider);

    final context = navigatorKey?.currentContext;
    if (context == null) return;

    final achievementName = _achievementNameFromMessage(message);
    final tier = data['tier'] as String?;
    final tierLabel = AchievementTier.fromString(tier).displayName;
    final points = int.tryParse(data['points']?.toString() ?? '');

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        key: const Key('achievement-unlocked-snackbar'),
        duration: const Duration(seconds: 6),
        // With an action, a SnackBar stays forever unless told otherwise.
        persist: false,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        backgroundColor: AppColors.darkSurface,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLG),
          side: BorderSide(
            color: _achievementTierColor(tier).withValues(alpha: 0.72),
            width: 1.2,
          ),
        ),
        content: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _achievementTierColor(tier).withValues(alpha: 0.16),
                border: Border.all(
                  color: _achievementTierColor(tier),
                  width: 1.4,
                ),
              ),
              child: Semantics(
                label: tr('notifications.foreground.achievement_title'),
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedAward01,
                  color: _achievementTierColor(tier),
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('notifications.foreground.achievement_title'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    achievementName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.darkText),
                  ),
                  if (tierLabel.isNotEmpty || points != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (tierLabel.isNotEmpty) tierLabel,
                        if (points != null)
                          'achievements.views.detail_points'
                              .plural(points, name: 'points'),
                      ].join(' · '),
                      style: TextStyle(
                        color: _achievementTierColor(tier),
                        fontSize: SacFontSize.bodySmall,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: tr('notifications.foreground.achievement_view'),
          textColor: _achievementTierColor(tier),
          onPressed: () => _pushRoute(_achievementUnlockedRoute(data)),
        ),
      ),
    );
  }

  void _handleMasterHonorChangedForeground(RemoteMessage message) {
    final data = message.data;
    final transition = _parseMasterHonorTransition(data['transition']);
    final honorNames = _parseMasterHonorNames(data['master_honor_names']);

    _ref.read(unreadNotificationsCountProvider.notifier).increment();
    _ref.invalidate(notificationsInboxProvider);
    _ref.read(masterHonorsInvalidationProvider)();

    if (transition == null || honorNames.isEmpty) {
      AppLogger.w(
        'No se pudo parsear notificación master_honor_changed',
        tag: _tag,
      );
      return;
    }

    _ref.read(masterHonorModalQueueProvider.notifier).enqueue(
          MasterHonorModalEvent(
            transition: transition,
            masterHonorIds: _parseMasterHonorIds(data['master_honor_ids']),
            masterHonorNames: honorNames,
          ),
        );
    _processMasterHonorModalQueue();
  }

  void _processMasterHonorModalQueue() {
    final context = navigatorKey?.currentContext;
    if (context == null) return;

    final queueState = _ref.read(masterHonorModalQueueProvider);
    if (queueState.isShowingModal) return;

    final nextEvent =
        _ref.read(masterHonorModalQueueProvider.notifier).peekNext();
    if (nextEvent == null) return;

    _ref.read(masterHonorModalQueueProvider.notifier).markModalStarted();

    if (!context.mounted) {
      _discardCurrentMasterHonorModalEvent();
      return;
    }

    try {
      showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => MasterHonorChangeModal(
          event: nextEvent,
          onConfirm: () {
            if (dialogContext.mounted) {
              Navigator.of(dialogContext).pop();
            }
          },
        ),
      ).then((_) {
        final notifier = _ref.read(masterHonorModalQueueProvider.notifier);
        notifier.removeFirst();
        notifier.markModalFinished();
        _processMasterHonorModalQueue();
      });
    } catch (error) {
      AppLogger.w(
        'No fue posible mostrar el modal de maestrías en foreground',
        tag: _tag,
        error: error,
      );
      _discardCurrentMasterHonorModalEvent();
    }
  }

  void _discardCurrentMasterHonorModalEvent() {
    final notifier = _ref.read(masterHonorModalQueueProvider.notifier);
    notifier.removeFirst();
    notifier.markModalFinished();
  }

  MasterHonorChangeTransition? _parseMasterHonorTransition(
      dynamic rawTransition) {
    final transition = rawTransition?.toString().toLowerCase();
    return switch (transition) {
      'awarded' => MasterHonorChangeTransition.awarded,
      'recovered' => MasterHonorChangeTransition.recovered,
      'not_current' => MasterHonorChangeTransition.notCurrent,
      _ => null,
    };
  }

  List<String> _parseMasterHonorIds(dynamic rawIds) {
    final ids = rawIds?.toString().trim();
    if (ids == null || ids.isEmpty) return const [];

    return ids
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  List<String> _parseMasterHonorNames(dynamic rawNames) {
    final names = rawNames?.toString().trim();
    if (names == null || names.isEmpty) return const [];

    return names
        .split('|')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  String _masterHonorsNotificationRoute() {
    return _ref.read(masterHonorsNotificationTapRouteProvider);
  }

  String _achievementNameFromMessage(RemoteMessage message) {
    final fromData = message.data['achievement_name'] as String?;
    if (fromData != null && fromData.trim().isNotEmpty) {
      return fromData.trim();
    }

    final body = message.notification?.body;
    if (body != null && body.trim().isNotEmpty) {
      return body
          .replaceFirst(
              RegExp(r'^(Completaste:|Sumaste un nuevo logro:)\s*'), '')
          .trim();
    }

    return 'Nuevo logro';
  }

  String _achievementUnlockedRoute(Map<String, dynamic> data) {
    final achievementId = _parseInt(data['achievement_id']);
    if (achievementId == null) return RouteNames.homeAchievements;
    return RouteNames.achievementDetailPath(achievementId);
  }

  Color _achievementTierColor(String? tier) {
    switch (tier?.toUpperCase()) {
      case 'DIAMOND':
        return PushBannerTokens.tierDiamond;
      case 'PLATINUM':
        return PushBannerTokens.tierPlatinum;
      case 'GOLD':
        return PushBannerTokens.tierGold;
      case 'SILVER':
        return PushBannerTokens.tierSilver;
      case 'BRONZE':
        return PushBannerTokens.tierBronze;
      default:
        return PushBannerTokens.tierGold;
    }
  }

  String? _foregroundSourceHint(RemoteMessage message) {
    final explicitSource = message.data['source']?.toString().trim();
    if (explicitSource != null && explicitSource.isNotEmpty) {
      return explicitSource;
    }

    final type = message.data['type']?.toString().trim().toLowerCase();
    return switch (type) {
      'activity' || 'activity_reminder' => 'activities:foreground',
      'validation' => 'validation:foreground',
      'transfer' || 'assignment' => 'requests:foreground',
      'membership_request_created' => 'membership_requests:new_request',
      consentFormUploadedPushType => consentFormUploadedSource,
      transferRequestCreatedPushType => transferRequestCreatedSource,
      'investiture' => 'investiture:foreground',
      'member_of_month' ||
      'member_of_month_director' =>
        'units:member_of_month',
      'monthly_report' ||
      'monthly_report_reminder' =>
        'monthly_reports:reminder',
      financesReminderPushType => financesReminderSource,
      insuranceDeadlineReminderPushType =>
        insuranceDeadlineReminderSourcePrefix,
      'insurance_deadline_summary' => 'insurance:deadline_summary',
      _ => type,
    };
  }

  // ── Notification route allowlist ─────────────────────────────────────────

  /// Static shell branch routes that must switch tabs instead of stacking a page.
  static const Set<String> _goNavigationRoutes = {
    // Pantalla de estado del adolescente sin tutor: es su inicio, se reemplaza.
    RouteNames.teenPendingHome,
    RouteNames.homeDashboard,
    RouteNames.homeClasses,
    RouteNames.homeActivities,
    RouteNames.homeProfile,
    RouteNames.homeMembers,
    RouteNames.homeMemberRequests,
    RouteNames.homeClub,
    RouteNames.homeEvidences,
    RouteNames.homeFinances,
    RouteNames.homeUnits,
    RouteNames.homeInsurance,
    RouteNames.homeInventory,
    RouteNames.homeResources,
    RouteNames.homeHonors,
    RouteNames.homeCertifications,
    RouteNames.homeCamporees,
    RouteNames.homeAchievements,
  };

  /// Static routes (no path parameters) that a push notification payload is
  /// allowed to navigate to. Any route NOT in this set (or not matching one
  /// of [_allowedParametricRoutePatterns]) is silently dropped.
  ///
  /// SECURITY: never navigate to an arbitrary route received from a remote
  /// message without validating it first. A compromised or malformed
  /// notification could otherwise push sensitive or unintended screens.
  static const Set<String> _allowedStaticRoutes = {
    // Primary tabs
    RouteNames.homeDashboard,
    RouteNames.homeClasses,
    RouteNames.homeActivities,
    RouteNames.homeProfile,
    // Quick-access modules
    RouteNames.homeMembers,
    RouteNames.homeClub,
    RouteNames.homeEvidences,
    RouteNames.homeFinances,
    RouteNames.homeUnits,
    RouteNames.homeInsurance,
    RouteNames.homeInventory,
    RouteNames.homeResources,
    RouteNames.homeHonors,
    RouteNames.homeCertifications,
    RouteNames.homeCamporees,
    RouteNames.homeAchievements,
    // Other top-level destinations
    RouteNames.transferRequests,
    RouteNames.notificationsInbox,
    RouteNames.roleAssignments,
    RouteNames.coordinator,
    RouteNames.coordinatorSla,
    RouteNames.coordinatorEvidenceReview,
  };

  // ── Notification type handlers ───────────────────���───────────────────────

  /// Notification types that require custom navigation logic beyond simple
  /// route pushing. These types are resolved by [_handleTypedNotification].
  static const Set<String> _handledNotificationTypes = {
    'member_of_month',
    'member_of_month_director',
    'achievement_unlocked',
    'master_honor_changed',
    'investiture_result',
    membershipRequestPushType,
    consentFormUploadedPushType,
    transferRequestCreatedPushType,
  };

  /// RegExp patterns for routes that carry path parameters.
  ///
  /// Each pattern must match the entire route string (anchored with ^ and $).
  /// Only add patterns for routes whose parameter values can safely come from
  /// a server-controlled push payload (i.e., no client-side secret IDs).
  static final List<RegExp> _allowedParametricRoutePatterns = [
    // /camporee/<integer>
    RegExp(r'^/camporee/\d+$'),
    // /camporee/<integer>/members
    RegExp(r'^/camporee/\d+/members$'),
    // /class/<integer>
    RegExp(r'^/class/\d+$'),
    // /honor/<integer>
    RegExp(r'^/honor/\d+$'),
    // /achievement/<integer>
    RegExp(r'^/achievement/\d+$'),
    // /certification/<integer>
    RegExp(r'^/certification/\d+$'),
    // /club/<alphanumeric slug or UUID>
    RegExp(r'^/club/[\w\-]+$'),
    // /transfer/<uuid-or-id>
    RegExp(r'^/transfer/[A-Za-z0-9-]+$'),
    // /units/member-of-month/<clubId>/<sectionId>
    RegExp(r'^/units/member-of-month/\d+/\d+$'),
    // /certificate-import/<uuid>/status
    RegExp(
      r'^/certificate-import/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/status$',
    ),
    // /notifications (already static, included for completeness via parametric path)
  ];

  /// Returns true when [route] is safe to navigate to from a notification.
  bool _isAllowedRoute(String route) {
    if (_allowedStaticRoutes.contains(route)) return true;
    for (final pattern in _allowedParametricRoutePatterns) {
      if (pattern.hasMatch(route)) return true;
    }
    return false;
  }

  bool _shouldUseGoNavigation(String route) {
    return _goNavigationRoutes.contains(route);
  }

  void _pushRoute(String route, {bool skipIfCurrent = false}) {
    final context = navigatorKey?.currentContext;
    if (context == null) {
      AppLogger.w(
        'No hay BuildContext disponible para navegar desde push notification',
        tag: _tag,
      );
      return;
    }

    final router = GoRouter.maybeOf(context);
    if (router == null) {
      AppLogger.w(
        'No hay GoRouter disponible para navegar desde push notification',
        tag: _tag,
      );
      return;
    }

    // Mientras la sesión o el arranque cargan, el router está en splash y su
    // redirect descartaría este destino. Se guarda y el router lo entrega
    // cuando la sesión está lista (y solo si la política del modo lo permite).
    final location = currentRouterLocation(router);
    if (location == null || location == RouteNames.splash) {
      _ref.read(pendingNavigationProvider.notifier).state = PendingNavigation(
        route: route,
        replace: _shouldUseGoNavigation(route),
      );
      return;
    }

    // Ya se está en esa pantalla (p. ej. el detalle del menor): empujarla otra
    // vez apilaría un duplicado y un deep link a la ruta vigente no reconstruye
    // la vista. Quien llama ya refrescó los datos.
    if (skipIfCurrent && location == route) return;

    if (isDashboardDrillIn(route)) {
      unawaited(openDashboardDrillIn(router, route));
      return;
    }

    if (_shouldUseGoNavigation(route)) {
      router.go(route);
      return;
    }

    router.push(route);
  }

  /// ¿Esta instalación es el teléfono vinculado de un menor?
  bool get _isDeviceMode =>
      _ref.read(sessionModeProvider) == SessionMode.device;

  void _handleNotificationTap(RemoteMessage message) {
    AppLogger.i(
      'Notificación tapeada',
      tag: _tag,
    );

    // Teléfono vinculado: sin cambio de perfil ni dependientes. Solo se abre una
    // pantalla del dispositivo (el router descarta cualquier otra).
    if (_isDeviceMode) {
      _pushRoute(deviceRouteForPush(message.data));
      return;
    }

    // Un push de familia o de un menor necesita saber QUIÉN es la sesión (modo
    // de la cuenta): en un arranque en frío se espera a que cargue.
    final data = message.data;
    final needsSession = familyPushKindOf(data) != null ||
        DependentPushTapHandler.dependentIdOf(data) != null ||
        isMembershipRequestPushType(data['type']?.toString()) ||
        isClubEnrollmentReviewedPushType(data['type']?.toString()) ||
        isFinancesReminderPushType(data['type']?.toString()) ||
        isInsuranceDeadlineReminderPushType(data['type']?.toString());
    if (!needsSession) {
      _dispatchTap(data, null);
      return;
    }
    final auth = _ref.read(authNotifierProvider);
    if (auth.isLoading) {
      unawaited(
        _dependentTap.awaitSession().then((user) => _dispatchTap(data, user)),
      );
      return;
    }
    _dispatchTap(data, auth.value);
  }

  /// Despacha el toque según el modo de la sesión ([user] solo viene resuelto
  /// para los pushes que lo necesitan).
  void _dispatchTap(Map<String, dynamic> data, UserEntity? user) {
    final family = familyPushKindOf(data);
    if (family != null) {
      if (user == null) return; // sin sesión: el router lleva al login
      final target = familyPushTarget(kind: family, data: data, user: user);
      if (target == null) return;
      _openFamilyTarget(target);
      return;
    }

    // Resultado de la inscripción anual: asunto del personal del club. No se
    // abre actuando por un menor ni con cuenta limitada, y NO se sale de actuar
    // para llegar a él (no es del menor ni del tutor en ese momento).
    if (isClubEnrollmentReviewedPushType(data['type']?.toString())) {
      final route = enrollmentReviewedRouteFor(
        user,
        acting: _ref.read(actingForSessionProvider).isActing,
      );
      if (route == null) return;
      // Si ya está en el inicio no se reconstruye sola: se relee el estado.
      _ref.invalidate(currentEnrollmentProvider);
      _pushRoute(route, skipIfCurrent: true);
      return;
    }

    // Recordatorio de finanzas: asunto del personal del club, igual que la
    // inscripción (no se abre actuando por un menor ni con cuenta limitada).
    if (isFinancesReminderPushType(data['type']?.toString())) {
      unawaited(
        _openSectionReminder(
          routeFor: financesReminderRouteFor,
          clubSectionId: _parseInt(data['club_section_id']),
          // Si ya está en Finanzas no se reconstruye sola: se relee lo que
          // muestra.
          refresh: () => invalidateFinanceData(_ref.invalidate),
        ),
      );
      return;
    }

    // Recordatorio de la fecha límite de seguros: mismo criterio que el de
    // finanzas. El resumen del campo local (`insurance_deadline_summary`) no
    // tiene ruta y cae al comportamiento por defecto.
    if (isInsuranceDeadlineReminderPushType(data['type']?.toString())) {
      unawaited(
        _openSectionReminder(
          routeFor: insuranceReminderRouteFor,
          clubSectionId: _parseInt(data['club_section_id']),
          // Si ya está en Seguros no se reconstruye sola: se relee lo que
          // muestra.
          refresh: () => _ref.invalidate(insuranceOverviewProvider),
        ),
      );
      return;
    }

    // Push de un menor: antes de navegar se confirma el cambio de perfil, pero
    // SOLO a quien puede actuar por un menor. Un adolescente o una cuenta
    // restringida ignoran `dependent_user_id`.
    final dependentId = DependentPushTapHandler.dependentIdOf(data);
    if (dependentId != null && mayConfirmProfileSwitch(user)) {
      unawaited(
        _dependentTap.handle(
          dependentId,
          onReady: () => _openDependentNotificationTarget(data),
        ),
      );
      return;
    }

    // Push propio del tutor tocado mientras actúa por un menor: se sale primero
    // a su perfil; si no, el destino se abriría DENTRO del perfil del menor.
    if (_ref.read(actingForSessionProvider).isActing) {
      unawaited(_exitActingThenRoute(data));
      return;
    }

    _routeNotificationTap(data);
  }

  /// Abre el destino de un push de familia. El detalle del menor solo existe en
  /// el perfil del tutor: si se actúa por un menor se sale de él primero.
  void _openFamilyTarget(FamilyPushTarget target) {
    if (target.needsGuardianProfile &&
        _ref.read(actingForSessionProvider).isActing) {
      unawaited(_exitActingThenOpen(target));
      return;
    }
    _deliverFamilyTarget(target);
  }

  Future<void> _exitActingThenOpen(FamilyPushTarget target) async {
    try {
      await _ref.read(authNotifierProvider.notifier).switchProfile(null);
      await _ref.read(authNotifierProvider.future);
    } catch (e) {
      AppLogger.w('No se pudo salir del perfil antes de abrir el push',
          tag: _tag, error: e);
      return;
    }
    _deliverFamilyTarget(target);
  }

  void _deliverFamilyTarget(FamilyPushTarget target) {
    // Si ya se está en esa pantalla no se reconstruye sola: se relee lo que
    // muestra (el aviso trae justo un cambio ahí).
    _ref.invalidate(dependentsProvider);
    final dependentId = target.dependentId;
    if (dependentId != null) {
      _ref.invalidate(dependentDetailProvider(dependentId));
    }
    if (target.route == RouteNames.teenPendingHome) {
      _ref.invalidate(supervisionStatusProvider);
    }
    _pushRoute(target.route, skipIfCurrent: true);
  }

  Future<void> _exitActingThenRoute(Map<String, dynamic> data) async {
    try {
      await _ref.read(authNotifierProvider.notifier).switchProfile(null);
      // `switchProfile(null)` recarga al tutor: se espera su sesión antes de
      // navegar, o el router mandaría el destino al splash.
      await _ref.read(authNotifierProvider.future);
    } catch (e) {
      AppLogger.w('No se pudo salir del perfil antes de abrir el push',
          tag: _tag, error: e);
      return;
    }
    _routeNotificationTap(data);
  }

  /// Ya se actúa por el menor: va al inicio de su perfil y, encima, al destino
  /// del push (si trae uno permitido).
  void _openDependentNotificationTarget(Map<String, dynamic> data) {
    _pushRoute(RouteNames.homeDashboard);
    _routeNotificationTap(data);
  }

  @visibleForTesting
  Future<void> handleDependentTapForTesting(RemoteMessage message) =>
      _dependentTap.handle(
        DependentPushTapHandler.dependentIdOf(message.data)!,
        onReady: () => _openDependentNotificationTarget(message.data),
      );

  void _routeNotificationTap(Map<String, dynamic> data) {
    // Check for typed notification first (member_of_month, etc.)
    final type = data['type'] as String?;
    if (type != null && _handledNotificationTypes.contains(type)) {
      _handleTypedNotification(type, data);
      return;
    }

    final route = data['route'] as String?;

    if (route == null || route.isEmpty) return;

    // SECURITY: validate the route against the allowlist before navigating.
    // An attacker with access to the FCM project could craft a payload with an
    // arbitrary route string; rejecting unknown routes prevents unintended
    // navigation to sensitive or non-existent screens.
    if (!_isAllowedRoute(route)) {
      AppLogger.w(
        'Ruta de notificación rechazada (no está en el allowlist): "$route"',
        tag: _tag,
      );
      return;
    }

    _pushRoute(route);
  }

  /// Handles notification types that require custom navigation logic.
  ///
  /// Supported types:
  /// - `member_of_month`: navigate to member of month history for the section.
  ///   Payload: `{ type, club_id, section_id, month, year }`
  /// - `member_of_month_director`: navigate to the section award history.
  ///   Payload: `{ type, club_id, section_id, month, year }`
  void _handleTypedNotification(String type, Map<String, dynamic> data) {
    AppLogger.i('Manejando notificación tipada: $type', tag: _tag);

    switch (type) {
      case 'member_of_month':
        // Navigate to member of month history screen using the concrete path.
        final clubId = _parseInt(data['club_id']);
        final sectionId = _parseInt(data['section_id']);
        if (clubId == null || sectionId == null) {
          AppLogger.w(
            'Notificación member_of_month sin club_id/section_id válidos',
            tag: _tag,
          );
          return;
        }
        _pushRoute(
          RouteNames.memberOfMonthHistoryPath(clubId, sectionId),
        );
        return;

      case 'member_of_month_director':
        final directorClubId = _parseInt(data['club_id']);
        final directorSectionId = _parseInt(data['section_id']);
        if (directorClubId != null && directorSectionId != null) {
          _pushRoute(
            RouteNames.memberOfMonthHistoryPath(
              directorClubId,
              directorSectionId,
            ),
          );
          return;
        }
        _pushRoute(RouteNames.homeUnits);
        return;

      case 'achievement_unlocked':
        // Navigate to the achievements screen, optionally deep-linking to
        // the specific achievement detail.
        // Payload: { type, achievement_id, achievement_name }
        _pushRoute(_achievementUnlockedRoute(data));
        return;
      case 'master_honor_changed':
        _pushRoute(_masterHonorsNotificationRoute());
        return;

      case 'investiture_result':
        // Payload: { type, audience: 'person' | 'board', requestId, sectionId,
        // classId? }. La persona puede no traer classId (filas viejas): en ese
        // caso va a su lista de investiduras.
        _pushRoute(investitureResultPushRoute(data));
        return;

      case membershipRequestPushType:
      case consentFormUploadedPushType:
      case transferRequestCreatedPushType:
        // Payload: { type, userId, assignmentId, clubSectionId }. Misma
        // resolución que el toque en la bandeja: Miembros > Solicitudes solo si
        // la sesión puede verlas (cambiando antes a la sección del aviso si el
        // usuario tiene asignación en ella); si no, no hay destino.
        unawaited(_openMembershipRequests(_parseInt(data['clubSectionId'])));
        return;

      default:
        AppLogger.w('Tipo de notificación no manejado: $type', tag: _tag);
    }
  }

  Future<void> _openMembershipRequests(int? clubSectionId) async {
    final String? route;
    try {
      route = await resolveMemberRequestsRoute(
        readUser: () => _ref.read(authNotifierProvider).value,
        switchContext: (assignmentId) async {
          final switched = await _ref
              .read(authNotifierProvider.notifier)
              .switchContext(assignmentId);
          if (switched) _ref.invalidate(dashboardNotifierProvider);
          return switched;
        },
        clubSectionId: clubSectionId,
      );
    } catch (e) {
      AppLogger.w('No se pudo resolver el destino de la solicitud de ingreso',
          tag: _tag, error: e);
      return;
    }
    if (route != null) _pushRoute(route);
  }

  /// Abre el recordatorio de finanzas o seguros de [clubSectionId], cambiando
  /// antes a esa sección si el usuario tiene asignación activa en ella. Sin
  /// destino (cuenta limitada, actuando por un menor) no hace nada.
  Future<void> _openSectionReminder({
    required String? Function(UserEntity? user, {required bool acting})
        routeFor,
    required int? clubSectionId,
    required void Function() refresh,
  }) async {
    final String? route;
    try {
      route = await resolveSectionReminderRoute(
        readUser: () => _ref.read(authNotifierProvider).value,
        acting: _ref.read(actingForSessionProvider).isActing,
        routeFor: routeFor,
        switchContext: (assignmentId) async {
          final switched = await _ref
              .read(authNotifierProvider.notifier)
              .switchContext(assignmentId);
          if (switched) _ref.invalidate(dashboardNotifierProvider);
          return switched;
        },
        clubSectionId: clubSectionId,
      );
    } catch (e) {
      AppLogger.w('No se pudo resolver el destino del recordatorio',
          tag: _tag, error: e);
      return;
    }
    if (route == null) return;
    refresh();
    _pushRoute(route, skipIfCurrent: true);
  }

  static int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  // ── Debug helpers ─────────────────────────────────────────────────────────

  /// Returns the FID (or legacy token) last successfully registered with the
  /// backend.
  Future<String?> get registeredToken =>
      _secureStorage.read(key: _tokenPrefKey);
}

class _ForegroundNotificationBanner extends StatelessWidget {
  final String title;
  final String? body;
  final String? source;
  final VoidCallback onTap;

  const _ForegroundNotificationBanner({
    required this.title,
    required this.body,
    required this.source,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final visual = notificationVisualConfig(
      context: context,
      source: source,
      targetType: NotificationTargetType.unknown,
    );

    return Semantics(
      button: true,
      label: tr('notifications.foreground.open_semantic',
          namedArgs: {'title': title}),
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLG),
        child: SacInkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusLG),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusLG),
              border: Border.all(color: c.borderLight),
              boxShadow: [
                BoxShadow(
                  color: c.shadow.withValues(alpha: 0.16),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                NotificationTypeBadge(
                  type: NotificationTargetType.unknown,
                  source: source,
                  size: 42,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('notifications.foreground.now',
                            namedArgs: {'source': visual.label}),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: visual.iconColor,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: c.text,
                              fontWeight: FontWeight.w800,
                              height: 1.16,
                            ),
                      ),
                      if (body != null && body!.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          body!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: c.textSecondary,
                                    height: 1.32,
                                  ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SacPressable(
                  listenOnly: true,
                  child: TextButton(
                    onPressed: onTap,
                    style: (TextButton.styleFrom(
                      foregroundColor: visual.iconColor,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                      ),
                      backgroundColor: visual.iconColor.withValues(alpha: 0.08),
                    )).copyWith(enableFeedback: false),
                    child: Text(
                      tr('notifications.foreground.view'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
