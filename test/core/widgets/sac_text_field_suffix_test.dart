import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';

void main() {
  testWidgets('un ícono suelto como sufijo conserva su tamaño', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SacTextField(
            controller: TextEditingController(),
            label: 'Dirección',
            suffix: const HugeIcon(
              icon: HugeIcons.strokeRoundedArrowRight01,
              color: Colors.black,
              size: 18,
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(HugeIcon)), const Size.square(18));
  });
}
