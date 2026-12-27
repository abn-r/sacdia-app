import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/widgets/sac_progress_bar.dart';
import 'package:sacdia_app/features/honors/domain/entities/honor.dart';
import 'package:sacdia_app/features/honors/domain/entities/user_honor.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_badge_image.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_card.dart';

void main() {
  group('HonorCard', () {
    testWidgets(
        'decodes the patch by height only so its own shape is not flattened',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 180,
                height: 220,
                child: HonorCard(
                  honor: const Honor(
                    id: 1,
                    name: 'Glaciares',
                    categoryId: 1,
                    imageUrl: 'https://example.com/glaciares.png',
                  ),
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final badge = tester.widget<HonorBadgeImage>(
        find.byType(HonorBadgeImage),
      );

      expect(badge.memCacheWidth, isNull);
      expect(badge.memCacheHeight, 156);
    });

    Future<void> pumpEnrolled(WidgetTester tester, UserHonor userHonor) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HonorCard(
                honor: const Honor(id: 1, name: 'Abejas', categoryId: 1),
                userHonor: userHonor,
                progressPercentage: 0,
                completedCount: 0,
                totalRequirements: 7,
                onTap: () {},
              ),
            ),
          ),
        );

    UserHonor enrolled({
      String status = 'IN_PROGRESS',
      HonorCompletionMode mode = HonorCompletionMode.inApp,
    }) =>
        UserHonor(
          id: 1,
          honorId: 1,
          userId: 'u',
          active: true,
          validationStatus: status,
          completionMode: mode,
          date: DateTime(2026, 12, 22),
        );

    testWidgets('requirement progress only while it is worked in the app',
        (tester) async {
      await pumpEnrolled(tester, enrolled());
      expect(find.text('0/7'), findsOneWidget);
      expect(find.byType(SacProgressBar), findsOneWidget);

      await pumpEnrolled(tester, enrolled(status: 'APPROVED'));
      expect(find.text('0/7'), findsNothing);

      await pumpEnrolled(tester, enrolled(mode: HonorCompletionMode.external));
      expect(find.text('0/7'), findsNothing);
    });
  });
}
