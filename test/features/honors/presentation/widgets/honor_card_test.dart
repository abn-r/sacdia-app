import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/honors/domain/entities/honor.dart';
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
  });
}
