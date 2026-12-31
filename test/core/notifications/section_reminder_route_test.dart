import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/notifications/finances_reminder_push_route.dart';
import 'package:sacdia_app/core/notifications/section_reminder_route.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';

AuthorizationGrant _grant(String id, int sectionId, {String? status}) =>
    AuthorizationGrant(
      assignmentId: id,
      roleName: 'treasurer',
      permissions: const [],
      clubId: 1,
      sectionId: sectionId,
      status: status,
    );

UserEntity _userWith(List<AuthorizationGrant> grants, {String? active}) =>
    UserEntity(
      id: 'u-1',
      email: 'a@b.c',
      postRegisterComplete: true,
      authorization: AuthorizationSnapshot(
        effectivePermissions: const [],
        clubAssignments: grants,
        activeAssignmentId: active,
      ),
    );

const _teen = UserEntity(
  id: 'u-2',
  email: 't@b.c',
  principal: PrincipalInfo(
    kind: PrincipalKind.supervisedUser,
    supervision: SupervisionInfo(status: SupervisionStatus.active),
  ),
);

void main() {
  const route = RouteNames.homeFinances;
  final user = _userWith(
    [_grant('a-1', 166), _grant('a-2', 167)],
    active: 'a-1',
  );

  SectionReminderDestination? destination(
    UserEntity? u, {
    int? section,
    bool acting = false,
  }) =>
      sectionReminderDestinationFor(
        u,
        acting: acting,
        routeFor: financesReminderRouteFor,
        clubSectionId: section,
      );

  group('sectionReminderDestinationFor', () {
    test('switches to the notified section when the user has an assignment',
        () {
      final dest = destination(user, section: 167);

      expect(dest!.route, route);
      expect(dest.switchToAssignmentId, 'a-2');
    });

    test('does not switch when the section is already the active one', () {
      final dest = destination(user, section: 166);

      expect(dest!.route, route);
      expect(dest.switchToAssignmentId, isNull);
    });

    test('never escalates to a section the user has no assignment in', () {
      final dest = destination(user, section: 999);

      expect(dest!.route, route);
      expect(dest.switchToAssignmentId, isNull);
    });

    test('ignores an assignment that is not active', () {
      final withInactive = _userWith(
        [
          _grant('a-1', 166),
          _grant('a-2', 167, status: 'pending'),
          _grant('a-3', 168, status: 'designated'),
        ],
        active: 'a-1',
      );

      for (final section in [167, 168]) {
        expect(
          destination(withInactive, section: section)!.switchToAssignmentId,
          isNull,
          reason: '$section',
        );
      }
    });

    test('takes the first active assignment of the section', () {
      final twice = _userWith(
        [_grant('a-1', 166), _grant('a-2', 167), _grant('a-3', 167)],
        active: 'a-1',
      );

      expect(destination(twice, section: 167)!.switchToAssignmentId, 'a-2');
    });

    test('keeps the current route without a section id', () {
      final dest = destination(user);

      expect(dest!.route, route);
      expect(dest.switchToAssignmentId, isNull);
    });

    test('no destination when acting, limited or without a user', () {
      expect(destination(user, section: 167, acting: true), isNull);
      expect(destination(_teen, section: 167), isNull);
      expect(destination(null, section: 167), isNull);
    });
  });

  group('resolveSectionReminderRoute', () {
    Future<String?> resolve({
      UserEntity? u,
      int? section,
      bool acting = false,
      required Future<bool> Function(String) switchContext,
    }) =>
        resolveSectionReminderRoute(
          readUser: () => u,
          acting: acting,
          routeFor: financesReminderRouteFor,
          switchContext: switchContext,
          clubSectionId: section,
        );

    test('switches first, then returns the route', () async {
      final calls = <String>[];

      final result = await resolve(
        u: user,
        section: 167,
        switchContext: (id) async {
          calls.add(id);
          return true;
        },
      );

      expect(calls, ['a-2']);
      expect(result, route);
    });

    test('does not touch the context for the same, unknown or null section',
        () async {
      final calls = <String>[];
      Future<bool> record(String id) async {
        calls.add(id);
        return true;
      }

      for (final section in <int?>[166, 999, null]) {
        expect(
          await resolve(u: user, section: section, switchContext: record),
          route,
          reason: '$section',
        );
      }
      expect(calls, isEmpty);
    });

    test('never switches when acting, limited or without a user', () async {
      final calls = <String>[];
      Future<bool> record(String id) async {
        calls.add(id);
        return true;
      }

      expect(
        await resolve(
          u: user,
          section: 167,
          acting: true,
          switchContext: record,
        ),
        isNull,
      );
      expect(
        await resolve(u: _teen, section: 167, switchContext: record),
        isNull,
      );
      expect(await resolve(section: 167, switchContext: record), isNull);
      expect(calls, isEmpty);
    });

    test('a failed or throwing switch falls back to the current context',
        () async {
      expect(
        await resolve(
          u: user,
          section: 167,
          switchContext: (_) async => false,
        ),
        route,
      );
      expect(
        await resolve(
          u: user,
          section: 167,
          switchContext: (_) async => throw Exception('network'),
        ),
        route,
      );
    });
  });
}
