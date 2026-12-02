import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
