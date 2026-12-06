import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/router.dart';
import 'package:sacdia_app/core/providers/app_bootstrap_provider.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/onboarding_mode.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/domain/utils/authorization_utils.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import '../../support/capability_fixtures.dart';
import '../../support/riverpod_test_support.dart';

UserEntity _user({
  required String role,
  bool global = true,
  bool postRegisterComplete = false,
  List<AuthorizationGrant> clubAssignments = const [],
  OnboardingMode onboardingMode = OnboardingMode.club,
}) =>
    UserEntity(
      id: 'u1',
      email: 'u1@example.com',
      postRegisterComplete: postRegisterComplete,
      onboardingMode: onboardingMode,
      authorization: withDerivedCapabilities(
        AuthorizationSnapshot(
          effectivePermissions: const ['clubs:read'],
          globalGrants:
              global ? [AuthorizationGrant(roleName: role)] : const [],
          clubAssignments: clubAssignments,
        ),
      ),
    );

/// Pastor sin club tal como lo informa el servidor tras el post-registro de 2
/// pasos: `club_exempt` y completo.
UserEntity _exemptPastor() => _user(
      role: 'pastor',
      postRegisterComplete: true,
      onboardingMode: OnboardingMode.clubExempt,
    );

const _activeClubGrant = AuthorizationGrant(
  assignmentId: 'a1',
  roleName: 'counselor',
  clubId: 1,
  sectionId: 4,
  status: 'active',
);

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this.user);

  final UserEntity? user;

  @override
  Future<UserEntity?> build() async => user;
}

class _ReadyBootstrap extends AppBootstrapNotifier {
  @override
  Future<AppBootstrapState> build() async => const AppBootstrapReady();
}

