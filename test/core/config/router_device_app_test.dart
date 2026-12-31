import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/auth/session_mode.dart';
import 'package:sacdia_app/core/config/device_pair_link.dart';
import 'package:sacdia_app/core/config/pending_navigation.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/router.dart';
import 'package:sacdia_app/core/notifications/push_notification_provider.dart';
import 'package:sacdia_app/core/notifications/push_notification_service.dart';
import 'package:sacdia_app/core/providers/app_bootstrap_provider.dart';
import 'package:sacdia_app/core/providers/profile_scope_registry.dart';
import 'package:sacdia_app/core/providers/riverpod_aliases.dart';
import 'package:sacdia_app/features/activities/presentation/providers/activities_providers.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/auth/presentation/providers/profile_scope_purge.dart';
import 'package:sacdia_app/features/classes/presentation/providers/classes_providers.dart';
import 'package:sacdia_app/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:sacdia_app/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:sacdia_app/features/dashboard/presentation/views/dashboard_view.dart';
import 'package:sacdia_app/features/device_mode/presentation/providers/device_connectivity_provider.dart';
import 'package:sacdia_app/features/notifications/presentation/providers/notifications_providers.dart';
import 'package:sacdia_app/features/profile/domain/entities/user_detail.dart';
import 'package:sacdia_app/features/profile/presentation/providers/profile_providers.dart';
import 'package:sacdia_app/providers/dio_provider.dart';
import 'package:sacdia_app/features/qr/domain/entities/qr_member_token.dart';
import 'package:sacdia_app/features/qr/presentation/providers/qr_member_token_provider.dart';
import 'package:sacdia_app/providers/json_file_cache_provider.dart';
import 'package:sacdia_app/core/storage/json_file_cache.dart';
import 'package:sacdia_app/providers/storage_provider.dart';
import 'package:sacdia_app/features/activities/presentation/views/activity_detail_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/presentation/providers/auth_notifier_test_support.dart'
    show FakeNotificationsRepository;
import '../../features/device_mode/device_test_harness.dart';
import '../../features/family/family_test_harness.dart';
import '../../support/riverpod_test_support.dart';

class _GatedAuth extends AuthNotifier {
  _GatedAuth(this.user, {this.gate});

  UserEntity? user;
  final Completer<void>? gate;

  @override
  Future<UserEntity?> build() async {
    if (gate != null) await gate!.future;
    return user;
  }

  int signOutCalls = 0;

  @override
  Future<bool> signOut() async {
    signOutCalls++;
    return true;
  }

  void emit(UserEntity? next) => state = AsyncValue.data(next);
}

class _ReadyBootstrap extends AppBootstrapNotifier {
  @override
  Future<AppBootstrapState> build() async => const AppBootstrapReady();
}

class _FakeQr extends QrMemberTokenNotifier {
  @override
  Future<QrMemberToken> build() async => QrMemberToken(
        token: 'QR',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        expiresIn: 3600,
      );
}

/// Resumen fijo del inicio de los adultos, que el teléfono vinculado comparte.
class _FakeDashboard extends DashboardNotifier {
  @override
  Future<DashboardSummary?> build() async => const DashboardSummary(
        userName: 'Ana',
        clubName: 'Club Águilas',
        classProgress: 0.4,
        honorsCompleted: 0,
        honorsInProgress: 0,
        upcomingActivities: [],
      );
}

/// Perfil fijo (`GET /users/:id` es lo único del perfil que el teléfono lee).
class _FakeProfile extends ProfileNotifier {
  @override
  Future<UserDetail?> build() async => const UserDetail(
        id: 'kid-1',
        email: '',
        name: 'Ana',
        paternalSurname: 'Pérez',
        clubName: 'Club Águilas',
        clubType: 'Conquistadores',
      );
}

