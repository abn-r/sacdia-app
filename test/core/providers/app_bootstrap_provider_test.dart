import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/providers/app_bootstrap_provider.dart';
import 'package:sacdia_app/core/storage/secure_storage.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/providers/storage_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../support/riverpod_test_support.dart';

/// Builds a [UserEntity] with the given authorization state.
UserEntity _buildUser({
  List<String> permissions = const [],
  List<AuthorizationGrant> globalGrants = const [],
  List<AuthorizationGrant> clubAssignments = const [],
  String? activeAssignmentId,
}) {
  return UserEntity(
    id: 'test-user-id',
    email: 'test@example.com',
    name: 'Test User',
    postRegisterComplete: true,
    authorization: AuthorizationSnapshot(
      effectivePermissions: permissions,
      globalGrants: globalGrants,
      clubAssignments: clubAssignments,
      activeAssignmentId: activeAssignmentId,
    ),
  );
}

UserEntity _buildValidUser() {
  return _buildUser(
    permissions: ['classes:read', 'activities:read'],
    clubAssignments: [
      const AuthorizationGrant(
        assignmentId: 'assignment-1',
        roleName: 'conquistador',
        permissions: ['classes:read', 'activities:read'],
        clubId: 1,
        sectionId: 1,
      ),
    ],
    activeAssignmentId: 'assignment-1',
  );
}

/// Creates a [ProviderContainer] with the fake auth overridden and
/// pre-warms [authNotifierProvider] so it is already in data state before
/// [appBootstrapProvider] registers its `ref.listen`. Without this step
/// the loading→data transition fires `ref.invalidateSelf()` from inside
/// `AppBootstrapNotifier.build()`, disposing it while it is still
/// completing — causing a "disposed during loading state" crash.
Future<ProviderContainer> _makeContainer(UserEntity? user) async {
  final container = createTestContainer(
    overrides: [
      authNotifierProvider.overrideWith(
        () => _FakeAuthNotifier(user),
      ),
    ],
  );
  // Settle authNotifierProvider BEFORE appBootstrapProvider subscribes.
  await container.read(authNotifierProvider.future);
  return container;
}

/// Creates a [ProviderContainer] with ALL necessary overrides for nuclear
/// reset testing: auth, secureStorage, and sharedPreferences.
Future<ProviderContainer> _makeFullContainer(
  _MutableFakeAuthNotifier fakeAuth,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = createTestContainer(
    overrides: [
      authNotifierProvider.overrideWith(() => fakeAuth),
      secureStorageProvider.overrideWithValue(_FakeSecureStorage()),
      sharedPreferencesProvider.overrideWithValue(prefs),
    ],
  );
  await container.read(authNotifierProvider.future);
  return container;
}