void main() {
  group('isPastorWithoutClub', () {
    test('a global pastor with no club assignments qualifies', () {
      expect(isPastorWithoutClub(_user(role: 'pastor')), isTrue);
    });

    test('is case-insensitive on the role name', () {
      expect(isPastorWithoutClub(_user(role: 'Pastor')), isTrue);
    });

    test('a pastor with an active club assignment keeps the club home', () {
      expect(
        isPastorWithoutClub(
          _user(role: 'pastor', clubAssignments: const [_activeClubGrant]),
        ),
        isFalse,
      );
    });

    test('a pastor with only a pending membership is not club-less', () {
      expect(
        isPastorWithoutClub(
          _user(
            role: 'pastor',
            clubAssignments: const [
              AuthorizationGrant(
                assignmentId: 'a2',
                roleName: 'member',
                clubId: 1,
                sectionId: 4,
                status: 'pending',
              ),
            ],
          ),
        ),
        isFalse,
      );
    });

    test('other global roles and anonymous users do not qualify', () {
      expect(isPastorWithoutClub(_user(role: 'director-lf')), isFalse);
      expect(isPastorWithoutClub(_user(role: 'coordinator')), isFalse);
      expect(isPastorWithoutClub(null), isFalse);
      expect(
          isPastorWithoutClub(_user(role: 'pastor', global: false)), isFalse);
    });
  });

  group('router redirect for a pastor without a club', () {
    late BuildContext context;

    Future<ProviderContainer> setUpRouter(
      WidgetTester tester,
      UserEntity user,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (buildContext) {
              context = buildContext;
              return const SizedBox();
            },
          ),
        ),
      );
      final container = createTestContainer(
        overrides: [
          authNotifierProvider.overrideWith(() => _FakeAuthNotifier(user)),
          appBootstrapProvider.overrideWith(_ReadyBootstrap.new),
        ],
      );
      addTearDown(() {
        container.read(routerProvider).dispose();
      });
      await container.read(authNotifierProvider.future);
      await container.read(appBootstrapProvider.future);
      return container;
    }

    Future<String?> redirectFor(
      ProviderContainer container,
      String location,
    ) async {
      final router = container.read(routerProvider);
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

    testWidgets('is not forced into post-registration from the splash',
        (tester) async {
      final container = await setUpRouter(tester, _exemptPastor());
      expect(
        await redirectFor(container, RouteNames.splash),
        RouteNames.homeDashboard,
      );
    });

    testWidgets('is sent home from a public route', (tester) async {
      final container = await setUpRouter(tester, _exemptPastor());
      expect(
        await redirectFor(container, RouteNames.login),
        RouteNames.homeDashboard,
      );
    });

    testWidgets('may open only the authorization screens and the profile',
        (tester) async {
      final container = await setUpRouter(tester, _exemptPastor());
      for (final allowed in [
        RouteNames.homeDashboard,
        RouteNames.homeProfile,
        RouteNames.homeMedicalInfo,
        RouteNames.investitureAuthorize,
        RouteNames.investitureAuthorizeDetailPath('req-123'),
        RouteNames.pastorClubs,
        RouteNames.pastorClubDetail('7'),
      ]) {
        expect(await redirectFor(container, allowed), isNull, reason: allowed);
      }
    });

    testWidgets('any other route is redirected to home (authorizations tab)',
        (tester) async {
      final container = await setUpRouter(tester, _exemptPastor());
      for (final blocked in [
        RouteNames.homeHonors,
        RouteNames.homeCertifications,
        RouteNames.certificateImportUpload,
        RouteNames.homeClasses,
        RouteNames.homeClub,
        RouteNames.homeMembers,
        RouteNames.homeActivities,
        RouteNames.sectionInvestiture,
        RouteNames.ownInvestiture,
        RouteNames.notificationsInbox,
        RouteNames.clubDetailPath('1'),
        RouteNames.supervisionClubs,
        RouteNames.supervisionClubDetail('7'),
        '/pastor/clubs/abc',
        RouteNames.classDetailPath('3'),
        RouteNames.camporeeDetail,
        '/investiture/authorized',
        '/investiture/authorize/req-123/extra',
        '${RouteNames.investitureAuthorize}-x',
      ]) {
        expect(
          await redirectFor(container, blocked),
          RouteNames.homeDashboard,
          reason: blocked,
        );
      }
    });

    // El redirect propio de `/pastor/clubs` (la lista blanca del pastor no
    // alcanza a quien no lo es: la ruta vive en el shell de todos).
    testWidgets('/pastor/clubs sends anyone who is not a club-less pastor home',
        (tester) async {
      GoRoute? find(List<RouteBase> routes) {
        for (final route in routes) {
          if (route is GoRoute && route.path == RouteNames.pastorClubs) {
            return route;
          }
          final nested = switch (route) {
            StatefulShellRoute(:final branches) => [
                for (final b in branches) ...b.routes,
              ],
            _ => route.routes,
          };
          final hit = find(nested);
          if (hit != null) return hit;
        }
        return null;
      }

      Future<String?> routeRedirect(UserEntity user) async {
        final container = await setUpRouter(tester, user);
        final route = find(container.read(routerProvider).configuration.routes);
        expect(route, isNotNull);
        final state = GoRouterState(
          container.read(routerProvider).configuration,
          uri: Uri.parse(RouteNames.pastorClubs),
          matchedLocation: RouteNames.pastorClubs,
          path: RouteNames.pastorClubs,
          fullPath: RouteNames.pastorClubs,
          pathParameters: const {},
          pageKey: const ValueKey(RouteNames.pastorClubs),
        );
        return route!.redirect!(context, state);
      }

      expect(await routeRedirect(_exemptPastor()), isNull);
      expect(
        await routeRedirect(
          _user(
            role: 'pastor',
            postRegisterComplete: true,
            clubAssignments: const [_activeClubGrant],
          ),
        ),
        RouteNames.homeDashboard,
      );
      expect(
        await routeRedirect(_user(role: 'user', postRegisterComplete: true)),
        RouteNames.homeDashboard,
      );
    });

    testWidgets('users with a club or other roles are not restricted',
        (tester) async {
      final withClub = await setUpRouter(
        tester,
        _user(
          role: 'pastor',
          postRegisterComplete: true,
          clubAssignments: const [_activeClubGrant],
        ),
      );
      expect(await redirectFor(withClub, RouteNames.homeHonors), isNull);

      final plain = await setUpRouter(
        tester,
        _user(role: 'user', postRegisterComplete: true),
      );
      expect(await redirectFor(plain, RouteNames.homeHonors), isNull);

      // Un director de Campo sin club ya no es «pastor»: abre el panel de
      // coordinación (`coordination.hub_view`) y su inicio es ese panel.
      final director = await setUpRouter(
        tester,
        _user(role: 'director-lf', postRegisterComplete: true),
      );
      expect(
        await redirectFor(director, RouteNames.homeHonors),
        RouteNames.homeDashboard,
      );
      expect(await redirectFor(director, RouteNames.coordinator), isNull);
      expect(
        await redirectFor(director, RouteNames.investitureAuthorize),
        isNull,
      );
    });

    testWidgets(
        'a regular user with an incomplete post-registration is sent to it',
        (tester) async {
      final container = await setUpRouter(
        tester,
        _user(role: 'user', clubAssignments: const [_activeClubGrant]),
      );
      expect(
        await redirectFor(container, RouteNames.splash),
        RouteNames.postRegistration,
      );
      expect(
        await redirectFor(container, RouteNames.homeProfile),
        RouteNames.postRegistration,
      );
    });

    // R2.8: la exención local por rol se eliminó; decide el servidor.
    testWidgets(
        'a pastor without a club whose server did not complete it is sent to '
        'post-registration', (tester) async {
      final container = await setUpRouter(
        tester,
        _user(role: 'pastor', onboardingMode: OnboardingMode.clubExempt),
      );
      expect(
        await redirectFor(container, RouteNames.splash),
        RouteNames.postRegistration,
      );
      expect(
        await redirectFor(container, RouteNames.homeProfile),
        RouteNames.postRegistration,
      );
    });

    testWidgets('a pastor without a club and an old server (club) needs it too',
        (tester) async {
      final container = await setUpRouter(tester, _user(role: 'pastor'));
      expect(
        await redirectFor(container, RouteNames.splash),
        RouteNames.postRegistration,
      );
    });

    testWidgets('a pastor with a club still completes post-registration',
        (tester) async {
      final container = await setUpRouter(
        tester,
        _user(role: 'pastor', clubAssignments: const [_activeClubGrant]),
      );
      expect(
        await redirectFor(container, RouteNames.splash),
        RouteNames.postRegistration,
      );
    });
  });

  group('shell navigation', () {
    test('a pastor without a club gets Authorizations, Clubs and Profile', () {
      final items = shellNavItemsForTesting(_user(role: 'pastor'));
      expect(items.map((i) => i.route), [
        RouteNames.homeDashboard,
        RouteNames.pastorClubs,
        RouteNames.homeProfile,
      ]);
      expect(items.map((i) => i.labelKey), [
        'router.nav.authorizations',
        'router.nav.clubs',
        'router.nav.profile',
      ]);
    });

    test('other users keep the regular tabs', () {
      final items = shellNavItemsForTesting(
        _user(role: 'user', clubAssignments: const [_activeClubGrant]),
      );
      expect(items.first.labelKey, 'router.nav.home');
      expect(items.last.route, RouteNames.homeProfile);
    });
  });
}
