import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:sacdia_app/features/honors/domain/entities/user_honor.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_history_cards.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_signed_evidence_image.dart';

import '../../../../support/riverpod_test_support.dart';

void main() {
  group('HonorExternalWorkHistoryCard', () {
    testWidgets(
        'limits one side of the evidence thumbnail so the photo is cropped, '
        'not squashed', (tester) async {
      await tester.pumpWidget(
        testProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: HonorExternalWorkHistoryCard(
                  userHonor: UserHonor(
                    id: 1,
                    honorId: 1,
                    userId: 'user-1',
                    images: const ['https://example.com/evidence.jpg'],
                    date: DateTime(2026, 6, 11),
                  ),
                  categoryColor: Colors.teal,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final image = tester.widget<HonorSignedEvidenceImage>(
        find.byType(HonorSignedEvidenceImage),
      );

      expect(image.memCacheWidth, isNull);
      expect(image.memCacheHeight, 168);
      expect(image.fit, BoxFit.cover);
    });
  });

  group('HonorValidationHistoryCard', () {
    testWidgets('the enrollment date is the calendar day, with no time',
        (tester) async {
      // Sent by the API as midnight UTC. Formatting it as a local date-time
      // shows the day before at 18:00 west of UTC.
      final enrolled = DateTime.utc(2026, 12, 2);
      await tester.pumpWidget(
        testProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: HonorValidationHistoryCard(
                  userHonor: UserHonor(
                    id: 1,
                    honorId: 1,
                    userId: 'user-1',
                    validationStatus: 'APPROVED',
                    date: enrolled,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final expected = DateFormat('d MMM yyyy').format(DateTime(2026, 12, 2));
      expect(find.text(expected), findsOneWidget);
    });
  });
}
