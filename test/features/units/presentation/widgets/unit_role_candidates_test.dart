import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/members/domain/entities/club_member.dart';
import 'package:sacdia_app/features/units/presentation/widgets/unit_member_picker_sheets.dart';

ClubMember _member(String id, String role) =>
    ClubMember(userId: id, name: id, clubRole: role);

void main() {
  final members = [
    _member('ana', 'member'),
    _member('beto', 'counselor'),
    _member('caro', 'director'),
  ];

  List<String> ids(List<ClubMember> list) => [for (final m in list) m.userId];

  test('advisors come from the board, captains from the members', () {
    expect(ids(unitRoleCandidates(members, leadsAsAdvisor: true)),
        ['beto', 'caro']);
    expect(ids(unitRoleCandidates(members, leadsAsAdvisor: false)), ['ana']);
  });

  test('who already has the role stays in the list', () {
    expect(
      ids(unitRoleCandidates(members,
          leadsAsAdvisor: true, currentUserId: 'ana')),
      ['ana', 'beto', 'caro'],
    );
  });

  test('with nobody that fits everyone is offered', () {
    final onlyMembers = [_member('ana', 'member')];
    expect(ids(unitRoleCandidates(onlyMembers, leadsAsAdvisor: true)), ['ana']);
  });
}
