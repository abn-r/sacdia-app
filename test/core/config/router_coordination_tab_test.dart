import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/router.dart';
import 'package:sacdia_app/core/providers/app_bootstrap_provider.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import '../../support/capability_fixtures.dart';
import '../../support/riverpod_test_support.dart';

const _activeClubGrant = AuthorizationGrant(
  assignmentId: 'a1',
  roleName: 'counselor',
  clubId: 1,
  sectionId: 4,
  status: 'active',
);

const _pendingClubGrant = AuthorizationGrant(
  assignmentId: 'a2',
  roleName: 'member',
  clubId: 1,
  sectionId: 4,
  status: 'pending',
);

UserEntity _user({
  List<String> globalRoles = const [],
  List<String> permissions = const [],
  List<AuthorizationGrant> clubAssignments = const [],
}) =>
    UserEntity(
      id: 'u1',
      email: 'u1@example.com',
      postRegisterComplete: true,
      authorization: withDerivedCapabilities(
        AuthorizationSnapshot(
          effectivePermissions: permissions,
          globalGrants: [
            for (final role in globalRoles) AuthorizationGrant(roleName: role),
          ],
          clubAssignments: clubAssignments,
        ),
      ),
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

List<String> _routes(UserEntity? user) =>
    shellNavItemsForTesting(user).map((i) => i.route).toList();

void main() {
  group('shell navigation of a linked device', () {
    test('same four tabs as an adult, even with a role that has no screens',
        () {
      // El rol real del menor trae coordinación y ninguna pantalla de la barra.
      final device = UserEntity(
        id: 'kid-1',
        postRegisterComplete: true,
        principal: const PrincipalInfo(
          kind: PrincipalKind.linkedDevice,
          device: DeviceInfo(linkedDeviceId: 'd1', label: 'Tablet'),
        ),
        authorization: withDerivedCapabilities(
          const AuthorizationSnapshot(
            effectivePermissions: [],
            globalGrants: [AuthorizationGrant(roleName: 'coordinator')],
          ),
        ),
      );

      expect(_routes(device), [
        RouteNames.homeDashboard,
        RouteNames.homeClasses,
        RouteNames.homeActivities,
        RouteNames.homeProfile,
      ]);
    });
  });

  group('coordination tab in the shell navigation', () {
    const coordinatorPermissions = ['classes:read', 'activities:read'];

    test('a coordinator with a club sees 5 tabs, coordination before profile',
        () {
      final items = shellNavItemsForTesting(
        _user(
          globalRoles: const ['coordinator'],
          permissions: coordinatorPermissions,
          clubAssignments: const [_activeClubGrant],
        ),
      );

      expect(items.map((i) => i.route), [
        RouteNames.homeDashboard,
        RouteNames.homeClasses,
        RouteNames.homeActivities,
        RouteNames.coordinator,
        RouteNames.homeProfile,
      ]);
      expect(
        items.firstWhere((i) => i.route == RouteNames.coordinator).labelKey,
        'router.nav.coordination',
      );
    });

    test(
        'a coordinator without a club gets the hub as home: Coordination and '
        'Profile, with NO duplicate fifth coordination tab', () {
      final user = _user(globalRoles: const ['coordinator']);
      final items = shellNavItemsForTesting(user);

      expect(
        items.map((i) => i.route),
        [RouteNames.homeDashboard, RouteNames.homeProfile],
      );
      // The home tab is the hub (the dashboard draws it) and carries the
      // coordination label; the shell's own coordination tab is not added.
      expect(items.first.labelKey, 'router.nav.coordination');
      expect(
        items.map((i) => i.route),
        isNot(contains(RouteNames.coordinator)),
      );
      expect(
        items.where((i) => i.labelKey == 'router.nav.coordination'),
        hasLength(1),
      );
    });

    test('a coordinator who is also a pastor without a club gets the same', () {
      final items = shellNavItemsForTesting(
        _user(globalRoles: const ['coordinator', 'pastor']),
      );

      expect(
        items.map((i) => i.route),
        [RouteNames.homeDashboard, RouteNames.homeProfile],
      );
      expect(items.first.labelKey, 'router.nav.coordination');
    });

    test(
        'a coordinator whose only membership is pending keeps coordination '
        '(it bypasses the club operational surface check)', () {
      final routes = _routes(
        _user(
          globalRoles: const ['coordinator'],
          permissions: coordinatorPermissions,
          clubAssignments: const [_pendingClubGrant],
        ),
      );

      expect(routes, contains(RouteNames.coordinator));
      // Club tabs still require the club surface.
      expect(routes, isNot(contains(RouteNames.homeClasses)));
      expect(routes, isNot(contains(RouteNames.homeActivities)));
      expect(routes.indexOf(RouteNames.coordinator),
          lessThan(routes.indexOf(RouteNames.homeProfile)));
    });

    test('a regular member does not see coordination', () {
      final routes = _routes(
        _user(
          permissions: coordinatorPermissions,
          clubAssignments: const [_activeClubGrant],
        ),
      );

      expect(routes, isNot(contains(RouteNames.coordinator)));
      expect(routes, [
        RouteNames.homeDashboard,
        RouteNames.homeClasses,
        RouteNames.homeActivities,
        RouteNames.homeProfile,
      ]);
    });

    test('without an authorization snapshot the tab is hidden', () {
      const user = UserEntity(id: 'u1', email: 'u1@example.com');
      expect(_routes(user), isNot(contains(RouteNames.coordinator)));
      expect(_routes(null), isNot(contains(RouteNames.coordinator)));
    });

    test('a pastor without a club keeps the pastor navigation', () {
      final items = shellNavItemsForTesting(
        _user(globalRoles: const ['pastor']),
      );
      expect(
        items.map((i) => i.route),
        [
          RouteNames.homeDashboard,
          RouteNames.pastorClubs,
          RouteNames.homeProfile,
        ],
      );
      expect(items.first.labelKey, 'router.nav.authorizations');
    });
  });

  group('coordinator routes', () {
    Future<GoRouter> setUpRouter(WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final container = createTestContainer(
        overrides: [
          authNotifierProvider.overrideWith(
            () => _FakeAuthNotifier(
              _user(globalRoles: const ['coordinator']),
            ),
          ),
          appBootstrapProvider.overrideWith(_ReadyBootstrap.new),
        ],
      );
      final router = container.read(routerProvider);
      addTearDown(() {
        router.dispose();
      });
      await container.read(authNotifierProvider.future);
      await container.read(appBootstrapProvider.future);
      return router;
    }

    bool insideShell(RouteMatchList list) =>
        list.matches.first is ShellRouteMatch;

    testWidgets('coordination is the fifth shell branch rooted at /coordinator',
        (tester) async {
      final router = await setUpRouter(tester);
      // The app has more than one shell (e.g. the linked-device one): the
      // member shell is the one that has the coordination root branch.
      final shell = router.configuration.routes
          .whereType<StatefulShellRoute>()
          .singleWhere((s) => s.branches.length == 7);

      // Branch 5 is supervision (appended after coordination) and branch 6
      // the pastor clubs.
      expect(shell.branches, hasLength(7));
      final root = shell.branches[4].routes.single as GoRoute;
      expect(root.path, RouteNames.coordinator);
      expect(
        root.routes.whereType<GoRoute>().map((r) => r.path),
        unorderedEquals(['evidence-review', 'clubs', 'sla', 'reports']),
      );
      final supervision = shell.branches[5].routes.single as GoRoute;
      expect(supervision.path, RouteNames.supervision);
      final pastorClubs = shell.branches[6].routes.single as GoRoute;
      expect(pastorClubs.path, RouteNames.pastorClubs);
    });

    testWidgets('tab root and drill-ins keep their full paths inside the shell',
        (tester) async {
      final router = await setUpRouter(tester);

      for (final path in [
        RouteNames.coordinator,
        RouteNames.coordinatorEvidenceReview,
        RouteNames.coordinatorClubs,
        RouteNames.coordinatorSla,
        RouteNames.coordinatorReports,
      ]) {
        final match = router.configuration.findMatch(Uri.parse(path));
        expect(match.isError, isFalse, reason: path);
        expect(match.fullPath, path, reason: path);
        expect(insideShell(match), isTrue, reason: path);
      }
    });

    testWidgets(
        'evidence detail does not collide with the nested list child: it '
        'resolves to the top-level route outside the shell', (tester) async {
      final router = await setUpRouter(tester);

      final match = router.configuration.findMatch(
        Uri.parse(RouteNames.coordinatorEvidenceReviewDetail('class', '42')),
      );

      expect(match.isError, isFalse);
      expect(
        match.fullPath,
        RouteNames.coordinatorEvidenceReviewDetailRoute,
      );
      expect(insideShell(match), isFalse);
      expect(match.pathParameters, {'type': 'class', 'id': '42'});
    });

    testWidgets('retired coordinator tab routes no longer exist',
        (tester) async {
      final router = await setUpRouter(tester);

      for (final path in [
        '/coordinator/coord-activities',
        '/coordinator/coord-profile',
      ]) {
        expect(
          router.configuration.findMatch(Uri.parse(path)).isError,
          isTrue,
          reason: path,
        );
      }
    });
  });
}
