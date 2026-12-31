import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/honors/domain/entities/honor.dart';
import 'package:sacdia_app/features/honors/domain/entities/user_honor.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';
import 'package:sacdia_app/features/honors/presentation/views/honor_completion_view.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_badge_image.dart';

import '../../../../support/riverpod_test_support.dart';

void main() {
  group('HonorCompletionView', () {
    testWidgets(
        'decodes the patch by height only so an oval one is not flattened',
        (tester) async {
      final userHonor = UserHonor(
        id: 7,
        honorId: 1,
        userId: 'user-1',
        validate: true,
        validationStatus: 'APPROVED',
        honorName: 'Glaciares',
        date: DateTime(2026, 6, 11),
        validatedAt: DateTime(2026, 7, 1),
      );
      const honor = Honor(
        id: 1,
        name: 'Glaciares',
        categoryId: 1,
        imageUrl: 'https://example.com/glaciares.png',
      );

      await tester.pumpWidget(
        testProviderScope(
          overrides: [
            userHonorForHonorProvider(1).overrideWith((ref) => userHonor),
            userHonorsProvider.overrideWith((ref) async => [userHonor]),
            allHonorsProvider.overrideWith((ref) async => const [honor]),
          ],
          child: const MaterialApp(
            home: HonorCompletionView(honorId: 1, userHonorId: 7),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final badge = tester.widget<HonorBadgeImage>(
        find.byType(HonorBadgeImage),
      );

      expect(badge.memCacheWidth, isNull);
      expect(badge.memCacheHeight, 264);
    });
  });
}
