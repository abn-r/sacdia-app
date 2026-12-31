import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/members/domain/entities/club_member.dart';

ClubMember _member(String? role) =>
    ClubMember(userId: 'u1', name: 'Test', clubRole: role);

void main() {
  group('ClubMember.isSectionBoard', () {
    test('is true for the seven board roles', () {
      for (final role in const [
        'director',
        'deputy-director',
        'secretary',
        'treasurer',
        'secretary-treasurer',
        'counselor',
        'instructor',
      ]) {
        expect(_member(role).isSectionBoard, isTrue, reason: role);
      }
    });

    test('tolerates case, underscores, spaces and padding', () {
      expect(_member('Deputy_Director').isSectionBoard, isTrue);
      expect(_member('SECRETARY_TREASURER').isSectionBoard, isTrue);
      expect(_member(' deputy director ').isSectionBoard, isTrue);
      expect(_member('Instructor').isSectionBoard, isTrue);
    });

    test('is false for member, unknown, empty and null', () {
      expect(_member('member').isSectionBoard, isFalse);
      expect(_member('miembro').isSectionBoard, isFalse);
      expect(_member('').isSectionBoard, isFalse);
      expect(_member(null).isSectionBoard, isFalse);
    });
  });

  group('mergeMembersByPerson', () {
    const roles = [
      ClubRoleHeld(assignmentId: 'a-1', roleName: 'secretary'),
      ClubRoleHeld(assignmentId: 'a-2', roleName: 'instructor'),
    ];
    ClubMember row(String id, String role,
            {List<ClubRoleHeld> held = const []}) =>
        ClubMember(userId: id, name: id, clubRole: role, clubRoles: held);

    test('two assignments are one entry with both roles', () {
      final merged = mergeMembersByPerson([
        row('u1', 'member', held: roles),
        row('u2', 'member'),
        row('u1', 'instructor', held: roles),
        row('u1', 'secretary', held: roles),
      ]);

      expect(merged.map((m) => m.userId), ['u1', 'u2']);
      expect(merged.first.roleNames, ['secretary', 'instructor']);
      expect(merged.last.roleNames, ['member']);
    });

    test('a server without club_roles keeps the row that says another role',
        () {
      final merged = mergeMembersByPerson([
        row('u1', 'secretary'),
        row('u1', 'instructor'),
        row('u1', 'member'),
      ]);

      expect(merged.map((m) => m.clubRole), ['secretary', 'instructor']);
    });
  });
}
