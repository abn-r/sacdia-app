import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/router.dart';
import 'package:sacdia_app/core/providers/app_bootstrap_provider.dart';
import 'package:sacdia_app/core/storage/image_cache_purge.dart';
import 'package:sacdia_app/core/storage/json_file_cache.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/auth/presentation/providers/profile_scope_purge.dart';
import 'package:sacdia_app/features/device_mode/presentation/providers/device_notice_provider.dart';
import 'package:sacdia_app/providers/json_file_cache_provider.dart';
import 'package:sacdia_app/providers/storage_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/riverpod_test_support.dart';

/// Re-pairing a linked phone (FP3-52) with the REAL [AppBootstrapNotifier].
///
/// The router must never decide the new session with the bootstrap result of
/// the previous one. That stale result sent a phone re-paired after «Desvincular
/// este teléfono» to `/login` (stale `AppBootstrapUnauthenticated`), and one
/// re-paired after a guardian revoke straight home (stale `AppBootstrapReady`).
/// Either way the bootstrap's own refreshes then re-parsed `/device/pair`, so
/// the phone bounced between routes and could stay on the "sign out first"
/// panel with a paired session.

UserEntity _device() => const UserEntity(
      id: 'kid-1',
      name: 'Ana',
      postRegisterComplete: true,
      principal: PrincipalInfo(
        kind: PrincipalKind.linkedDevice,
        device: DeviceInfo(linkedDeviceId: 'dev-1', label: 'Tablet'),
      ),
      authorization: AuthorizationSnapshot(
        effectivePermissions: ['clubs:read', 'classes:read'],
      ),
    );

/// Auth whose state the test drives the way [AuthNotifier] does.
class _DrivenAuth extends AuthNotifier {
  _DrivenAuth(this.initial);

  final UserEntity? initial;

  @override
  Future<UserEntity?> build() async => initial;

  void emit(AsyncValue<UserEntity?> value) => state = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BuildContext context;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (_) async => null,
    );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });

  Future<ProviderContainer> setUpRouter(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = createTestContainer(
      overrides: [
        authNotifierProvider.overrideWith(() => _DrivenAuth(_device())),
        sharedPreferencesProvider.overrideWithValue(prefs),
        imageCachePurgerProvider.overrideWithValue(() async {}),
        jsonFileCacheProvider.overrideWithValue(MemoryJsonFileCache()),
        profileScopedProvidersProvider.overrideWithValue(const []),
      ],
    );
    addTearDown(() => container.read(routerProvider).dispose());
    // Like the app: the container lives in a ProviderScope (its scheduler runs
    // the bootstrap's rebuilds on the frame) and the root widget watches the
    // router. A bare container never runs those scheduled rebuilds.
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Consumer(
            builder: (buildContext, ref, _) {
              ref.watch(routerProvider);
              context = buildContext;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await container.read(authNotifierProvider.future);
    await container.read(appBootstrapProvider.future);
    await tester.pump();
    return container;
  }

  Future<String?> redirectFor(ProviderContainer c, String location) async {
    final router = c.read(routerProvider);
    final state = GoRouterState(
      router.configuration,
      uri: Uri.parse(location),
      matchedLocation: location,
      path: location,
      fullPath: location,
      pathParameters: const {},
      pageKey: ValueKey(location),
    );
    return router.configuration.topRedirect(context, state);
  }

  _DrivenAuth auth(ProviderContainer c) =>
      c.read(authNotifierProvider.notifier) as _DrivenAuth;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  }

  /// Watches where the redirect sends `/device/pair` while auth is notifying
  /// the new session, the way the router's own refresh does.
  ///
  /// Auth notifies in subscription order. The router subscribed at creation,
  /// so it always runs first; the bootstrap re-subscribes on every rebuild.
  /// A probe opened before the bootstrap's last rebuild runs between the two
  /// (it sees what the router's refresh saw); one opened after runs last (it
  /// reads the bootstrap after the bootstrap invalidated itself).
  List<String?> probe(ProviderContainer c) {
    final seen = <String?>[];
    final sub = c.listen<AsyncValue<UserEntity?>>(
      authNotifierProvider,
      (_, next) {
        if (next.value != null && !next.isLoading) {
          redirectFor(c, RouteNames.devicePair).then(seen.add);
        }
      },
    );
    addTearDown(sub.close);
    return seen;
  }

  /// pairDevice(): straight from no session to the linked phone.
  Future<String?> pairAndSettle(
      WidgetTester tester, ProviderContainer c) async {
    auth(c).emit(AsyncData(_device()));
    await settle(tester);
    return redirectFor(c, RouteNames.devicePair);
  }

  group('REAL router + bootstrap: re-pairing a linked phone', () {
    testWidgets(
        'after «Desvincular este teléfono» the new session is not judged '
        'with the old bootstrap (no detour to /login)', (tester) async {
      final c = await setUpRouter(tester);
      final early = probe(c);

      // signOut(): loading, then no session.
      auth(c).emit(const AsyncLoading());
      await settle(tester);
      auth(c).emit(const AsyncData(null));
      await settle(tester);
      expect(
        c.read(appBootstrapProvider).value,
        isA<AppBootstrapUnauthenticated>(),
      );

      final late = probe(c);

      final settled = await pairAndSettle(tester, c);

      // While the bootstrap validates the new session the phone stays on the
      // pairing screen; it never goes through the account login, and the
      // bootstrap validates the NEW session (not the one that signed out).
      expect(early, [null]);
      expect(late, [null]);
      expect(settled, RouteNames.homeDashboard);
      expect(c.read(appBootstrapProvider).value, isA<AppBootstrapReady>());
    });

    testWidgets(
        'after the guardian revoked it the new session is not judged with '
        'the old bootstrap either', (tester) async {
      final c = await setUpRouter(tester);
      final early = probe(c);

      // onDeviceUnpaired(): notice, then expireSession() straight to null.
      c.read(deviceNoticeProvider.notifier).state = DeviceNotice.unpaired;
      auth(c).emit(const AsyncData(null));
      await settle(tester);

      final late = probe(c);

      final settled = await pairAndSettle(tester, c);

      expect(early, [null]);
      expect(late, [null]);
      expect(settled, RouteNames.homeDashboard);
      expect(c.read(appBootstrapProvider).value, isA<AppBootstrapReady>());
    });
  });
}