/// Adaptador Dio que anota cada petición y responde `200 {}`.
class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.onRequest);

  final void Function(RequestOptions options) onRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? _,
    Future<void>? __,
  ) async {
    onRequest(options);
    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

int _sentinelBuilds = 0;
final _sentinel = Provider<int>((ref) => ++_sentinelBuilds);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  setUp(() {
    _sentinelBuilds = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (_) async => true,
    );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });

  Future<
      ({
        ProviderContainer container,
        GoRouter router,
        Completer<void> gate,
        PushNotificationService push,
        _GatedAuth auth,
      })> pumpApp(
    WidgetTester tester,
    UserEntity? user, {
    bool withGate = true,
    bool online = true,
    bool withSentinel = false,
    List<Override> extraOverrides = const [],
  }) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final gate = Completer<void>();
    final auth = _GatedAuth(user, gate: withGate ? gate : null);
    final container = createTestContainer(
      overrides: [
        authNotifierProvider.overrideWith(() => auth),
        appBootstrapProvider.overrideWith(_ReadyBootstrap.new),
        sharedPreferencesProvider.overrideWithValue(prefs),
        jsonFileCacheProvider.overrideWithValue(MemoryJsonFileCache()),
        sessionModeProvider.overrideWith(
          (ref) => user != null && user.isLinkedDevice
              ? SessionMode.device
              : SessionMode.account,
        ),
        notificationsRepositoryProvider
            .overrideWithValue(FakeNotificationsRepository()),
        dashboardNotifierProvider.overrideWith(_FakeDashboard.new),
        userClassesProvider.overrideWith((ref) async => const [mathClass]),
        classWithProgressProvider
            .overrideWith((ref, q) async => classWithProgress()),
        clubActivitiesProvider
            .overrideWith((ref, params) async => [activity(1)]),
        activityDetailProvider.overrideWith((ref, id) async => activity(id)),
        qrMemberTokenProvider.overrideWith(_FakeQr.new),
        deviceOnlineProvider.overrideWith((ref) => Stream.value(online)),
        if (withSentinel)
          profileScopedProvidersProvider
              .overrideWithValue([...profileScopedProviders, _sentinel]),
        ...extraOverrides,
      ],
    );
    addTearDown(() {
      container.read(routerProvider).dispose();
    });
    if (!withGate) await container.read(authNotifierProvider.future);
    final push = PushNotificationService(
      dio: Dio(),
      ref: container.read(Provider<Ref>((ref) => ref)),
      navigatorKey: pushNavigatorKey,
    );
    final router = container.read(routerProvider);
    await pumpLocalizedRouterApp(tester, container, router);
    return (
      container: container,
      router: router,
      gate: gate,
      push: push,
      auth: auth,
    );
  }

  String location(GoRouter router) =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;

  group('REAL router + REAL views: the device lives in the adult shell', () {
    testWidgets('a cold start in device mode opens the adult home',
        (tester) async {
      final app = await pumpApp(tester, deviceUser());
      expect(location(app.router), RouteNames.splash);

      app.gate.complete();
      await _settle(tester);

      expect(location(app.router), RouteNames.homeDashboard);
      // El inicio es el de los adultos; «Desvincular» vive en Ajustes.
      expect(find.byType(DashboardView), findsOneWidget);
      expect(find.byKey(const ValueKey('device_unlink')), findsNothing);
      // Las mismas pestañas que un adulto sin Coordinación ni Supervisión,
      // aunque el rol del menor no traiga las pantallas `app-classes` ni
      // `activities`.
      for (final label in ['Inicio', 'Clases', 'Actividades', 'Perfil']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      for (final label in ['Coordinación', 'Supervisión', 'Avisos', 'Agenda']) {
        expect(find.text(label), findsNothing, reason: label);
      }
    });

    testWidgets('the tabs switch between the four adult sections',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpApp(tester, deviceUser(), withGate: false);
      app.router.go(RouteNames.homeDashboard);
      await _settle(tester);

      await tester.tap(find.text('Clases').last);
      await _settle(tester);
      expect(location(app.router), RouteNames.homeClasses);
      expect(find.text('Mis clases'), findsOneWidget);

      await tester.tap(find.text('Actividades').last);
      await _settle(tester);
      expect(location(app.router), RouteNames.homeActivities);
      // La lista de los adultos abre en el día de hoy; la vista cronológica
      // trae lo que sigue.
      await tester.tap(find.bySemanticsLabel('Ver la lista del año'));
      await _settle(tester);
      expect(find.text('Campamento'), findsOneWidget);

      await tester.tap(find.text('Perfil').last);
      await _settle(tester);
      expect(location(app.router), RouteNames.homeProfile);
      semantics.dispose();
    });

    testWidgets('a forbidden adult route goes back to the adult home',
        (tester) async {
      final app = await pumpApp(tester, deviceUser(), withGate: false);
      app.router.go(RouteNames.homeDashboard);
      await _settle(tester);

      for (final path in [
        RouteNames.family,
        RouteNames.familyAdd,
        RouteNames.login,
        RouteNames.coordinator,
        RouteNames.supervision,
        RouteNames.homeMasterHonors,
        RouteNames.homeMedicalInfo,
        '/security/sessions',
        '/device/home',
      ]) {
        app.router.go(path);
        await _settle(tester);
        expect(location(app.router), RouteNames.homeDashboard, reason: path);
      }
    });

    testWidgets('offline shows the banner on the adult shell', (tester) async {
      final app =
          await pumpApp(tester, deviceUser(), withGate: false, online: false);
      app.router.go(RouteNames.homeDashboard);
      await _settle(tester);

      expect(
          find.byKey(const ValueKey('device_offline_banner')), findsOneWidget);
    });

    testWidgets('an adult never sees the offline banner', (tester) async {
      final app = await pumpApp(
        tester,
        const UserEntity(
          id: 'adult-1',
          email: 'a@example.com',
          postRegisterComplete: true,
          principal: PrincipalInfo(kind: PrincipalKind.user),
        ),
        withGate: false,
        online: false,
      );
      app.router.go(RouteNames.homeDashboard);
      await _settle(tester);

      expect(find.byKey(const ValueKey('device_offline_banner')), findsNothing);
    });

    testWidgets('pending terms block the whole app', (tester) async {
      final app = await pumpApp(
        tester,
        deviceUser(legalPending: true),
        withGate: false,
      );
      app.router.go(RouteNames.homeClasses);
      await _settle(tester);

      expect(location(app.router), RouteNames.deviceLegalBlock);
      expect(find.text('Falta un paso de tu tutor'), findsOneWidget);
    });

    testWidgets('an incomplete registration shows the pending screen',
        (tester) async {
      final app = await pumpApp(
        tester,
        deviceUser(postRegisterComplete: false),
        withGate: false,
      );
      app.router.go(RouteNames.postRegistration);
      await _settle(tester);

      expect(location(app.router), RouteNames.deviceRegistrationPending);
    });
  });

  group('REAL router + REAL views: Profile and Settings on the device', () {
    // Lo único que `/auth/me` de un teléfono deja leer del perfil: ver
    // `DEVICE_SURFACE` del backend (`acting-scope-metadata.spec.ts`).
    final allowed = <RegExp>[
      RegExp(r'^GET /auth/me$'),
      RegExp(r'^GET /users/[^/]+$'),
      RegExp(r'^GET /users/[^/]+/(classes|honors)(/.*)?$'),
      RegExp(r'^GET /clubs/[^/]+/activities$'),
      RegExp(r'^GET /notifications/(history|unread-count)$'),
      RegExp(r'^GET /dashboard/(summary|pending)$'),
      RegExp(r'^GET /qr/'),
      // Catálogos públicos (`@Public()`): sin token también responden.
      RegExp(r'^GET /classes(/.*)?$'),
      RegExp(r'^GET /honors(/.*)?$'),
      RegExp(r'^GET /catalogs/club-types$'),
      // `achievements:read`: la lista, las categorías y las propias; NO `/:id`.
      RegExp(r'^GET /achievements(/(me|categories))?$'),
      // `honors:write` del propio menor, salvo proponer instructor (`member:write`).
      RegExp(
          r'^(POST|PATCH|DELETE) /users/[^/]+/honors(?!/[^/]+/instructor-proposal)(/.*)?$'),
      // `certificates:import`: los lotes y la lista de solicitudes; NO crear una
      // solicitud institucional ni leer su detalle.
      RegExp(r'^(GET|POST|PATCH|DELETE) /certificate-bulk-imports(/.*)?$'),
      RegExp(r'^GET /certificate-import-institutional-requests$'),
    ];

    Future<({GoRouter router, List<String> requests, _GatedAuth auth})>
        pumpProfile(
      WidgetTester tester,
    ) async {
      final requests = <String>[];
      final dio = Dio()
        ..httpClientAdapter = _RecordingAdapter((o) {
          requests.add('${o.method} ${o.uri.path.replaceFirst('/api/v1', '')}');
        });
      final app = await pumpApp(
        tester,
        deviceUser(),
        withGate: false,
        extraOverrides: [
          dioProvider.overrideWithValue(dio),
          profileNotifierProvider.overrideWith(_FakeProfile.new),
        ],
      );
      app.router.go(RouteNames.homeProfile);
      await _settle(tester);
      return (router: app.router, requests: requests, auth: app.auth);
    }

    void expectOnlyDeviceRequests(List<String> requests) {
      // Que el registro funciona: algo se pidió (las especialidades propias).
      expect(requests, isNotEmpty);
      for (final request in requests) {
        expect(
          allowed.any((p) => p.hasMatch(request)),
          isTrue,
          reason:
              'the device must not call $request (403 PRINCIPAL_SCOPE_DENIED)',
        );
      }
    }

    testWidgets('the profile hides what the device cannot read or write',
        (tester) async {
      final app = await pumpProfile(tester);

      expect(find.text('Ana Pérez'), findsOneWidget);
      // Sin edición: ni toque en la foto ni insignia del lápiz.
      expect(find.bySemanticsLabel('Editar perfil'), findsNothing);
      expect(find.byKey(const ValueKey('profile-avatar-edit-badge')),
          findsNothing);
      for (final text in ['Información Médica', 'Mi investidura']) {
        expect(find.textContaining(text), findsNothing, reason: text);
      }
      // Lo que sí lee: clases, especialidades y logros propios, la carga por
      // certificado, credencial y ajustes. Los títulos de sección van en
      // mayúsculas.
      expect(find.text('MIS CLASES'), findsOneWidget);
      expect(find.text('ESPECIALIDADES'), findsOneWidget);
      expect(find.text('LOGROS'), findsOneWidget);
      expect(find.text('Carga por certificado', skipOffstage: false),
          findsOneWidget);
      expect(find.byTooltip('Mi credencial'), findsOneWidget);
      expect(find.byTooltip('Ajustes'), findsOneWidget);
      expectOnlyDeviceRequests(app.requests);
    });

    testWidgets('Settings offers to unlink the phone instead of logging out',
        (tester) async {
      final app = await pumpProfile(tester);

      await tester.tap(find.byTooltip('Ajustes'));
      await _settle(tester);

      expect(find.byKey(const ValueKey('settings-unlink')), findsOneWidget);
      expect(find.text('Desvincular este teléfono'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsNothing);
      expect(find.text('Este teléfono: Tablet de Ana'), findsOneWidget);
      // Lo que su principal no alcanza no se ofrece.
      for (final text in [
        'Notificaciones',
        'Seguridad',
        'Mis datos',
        'Cambiar de club',
      ]) {
        expect(find.text(text), findsNothing, reason: text);
      }
      expect(find.byKey(const ValueKey('settings-family')), findsNothing);
      expect(find.byKey(const ValueKey('settings-scan')), findsNothing);
      // Lo que sí: credencial, apariencia, idioma, ayuda y acerca de.
      for (final text in ['Mi credencial', 'Apariencia', 'Ayuda y soporte']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expectOnlyDeviceRequests(app.requests);
    });

    testWidgets('unlinking asks for confirmation and signs out',
        (tester) async {
      final app = await pumpProfile(tester);
      await tester.tap(find.byTooltip('Ajustes'));
      await _settle(tester);

      await tester.tap(find.byKey(const ValueKey('settings-unlink')));
      await _settle(tester);
      expect(find.text('¿Desvincular este teléfono?'), findsOneWidget);
      expect(app.auth.signOutCalls, 0, reason: 'nothing before confirming');

      await tester.tap(find.text('Desvincular'));
      await _settle(tester);
      expect(find.text('¿Desvincular este teléfono?'), findsNothing);
      expect(app.auth.signOutCalls, 1);
    });

    testWidgets('an adult keeps «Cerrar sesión» and every control',
        (tester) async {
      final requests = <String>[];
      final dio = Dio()
        ..httpClientAdapter = _RecordingAdapter((o) {
          requests.add('${o.method} ${o.uri.path.replaceFirst('/api/v1', '')}');
        });
      final app = await pumpApp(
        tester,
        const UserEntity(
          id: 'adult-1',
          email: 'a@example.com',
          postRegisterComplete: true,
          principal: PrincipalInfo(kind: PrincipalKind.user),
        ),
        withGate: false,
        extraOverrides: [
          dioProvider.overrideWithValue(dio),
          profileNotifierProvider.overrideWith(_FakeProfile.new),
        ],
      );
      app.router.go(RouteNames.homeProfile);
      await _settle(tester);

      expect(find.bySemanticsLabel('Editar perfil'), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-avatar-edit-badge')),
          findsOneWidget);
      expect(find.text('Información Médica'), findsOneWidget);
      expect(find.text('LOGROS'), findsOneWidget);

      await tester.tap(find.byTooltip('Ajustes'));
      await _settle(tester);
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(find.text('Desvincular este teléfono'), findsNothing);
      expect(find.text('Notificaciones'), findsOneWidget);
      expect(find.text('Seguridad'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-unlink')), findsNothing);
    });
  });

  group('REAL router + REAL views: honors, achievements and certificates', () {
    // Lo que el teléfono alcanza con `honors:write` (propio), `achievements:read`
    // y `certificates:import`: las mismas pantallas de los adultos.
    final deviceRequests = <RegExp>[
      RegExp(r'^GET /auth/me$'),
      RegExp(r'^GET /users/[^/]+$'),
      RegExp(r'^GET /users/[^/]+/(classes|honors)(/.*)?$'),
      RegExp(r'^GET /clubs/[^/]+/activities$'),
      RegExp(r'^GET /notifications/(history|unread-count)$'),
      RegExp(r'^GET /dashboard/(summary|pending)$'),
      RegExp(r'^GET /classes(/.*)?$'),
      RegExp(r'^GET /honors(/.*)?$'),
      RegExp(r'^GET /catalogs/club-types$'),
      RegExp(r'^GET /achievements(/(me|categories))?$'),
      RegExp(r'^GET /certificate-bulk-imports(/.*)?$'),
      RegExp(r'^GET /certificate-import-institutional-requests$'),
    ];

    Future<({GoRouter router, List<String> requests})> pumpDevice(
      WidgetTester tester,
    ) async {
      final requests = <String>[];
      final dio = Dio()
        ..httpClientAdapter = _RecordingAdapter((o) {
          requests.add('${o.method} ${o.uri.path.replaceFirst('/api/v1', '')}');
        });
      final app = await pumpApp(
        tester,
        deviceUser(),
        withGate: false,
        extraOverrides: [
          dioProvider.overrideWithValue(dio),
          profileNotifierProvider.overrideWith(_FakeProfile.new),
        ],
      );
      return (router: app.router, requests: requests);
    }

    testWidgets('the device opens the honors catalog and a honor\'s screens',
        (tester) async {
      final app = await pumpDevice(tester);

      for (final path in [
        RouteNames.homeHonors,
        RouteNames.honorDetailPath('5'),
        RouteNames.honorRequirementsPath('5', '9', 'Nudos'),
        RouteNames.honorEvidencePath('5', '9'),
      ]) {
        app.router.go(path);
        await _settle(tester);
        expect(
          location(app.router),
          path.split('?').first,
          reason: path,
        );
      }
      for (final request in app.requests) {
        expect(
          deviceRequests.any((p) => p.hasMatch(request)),
          isTrue,
          reason: 'the device must not call $request',
        );
      }
    });

    testWidgets('the device opens achievements', (tester) async {
      final app = await pumpDevice(tester);

      app.router.go(RouteNames.homeAchievements);
      await _settle(tester);

      expect(location(app.router), RouteNames.homeAchievements);
      expect(app.requests, contains('GET /achievements/me'));
      for (final request in app.requests) {
        expect(
          deviceRequests.any((p) => p.hasMatch(request)),
          isTrue,
          reason: 'the device must not call $request',
        );
      }
    });

    testWidgets('the device opens the certificate import', (tester) async {
      final app = await pumpDevice(tester);

      for (final path in [
        RouteNames.certificateImportUpload,
        RouteNames.certificateImportStatusPath('b-1'),
        RouteNames.certificateImportReviewPath('b-1'),
      ]) {
        app.router.go(path);
        await _settle(tester);
        expect(location(app.router), path, reason: path);
      }
      for (final request in app.requests) {
        expect(
          deviceRequests.any((p) => p.hasMatch(request)),
          isTrue,
          reason: 'the device must not call $request',
        );
      }
    });

    testWidgets('master honors stay outside the device', (tester) async {
      final app = await pumpDevice(tester);

      app.router.go(RouteNames.homeMasterHonors);
      await _settle(tester);

      expect(location(app.router), RouteNames.homeDashboard);
    });
  });

  group('REAL router: a push that arrives while the device session loads', () {
    testWidgets(
        'is delivered once the session is ready if the device may open it',
        (tester) async {
      final app = await pumpApp(tester, deviceUser());
      expect(location(app.router), RouteNames.splash);

      // `/class/3` (ruta de cuentas) y un `dependent_user_id` que se ignora.
      app.push.handleNotificationTapForTesting(
        RemoteMessage(data: {
          'route': '/class/3',
          'dependent_user_id': 'someone-else',
        }),
      );
      expect(
        app.container.read(pendingNavigationProvider)?.route,
        RouteNames.classDetailPath('3'),
        reason: 'mapped to the device class screen, no profile dialog',
      );

      app.gate.complete();
      await _settle(tester);

      expect(location(app.router), RouteNames.classDetailPath('3'));
      expect(app.container.read(pendingNavigationProvider), isNull);
    });

    testWidgets('an activity push opens the adult detail, not a device copy',
        (tester) async {
      final app = await pumpApp(tester, deviceUser());

      app.push.handleNotificationTapForTesting(
        RemoteMessage(data: {'route': '/activity/4'}),
      );
      expect(
        app.container.read(pendingNavigationProvider)?.route,
        RouteNames.activityDetailPath(4),
      );

      app.gate.complete();
      await _settle(tester);

      expect(location(app.router), RouteNames.activityDetailPath(4));
      expect(find.byType(ActivityDetailView), findsOneWidget);
      expect(find.text('Campamento'), findsWidgets);
    });

    testWidgets('a push with no device destination opens the inbox',
        (tester) async {
      final app = await pumpApp(tester, deviceUser());

      app.push.handleNotificationTapForTesting(
        RemoteMessage(data: {'route': RouteNames.family}),
      );
      expect(
        app.container.read(pendingNavigationProvider)?.route,
        RouteNames.notificationsInbox,
      );

      app.gate.complete();
      await _settle(tester);

      expect(location(app.router), RouteNames.notificationsInbox);
    });

    testWidgets(
        'a family push with a child id opens the inbox, no profile dialog',
        (tester) async {
      final app = await pumpApp(tester, deviceUser());

      for (final type in [
        'family:security',
        'dependent_age_milestone',
        'teen_guardian_reminder',
      ]) {
        app.push.handleNotificationTapForTesting(
          RemoteMessage(data: {
            'type': type,
            'dependent_user_id': 'someone-else',
          }),
        );
        expect(
          app.container.read(pendingNavigationProvider)?.route,
          RouteNames.notificationsInbox,
          reason: type,
        );
        app.container.read(pendingNavigationProvider.notifier).state = null;
      }
      app.container.read(pendingNavigationProvider.notifier).state =
          PendingNavigation(
        route: RouteNames.familyDetailPath('someone-else'),
      );

      app.gate.complete();
      await _settle(tester);

      expect(location(app.router), RouteNames.homeDashboard,
          reason: 'Mi familia never opens on a linked phone');
      expect(find.text('Cambiar'), findsNothing);
    });

    testWidgets('a destination outside the allowlist is dropped, not opened',
        (tester) async {
      final app = await pumpApp(tester, deviceUser());

      app.container.read(pendingNavigationProvider.notifier).state =
          const PendingNavigation(route: RouteNames.family);
      app.gate.complete();
      await _settle(tester);

      expect(app.container.read(pendingNavigationProvider), isNull);
      expect(location(app.router), RouteNames.homeDashboard);
    });
  });

  group('REAL router + REAL registry: leaving device mode', () {
    testWidgets('losing the session purges every profile-scoped provider',
        (tester) async {
      final app = await pumpApp(
        tester,
        deviceUser(),
        withGate: false,
        withSentinel: true,
      );
      app.container.listen(_sentinel, (_, __) {});
      app.router.go(RouteNames.homeDashboard);
      await _settle(tester);
      final before = _sentinelBuilds;
      // Un enlace sin canjear tampoco sobrevive a la sesión.
      app.container.read(pairingLinkProvider.notifier).state = 'LINK';

      // El tutor desvincula: la sesión termina y el router purga el registro.
      app.auth.emit(null);
      await _settle(tester);

      app.container.read(_sentinel);
      expect(app.container.read(pairingLinkProvider), isNull);
      expect(_sentinelBuilds, greaterThan(before),
          reason: 'the device profile cache did not survive the logout');
      // Ya sin sesión, el login de cuentas no hereda nada del niño.
      expect(app.container.read(authNotifierProvider).value, isNull);
      expect(location(app.router), isNot(RouteNames.homeDashboard));
    });
  });
}
