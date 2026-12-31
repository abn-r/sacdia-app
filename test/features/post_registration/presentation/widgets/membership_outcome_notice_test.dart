import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/auth/data/models/user_model.dart';
import 'package:sacdia_app/features/auth/domain/entities/club_membership_outcome.dart';
import 'package:sacdia_app/features/post_registration/presentation/widgets/membership_outcome_notice.dart';

import '../../../../support/l10n_test_support.dart';

Map<String, dynamic> _me(Object? outcome) => {
      'user_id': 'user-1',
      'email': 'mateo@example.com',
      'last_club_membership_outcome': outcome,
    };

void main() {
  setUpAll(loadSpanishTranslations);

  group('last_club_membership_outcome parsing (R5-04)', () {
    test('absent or null field (older server) is null', () {
      expect(
        UserModel.fromCustomApi(const {'user_id': 'u', 'email': 'e@x.com'})
            .lastClubMembershipOutcome,
        isNull,
      );
      expect(
        UserModel.fromCustomApi(_me(null)).lastClubMembershipOutcome,
        isNull,
      );
    });

    test('a rejection with its reason is parsed', () {
      final user = UserModel.fromCustomApi(_me({
        'status': 'rejected',
        'club_name': 'Club Orión',
        'club_type_name': 'Guías Mayores',
        'reason': '  Club equivocado ',
        'decided_at': '2026-12-04T17:00:00.000Z',
      }));
      expect(
        user.lastClubMembershipOutcome,
        ClubMembershipOutcome(
          status: ClubMembershipOutcomeStatus.rejected,
          clubName: 'Club Orión',
          clubTypeName: 'Guías Mayores',
          reason: 'Club equivocado',
          decidedAt: DateTime.utc(2026, 12, 4, 17),
        ),
      );
    });

    test('an expiry never carries a reason', () {
      final outcome = UserModel.fromCustomApi(_me({
        'status': 'expired',
        'club_name': 'Club Orión',
        'reason': 'x',
      })).lastClubMembershipOutcome;
      expect(outcome?.status, ClubMembershipOutcomeStatus.expired);
      expect(outcome?.reason, isNull);
    });

    test('an unknown status or a malformed value is null', () {
      expect(
        UserModel.fromCustomApi(_me({'status': 'cancelled'}))
            .lastClubMembershipOutcome,
        isNull,
      );
      expect(
        UserModel.fromCustomApi(_me('rejected')).lastClubMembershipOutcome,
        isNull,
      );
    });
  });

  group('membershipOutcomeText', () {
    test('a rejection names the club and adds the reason', () {
      final text = membershipOutcomeText(const ClubMembershipOutcome(
        status: ClubMembershipOutcomeStatus.rejected,
        clubName: 'Club Orión',
        clubTypeName: 'Guías Mayores',
        reason: 'Club equivocado',
      ));
      expect(text, contains('Club Orión (Guías Mayores)'));
      expect(text, contains('no fue aceptada'));
      expect(text, contains('Motivo: Club equivocado'));
    });

    test('an expiry without a club name uses the generic text', () {
      final text = membershipOutcomeText(const ClubMembershipOutcome(
        status: ClubMembershipOutcomeStatus.expired,
      ));
      expect(text, contains('La solicitud anterior venció sin respuesta'));
      expect(text, isNot(contains('Motivo')));
    });
  });
}