void main() {
  group('AppBootstrapNotifier', () {
    test('returns AppBootstrapReady when user has valid authorization',
        () async {
      final container = await _makeContainer(_buildValidUser());

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapReady>());
    });

    test('a restricted account without club permissions is still Ready',
        () async {
      for (final principal in const [
        PrincipalInfo(kind: PrincipalKind.ageUnknownUser),
        PrincipalInfo(kind: PrincipalKind.unknown),
      ]) {
        final container = await _makeContainer(UserEntity(
          id: 'restricted',
          principal: principal,
          authorization: const AuthorizationSnapshot(effectivePermissions: []),
        ));

        final state = await container.read(appBootstrapProvider.future);
        expect(state, isA<AppBootstrapReady>(), reason: '${principal.kind}');
      }
    });

    test('a linked device without roles or permissions is still Ready',
        () async {
      for (final authorization in const [
        AuthorizationSnapshot(effectivePermissions: []),
        null,
      ]) {
        final container = await _makeContainer(UserEntity(
          id: 'kid-1',
          principal: const PrincipalInfo(kind: PrincipalKind.linkedDevice),
          authorization: authorization,
        ));

        final state = await container.read(appBootstrapProvider.future);
        expect(state, isA<AppBootstrapReady>(), reason: '$authorization');
      }
    });

    test('a teen waiting for a guardian without club roles is still Ready',
        () async {
      final container = await _makeContainer(UserEntity(
        id: 'teen-pending',
        principal: const PrincipalInfo(
          kind: PrincipalKind.supervisedUser,
          supervision:
              SupervisionInfo(status: SupervisionStatus.pendingGuardian),
        ),
        authorization: const AuthorizationSnapshot(effectivePermissions: []),
      ));

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapReady>());
    });

    test('a supervised teen without club roles still needs them', () async {
      final container = await _makeContainer(UserEntity(
        id: 'teen-active',
        principal: const PrincipalInfo(
          kind: PrincipalKind.supervisedUser,
          supervision: SupervisionInfo(status: SupervisionStatus.active),
        ),
        authorization: const AuthorizationSnapshot(effectivePermissions: []),
      ));

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapError>());
    });

    test('returns AppBootstrapUnauthenticated when user is null', () async {
      final container = await _makeContainer(null);

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapUnauthenticated>());
    });

    test('a failed login is not a session error; the next login enters',
        () async {
      final fakeAuth = _LoginFakeAuthNotifier();
      final container = createTestContainer(
        overrides: [authNotifierProvider.overrideWith(() => fakeAuth)],
      );
      await container.read(authNotifierProvider.future);
      container.listen(appBootstrapProvider, (_, __) {});
      expect(await container.read(appBootstrapProvider.future),
          isA<AppBootstrapUnauthenticated>());

      // Wrong password: auth ends in AsyncError without a user. The bootstrap
      // used to rethrow it through `.future` and keep «Error inesperado al
      // verificar sesión», which splash painted during the next login.
      fakeAuth.failLogin();
      await Future<void>.delayed(Duration.zero);
      expect(await container.read(appBootstrapProvider.future),
          isA<AppBootstrapUnauthenticated>());

      // A second wrong password, failing while the bootstrap already waits
      // on the login in flight: still no session, never an error.
      fakeAuth.startLogin();
      await Future<void>.delayed(Duration.zero);
      fakeAuth.rejectLogin();
      await Future<void>.delayed(Duration.zero);
      expect(await container.read(appBootstrapProvider.future),
          isA<AppBootstrapUnauthenticated>());

      fakeAuth.startLogin();
      await Future<void>.delayed(Duration.zero);
      fakeAuth.finishLogin(_buildValidUser());
      await Future<void>.delayed(Duration.zero);
      expect(await container.read(appBootstrapProvider.future),
          isA<AppBootstrapReady>());
    });

    test(
        'returns AppBootstrapError when user has empty permissions after retries',
        () async {
      final container = await _makeContainer(_buildUser());

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapError>());
      expect(
        (state as AppBootstrapError).attemptCount,
        equals(3),
      );
      // Snapshot loaded but empty → the account has no role; not a failure.
      expect(state.kind, AppBootstrapErrorKind.noRole);
      expect(state.message, 'core.bootstrap.no_role_assigned');
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('returns AppBootstrapError when authorization is null after retries',
        () async {
      const userWithNoAuth = UserEntity(
        id: 'test-id',
        email: 'test@test.com',
        postRegisterComplete: true,
      );

      final container = await _makeContainer(userWithNoAuth);

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapError>());
      // No snapshot at all → authorization was not loaded.
      expect(
        (state as AppBootstrapError).kind,
        AppBootstrapErrorKind.loadFailed,
      );
      expect(state.message, 'core.bootstrap.permissions_load_failed');
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('returns Ready when permissions present but no global grants',
        () async {
      final user = _buildUser(
        permissions: ['dashboard:read'],
        clubAssignments: [
          const AuthorizationGrant(
            assignmentId: 'a1',
            roleName: 'member',
            permissions: ['dashboard:read'],
            clubId: 1,
            sectionId: 1,
          ),
        ],
        activeAssignmentId: 'a1',
      );

      final container = await _makeContainer(user);

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapReady>());
    });

    test('returns AppBootstrapError when permissions present but roles empty',
        () async {
      final user = _buildUser(
        permissions: ['classes:read'],
        // No clubAssignments → resolvedRoleNames will be empty
      );

      final container = await _makeContainer(user);

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapError>());
      // Permissions without grants is inconsistent → treat as load failure.
      expect(
        (state as AppBootstrapError).kind,
        AppBootstrapErrorKind.loadFailed,
      );
    }, timeout: const Timeout(Duration(seconds: 15)));

    test(
        'an account without a club restored from the cache enters offline '
        'with its capabilities (supervision, coordination, pastor)', () async {
      // What the offline restore builds for an account without a club:
      // capabilities only, no club grant and no permissions.
      for (final capability in const [
        'supervision.app_view',
        'coordination.hub_view',
        'admin_panel.pastor_only',
      ]) {
        final restored = UserEntity(
          id: 'test-id',
          email: 'test@test.com',
          postRegisterComplete: true,
          authorization: AuthorizationSnapshot(capabilities: [capability]),
          authorizationStale: true,
        );
        expect(AppBootstrapNotifier.hasNoAssignedRole(restored), isFalse);

        final container = await _makeContainer(restored);

        final state = await container.read(appBootstrapProvider.future);
        expect(state, isA<AppBootstrapReady>(), reason: capability);
      }
    });

    test(
        'the same capabilities-only snapshot from a live answer does not '
        'enter: only the offline restore gets that pass', () async {
      const live = UserEntity(
        id: 'test-id',
        email: 'test@test.com',
        postRegisterComplete: true,
        authorization: AuthorizationSnapshot(
          capabilities: ['supervision.app_view'],
        ),
      );

      final container = await _makeContainer(live);

      final state = await container.read(appBootstrapProvider.future);
      expect(state, isA<AppBootstrapError>());
    }, timeout: const Timeout(Duration(seconds: 15)));

    test(
        'a cached session without capabilities (an account without any role) '
        'still does not enter offline', () async {
      const restored = UserEntity(
        id: 'test-id',
        email: 'test@test.com',
        postRegisterComplete: true,
        authorization: AuthorizationSnapshot(),
        authorizationStale: true,
      );

      final container = await _makeContainer(restored);

      final state = await container.read(appBootstrapProvider.future);
      expect(
        (state as AppBootstrapError).kind,
        AppBootstrapErrorKind.serverUnreachable,
      );
      expect(state.message, 'core.bootstrap.server_unreachable');
    }, timeout: const Timeout(Duration(seconds: 15)));

    test(
        'a session restored from the cache without any snapshot is also a '
        'server that does not answer', () async {
      const restored = UserEntity(
        id: 'test-id',
        email: 'test@test.com',
        postRegisterComplete: true,
        authorizationStale: true,
      );

      final container = await _makeContainer(restored);

      final state = await container.read(appBootstrapProvider.future);
      expect(
        (state as AppBootstrapError).kind,
        AppBootstrapErrorKind.serverUnreachable,
      );
    }, timeout: const Timeout(Duration(seconds: 15)));

    test(
        'retry() keeps the session when the server still does not answer: '
        'no sign-out', () async {
      const restored = UserEntity(
        id: 'test-id',
        email: 'test@test.com',
        postRegisterComplete: true,
        authorizationStale: true,
      );
      final fakeAuth = _MutableFakeAuthNotifier(restored);
      final container = await _makeFullContainer(fakeAuth);

      await container.read(appBootstrapProvider.future);
      await container.read(appBootstrapProvider.notifier).retry();

      final state = container.read(appBootstrapProvider).value;
      expect(state, isA<AppBootstrapError>());
      expect(
        (state! as AppBootstrapError).kind,
        AppBootstrapErrorKind.serverUnreachable,
      );
      // The cached session is still there for the next attempt.
      expect(container.read(authNotifierProvider).value, isNotNull);
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('retry() enters once the server answers again', () async {
      const restored = UserEntity(
        id: 'test-id',
        email: 'test@test.com',
        postRegisterComplete: true,
        authorizationStale: true,
      );
      final fakeAuth = _MutableFakeAuthNotifier(restored);
      final container = await _makeFullContainer(fakeAuth);

      await container.read(appBootstrapProvider.future);
      fakeAuth.user = _buildValidUser();
      await container.read(appBootstrapProvider.notifier).retry();

      expect(
        container.read(appBootstrapProvider).value,
        isA<AppBootstrapReady>(),
      );
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('retry() succeeds when auth becomes valid', () async {
      final invalidUser = _buildUser(); // empty permissions
      final fakeAuth = _MutableFakeAuthNotifier(invalidUser);
      final container = await _makeFullContainer(fakeAuth);

      // Wait for auto-retries to exhaust → error state
      final errorState = await container.read(appBootstrapProvider.future);
      expect(errorState, isA<AppBootstrapError>());

      // Now fix the auth data
      fakeAuth.user = _buildValidUser();

      // Call retry()
      await container.read(appBootstrapProvider.notifier).retry();

      // Should be ready now
      final state = container.read(appBootstrapProvider).value;
      expect(state, isA<AppBootstrapReady>());
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('retry() triggers nuclear reset when auth stays invalid', () async {
      final invalidUser = _buildUser(); // empty permissions
      final fakeAuth = _MutableFakeAuthNotifier(invalidUser);
      final container = await _makeFullContainer(fakeAuth);

      // Wait for auto-retries to exhaust → error state
      final errorState = await container.read(appBootstrapProvider.future);
      expect(errorState, isA<AppBootstrapError>());

      // Keep invalid auth — retry should fail and nuclear reset
      await container.read(appBootstrapProvider.notifier).retry();

      // Should be unauthenticated after nuclear reset
      final state = container.read(appBootstrapProvider).value;
      expect(state, isA<AppBootstrapUnauthenticated>());
    }, timeout: const Timeout(Duration(seconds: 20)));
  });
}

/// Fake [AuthNotifier] that returns a fixed user without any network calls.
class _FakeAuthNotifier extends AuthNotifier {
  final UserEntity? _user;

  _FakeAuthNotifier(this._user);

  @override
  Future<UserEntity?> build() async => _user;
}

/// Fake [SecureStorage] that is a no-op — all reads return null/false/empty.
class _FakeSecureStorage implements SecureStorage {
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<bool> contains(String key) async => false;
  @override
  Future<void> delete(String key) async {}
  @override
  Future<void> deleteAll() async {}
  @override
  Future<Map<String, String>> readAll() async => {};
}

/// Mutable fake [AuthNotifier] whose returned user can be swapped mid-test.
class _MutableFakeAuthNotifier extends AuthNotifier {
  UserEntity? user;
  _MutableFakeAuthNotifier(this.user);

  @override
  Future<UserEntity?> build() async => user;
}

/// Fake [AuthNotifier] that mimics `signIn`: loading, then error or data.
class _LoginFakeAuthNotifier extends AuthNotifier {
  @override
  Future<UserEntity?> build() async => null;

  void failLogin() {
    state = const AsyncValue.loading();
    state = AsyncValue.error(
      'Correo, usuario o contraseña incorrectos.',
      StackTrace.current,
    );
  }

  void startLogin() => state = const AsyncValue.loading();

  void rejectLogin() => state = AsyncValue.error(
        'Correo, usuario o contraseña incorrectos.',
        StackTrace.current,
      );

  void finishLogin(UserEntity user) => state = AsyncValue.data(user);
}
