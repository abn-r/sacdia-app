import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/members/data/models/club_member_model.dart';

void main() {
  group('ClubMemberModel.fromJson', () {
    test('a payload without is_enrolled is NOT enrolled (R1-19)', () {
      final member = ClubMemberModel.fromJson({
        'user_id': 'user-9',
        'name': 'Aspirante',
      });

      expect(member.isEnrolled, isFalse);
    });

    test('is_enrolled true/false from the members list is honored', () {
      expect(
        ClubMemberModel.fromJson({'user_id': 'a', 'is_enrolled': true})
            .isEnrolled,
        isTrue,
      );
      expect(
        ClubMemberModel.fromJson({'user_id': 'b', 'is_enrolled': false})
            .isEnrolled,
        isFalse,
      );
    });

    test('parses backend current_class class_id projection', () {
      final member = ClubMemberModel.fromJson({
        'assignment_id': 'assignment-1',
        'user_id': 'user-1',
        'user': {
          'user_id': 'user-1',
          'name': 'Cley Rey',
          'paternal_last_name': 'Ramírez',
        },
        'current_class': {
          'class_id': 6,
          'name': 'Guía',
          'enrollment_id': 55,
          'ecclesiastical_year_id': 2026,
        },
        'is_enrolled': true,
      });

      expect(member.currentClass, 'Guía');
      expect(member.currentClassId, 6);
    });

    test('parses every role of club_roles and skips broken items', () {
      final member = ClubMemberModel.fromJson({
        'user_id': 'user-1',
        'club_roles': [
          {'assignment_id': 'a-1', 'role_name': 'secretary'},
          {'assignment_id': null, 'role_name': 'counselor'},
          'garbage',
          {'assignment_id': 'a-2', 'role_name': 'instructor'},
        ],
      });

      expect(member.clubRoles.map((r) => r.assignmentId), ['a-1', 'a-2']);
      expect(member.roleNames, ['secretary', 'instructor']);
    });

    test('parses flat current_class_name/current_class_id fallback', () {
      final member = ClubMemberModel.fromJson({
        'user_id': 'user-2',
        'name': 'Ana',
        'current_class_name': 'Amigo',
        'current_class_id': '1',
      });

      expect(member.currentClass, 'Amigo');
      expect(member.currentClassId, 1);
    });

    test('parses class counselor eligibility from backend projection', () {
      final member = ClubMemberModel.fromJson({
        'user_id': 'user-3',
        'name': 'Luis',
        'class_counselor_eligible': true,
      });

      expect(member.classCounselorEligible, isTrue);
    });

    test('parses guide major class for section board members', () {
      final member = ClubMemberModel.fromJson({
        'user_id': 'user-4',
        'name': 'Secretary',
        'roles': {'role_name': 'secretary'},
        'guide_major_class': {
          'enrollment_id': 9,
          'class_id': 20,
          'name': 'Guía Mayor',
          'investiture_status': 'completed',
          'active': true,
        },
        'class_counselor_eligible': true,
      });

      expect(member.guideMajorClassName, 'Guía Mayor');
      expect(member.clubRole, 'secretary');
      expect(member.isSectionBoard, isTrue);
      expect(member.hasGuideMajorClass, isTrue);
      expect(member.currentClass, isNull);
    });
  });
}
