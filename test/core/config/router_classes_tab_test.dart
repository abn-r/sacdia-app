import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/router.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';

import '../../support/capability_fixtures.dart';

/// R1-23: «Clases» solo existe para quien tiene una concesión de club.
const _activeGrant = AuthorizationGrant(
  assignmentId: 'a1',
  roleName: 'member',
  clubId: 1,
  sectionId: 4,
  status: 'active',
);

UserEntity _user({
  List<AuthorizationGrant> clubAssignments = const [],
  List<String> permissions = const ['classes:read', 'activities:read'],
  AccountMode? mode,
}) =>
    UserEntity(
      id: 'u1',
      email: 'u1@example.com',
      postRegisterComplete: true,
      serverMode: mode,
      authorization: withDerivedCapabilities(
        AuthorizationSnapshot(
          effectivePermissions: permissions,
          clubAssignments: clubAssignments,
          activeAssignmentId: clubAssignments.isEmpty ? null : 'a1',
        ),
      ),
    );

List<String> _routes(UserEntity user) =>
    shellNavItemsForTesting(user).map((i) => i.route).toList();

void main() {
  test('an adult with an active club keeps the Classes tab', () {
    expect(
      _routes(_user(clubAssignments: [_activeGrant])),
      contains(RouteNames.homeClasses),
    );
  });

  test('a supervised teen that belongs to a club keeps the Classes tab', () {
    expect(
      _routes(
        _user(
          clubAssignments: [_activeGrant],
          mode: AccountMode.teenSupervised,
        ),
      ),
      contains(RouteNames.homeClasses),
    );
  });

  test('a user with no club grant has no Classes tab', () {
    expect(_routes(_user()), isNot(contains(RouteNames.homeClasses)));
  });

  test('a scheduled (designated) director without a club has no Classes tab',
      () {
    final designated = _user(
      clubAssignments: [
        const AuthorizationGrant(
          assignmentId: 'a9',
          roleName: 'director',
          clubId: 1,
          sectionId: 4,
          status: 'designated',
        ),
      ],
    );

    expect(_routes(designated), isNot(contains(RouteNames.homeClasses)));
  });

  test('a linked device (no club grant of its own) keeps the Classes tab', () {
    final device = UserEntity(
      id: 'kid-1',
      postRegisterComplete: true,
      principal: const PrincipalInfo(
        kind: PrincipalKind.linkedDevice,
        device: DeviceInfo(linkedDeviceId: 'd1', label: 'Tablet'),
      ),
      authorization: withDerivedCapabilities(const AuthorizationSnapshot()),
    );

    expect(_routes(device), contains(RouteNames.homeClasses));
  });
}
