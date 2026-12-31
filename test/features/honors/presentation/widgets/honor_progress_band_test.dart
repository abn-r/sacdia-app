import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/widgets/sac_badge.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_progress_band.dart';

import '../../../../support/l10n_test_support.dart';

void main() {
  setUpAll(loadSpanishTranslations);

  Future<void> pumpBand(WidgetTester tester, {Widget? badge}) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HonorProgressBand(
            bandColor: const Color(0xFF1B5E20),
            honorName: 'Arte de acampar',
            categoryName: 'Naturaleza',
            badge: badge,
            metaLabel: 'Básico · General',
            topInset: 0,
          ),
        ),
      ),
    );
  }

  testWidgets('the patch never gets a ring', (tester) async {
    await pumpBand(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.descendant(
        of: find.byType(HonorProgressBand),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });

  testWidgets('carries the identity only: no step path', (tester) async {
    await pumpBand(tester);

    expect(find.text('Naturaleza'), findsOneWidget);
    expect(find.text('Arte de acampar'), findsOneWidget);
    expect(find.text('Básico · General'), findsOneWidget);
    expect(find.byKey(const ValueKey('honor-step-path')), findsNothing);
    expect(find.text('Trabajando'), findsNothing);
  });

  testWidgets('shows the status badge before the meta line', (tester) async {
    await pumpBand(
      tester,
      badge: const SacBadge.success(label: 'Validada'),
    );

    expect(find.byType(SacBadge), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(SacBadge)).dx,
      lessThan(tester.getTopLeft(find.text('Básico · General')).dx),
    );
  });
}
