import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/utils/date_formatter.dart';
import 'package:sacdia_app/core/widgets/status_progress/status_progress.dart';
import 'package:sacdia_app/features/honors/domain/entities/user_honor.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_state_panel.dart';

import '../../../../support/l10n_test_support.dart';

void main() {
  setUpAll(loadSpanishTranslations);

  final submittedAt = DateTime(2026, 11, 20);
  final validatedAt = DateTime(2026, 11, 28);

  UserHonor userHonor(String status) => UserHonor(
        id: 1,
        honorId: 7,
        userId: 'user-1',
        validationStatus: status,
        date: DateTime(2026, 8, 12),
        submittedAt: status == 'IN_PROGRESS' ? null : submittedAt,
        validatedAt: status == 'APPROVED' ? validatedAt : null,
      );

  Future<void> pumpPanel(
    WidgetTester tester,
    UserHonor value, {
    HonorWorkStep? step,
    int? percent,
    String? workingMessage,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: HonorStatePanel(
              userHonor: value,
              honorName: 'Vida marina',
              step: step,
              percent: percent,
              workingMessage: workingMessage,
            ),
          ),
        ),
      ),
    );
  }

  SacStatePanel panel(WidgetTester tester) =>
      tester.widget<SacStatePanel>(find.byType(SacStatePanel));

  testWidgets('working: percent in the title, the next step and step 2',
      (tester) async {
    await pumpPanel(
      tester,
      userHonor('IN_PROGRESS'),
      percent: 40,
      workingMessage: 'Llevas 4 de 10 requisitos.',
    );

    expect(find.text('Trabajando · 40%'), findsOneWidget);
    expect(find.text('Llevas 4 de 10 requisitos.'), findsOneWidget);
    expect(find.text('Paso 2 de 4'), findsOneWidget);
    expect(panel(tester).style.kind, SacStatusKind.pending);
  });

  testWidgets('returned: still working, in the rejected style', (tester) async {
    await pumpPanel(tester, userHonor('REJECTED'), percent: 80);

    expect(find.text('Trabajando · 80%'), findsOneWidget);
    expect(
      find.text(
        'Fue rechazada: revisa el motivo y vuelve a enviarla.',
      ),
      findsOneWidget,
    );
    expect(panel(tester).style.kind, SacStatusKind.rejected);
  });

  testWidgets('in review and validated carry their date', (tester) async {
    await pumpPanel(tester, userHonor('PENDING_REVIEW'));
    expect(find.text('En revisión'), findsOneWidget);
    expect(
      find.text(
        'Enviada el ${SacDateFormatter.dateShort(submittedAt)}. '
        'Te avisamos cuando la revisen.',
      ),
      findsOneWidget,
    );
    expect(find.text('Paso 3 de 4'), findsOneWidget);

    await pumpPanel(tester, userHonor('APPROVED'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 4 de 4'), findsOneWidget);
    expect(panel(tester).style.kind, SacStatusKind.validated);
  });

  testWidgets('the step can be overridden (enrolled, no mode yet)',
      (tester) async {
    await pumpPanel(
      tester,
      userHonor('IN_PROGRESS'),
      step: HonorWorkStep.enrolled,
    );

    expect(find.text('Inscrita'), findsOneWidget);
    expect(find.text('Paso 1 de 4'), findsOneWidget);
  });

  testWidgets('tapping opens every state, with "Rechazada" set apart',
      (tester) async {
    await pumpPanel(tester, userHonor('REJECTED'), percent: 80);

    await tester.tap(find.byType(HonorStatePanel));
    await tester.pumpAndSettle();

    expect(find.byType(SacStatesSheet), findsOneWidget);
    final sheet = tester.widget<SacStatesSheet>(find.byType(SacStatesSheet));
    expect(sheet.title, 'Estados de la especialidad');
    expect(sheet.subtitle, 'Vida marina');
    expect(
      sheet.steps.map((s) => (s.title, s.kind)).toList(),
      [
        ('Inscrita', SacStateKind.done),
        ('Trabajando', SacStateKind.current),
        ('En revisión', SacStateKind.pending),
        ('Validada', SacStateKind.pending),
      ],
    );
    expect(sheet.steps[1].detail, 'Llevas 80% del trabajo');
    expect(sheet.detour?.title, 'Rechazada');
    expect(sheet.detour?.kind, SacStateKind.rejected);
  });

  testWidgets('validated: every step done but the last, which is current',
      (tester) async {
    await pumpPanel(tester, userHonor('APPROVED'));

    await tester.tap(find.byType(HonorStatePanel));
    await tester.pumpAndSettle();

    final sheet = tester.widget<SacStatesSheet>(find.byType(SacStatesSheet));
    expect(sheet.steps.map((s) => s.kind).toList(), [
      SacStateKind.done,
      SacStateKind.done,
      SacStateKind.done,
      SacStateKind.current,
    ]);
    expect(
      sheet.steps[3].detail,
      'El ${SacDateFormatter.dateShort(validatedAt)}',
    );
    expect(sheet.detour?.kind, SacStateKind.pending);
  });
}
