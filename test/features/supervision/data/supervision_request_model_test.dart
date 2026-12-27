import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/supervision/data/models/supervision_request_model.dart';
import 'package:sacdia_app/features/supervision/domain/entities/supervision_request.dart';

void main() {
  test('status parse and apiValue', () {
    expect(SupervisionRequestStatus.parse('pending'),
        SupervisionRequestStatus.pending);
    expect(SupervisionRequestStatus.parse('APPROVED'),
        SupervisionRequestStatus.approved);
    expect(
        SupervisionRequestStatus.parse('x'), SupervisionRequestStatus.unknown);
    expect(
        SupervisionRequestStatus.parse(null), SupervisionRequestStatus.unknown);
    expect(SupervisionRequestStatus.rejected.apiValue, 'rejected');
    expect(SupervisionRequestStatus.unknown.apiValue, isNull);
  });

  test('transfer: full payload', () {
    final m = SupervisionRequestModel.fromTransferJson({
      'transfer_request_id': 'T1',
      'user_id': 'U1',
      'status': 'approved',
      'reason': 'moved',
      'from_roles': ['director', null],
      'review_comment': 'ok',
      'reviewed_at': '2026-01-02T10:00:00Z',
      'created_at': '2026-01-01T10:00:00Z',
      'user': {'user_id': 'U1', 'name': 'Ana', 'paternal_last_name': 'Lopez'},
      'reviewer': {'user_id': 'R', 'name': 'Rey', 'paternal_last_name': 'Diaz'},
      'from_section': {
        'club_section_id': 1,
        'club_types': {'name': 'Conquistadores'},
        'clubs': {'name': 'Club A'},
      },
      'to_section': {
        'club_section_id': 2,
        'club_types': {'name': 'Aventureros'},
        'clubs': {'name': 'Club B'},
      },
    });
    expect(m.id, 'T1');
    expect(m.fromRoles, ['director']);
    expect(m.status, SupervisionRequestStatus.approved);
    expect(m.personName, 'Ana Lopez');
    expect(m.personId, 'U1');
    expect(m.reviewerName, 'Rey Diaz');
    expect(m.reviewComment, 'ok');
    expect(m.reason, 'moved');
    expect(m.fromClubName, 'Club A');
    expect(m.fromSectionLabel, 'Conquistadores');
    expect(m.toClubName, 'Club B');
    expect(m.toSectionLabel, 'Aventureros');
    expect(m.createdAt, isNotNull);
    expect(m.reviewedAt, isNotNull);
  });

  test('transfer: nulls, missing clubs and malformed input never throw', () {
    final m = SupervisionRequestModel.fromTransferJson({
      'transfer_request_id': 7,
      'status': 'pending',
      'created_at': 'not a date',
      'user': {'name': 'Ana'},
      'reviewer': null,
      'from_section': {
        'club_types': {'name': 'Conquistadores'}
      },
      'to_section': 'garbage',
    });
    expect(m.id, '7');
    expect(m.personName, 'Ana');
    expect(m.createdAt, isNull);
    expect(m.reviewerName, isNull);
    expect(m.fromClubName, isNull);
    expect(m.fromSectionLabel, 'Conquistadores');
    expect(m.toSectionLabel, isNull);

    final empty = SupervisionRequestModel.fromTransferJson('nope');
    expect(empty.id, '');
    expect(empty.status, SupervisionRequestStatus.unknown);
    expect(empty.personName, '');
  });

  test('fillMissingFrom keeps known names and takes review fields', () {
    const previous = SupervisionRequest(
      id: 'T1',
      status: SupervisionRequestStatus.pending,
      personName: 'Ana',
      personId: 'U1',
      fromClubName: 'Club A',
      toClubName: 'Club B',
    );
    const updated = SupervisionRequest(
      id: 'T1',
      status: SupervisionRequestStatus.approved,
      personName: 'Ana',
      personId: 'U1',
      reviewComment: 'ok',
    );
    final merged = updated.fillMissingFrom(previous);
    expect(merged.fromClubName, 'Club A');
    expect(merged.toClubName, 'Club B');
    expect(merged.status, SupervisionRequestStatus.approved);
    expect(merged.reviewComment, 'ok');
  });
}
