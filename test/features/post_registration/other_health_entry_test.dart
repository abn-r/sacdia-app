import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/post_registration/data/models/allergy_model.dart';
import 'package:sacdia_app/features/post_registration/data/models/medicine_model.dart';
import 'package:sacdia_app/features/post_registration/presentation/providers/personal_info_providers.dart';
import 'package:sacdia_app/features/post_registration/presentation/views/allergies_selection_view.dart';
import 'package:sacdia_app/features/post_registration/presentation/views/medicines_selection_view.dart';
import 'package:sacdia_app/features/post_registration/presentation/widgets/other_health_entry.dart';

import '../family/family_test_harness.dart';

const _otherId = 99;

class _Allergies extends UserAllergiesNotifier {
  _Allergies(this._saved, this._sent);
  final List<AllergyModel> _saved;
  final List<List<AllergyEntry>> _sent;

  @override
  Future<List<AllergyModel>> build() async => _saved;
  @override
  Future<void> refresh() async {}
  @override
  Future<void> saveAll(List<AllergyEntry> entries) async => _sent.add(entries);
}

class _Medicines extends UserMedicinesNotifier {
  _Medicines(this._sent);
  final List<List<MedicineEntry>> _sent;

  @override
  Future<List<MedicineModel>> build() async => const [];
  @override
  Future<void> refresh() async {}
  @override
  Future<void> saveAll(List<MedicineEntry> entries) async => _sent.add(entries);
}

class _NoneState extends HealthNoneStateNotifier {
  @override
  Future<HealthNoneState> build() async => const HealthNoneState();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  Future<void> pump(WidgetTester tester, Widget view, List overrides) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpFamilyApp(
      tester,
      overrides: [
        authNotifierProvider.overrideWith(() => FakeAuthNotifier(guardianUser)),
        healthNoneStateProvider.overrideWith(_NoneState.new),
        ...overrides.cast(),
      ],
      routes: [
        GoRoute(
          path: '/',
          builder: (context, __) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => view)),
              child: const Text('open'),
            ),
          ),
        ),
      ],
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<List<List<AllergyEntry>>> pumpAllergies(
    WidgetTester tester, {
    List<AllergyModel> saved = const [],
  }) async {
    final sent = <List<AllergyEntry>>[];
    await pump(tester, const AllergiesSelectionView(), [
      allergiesCatalogProvider.overrideWith((ref) async => const [
            AllergyModel(id: 1, name: 'Polen'),
            AllergyModel(id: _otherId, name: 'Otra', isOther: true),
          ]),
      userAllergiesProvider.overrideWith(() => _Allergies(saved, sent)),
    ]);
    return sent;
  }

  Finder field() => find.descendant(
        of: find.byType(OtherHealthField),
        matching: find.byType(TextField),
      );
  Finder search() => find.byType(TextField).first;

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  testWidgets('a search without results offers to add what was typed',
      (tester) async {
    final sent = await pumpAllergies(tester);

    await tester.enterText(search(), 'Níspero');
    await tester.pumpAndSettle();
    expect(find.text('Polen'), findsNothing);
    await tester.tap(find.text('Agregar «Níspero»'));
    await tester.pumpAndSettle();
    await save(tester);

    expect(sent.single.single.toJson(),
        {'id': _otherId, 'severity': 'leve', 'other_text': 'Níspero'});
  });

  testWidgets('it is not saved empty', (tester) async {
    final sent = await pumpAllergies(tester);

    await tester.tap(find.text('Otra alergia'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(sent, isEmpty);
    expect(find.text('Escribe cuál es la alergia'), findsWidgets);

    await tester.enterText(field(), '  Kiwi dorado ');
    await tester.pumpAndSettle();
    await save(tester);
    expect(sent.single.single.otherText, 'Kiwi dorado');
  });

  testWidgets('a second search is added to the registered text',
      (tester) async {
    final sent = await pumpAllergies(tester, saved: const [
      AllergyModel(id: 1, name: 'Polen', severity: AllergySeverity.alta),
      AllergyModel(
        id: _otherId,
        name: 'Níspero',
        otherText: 'Níspero',
        severity: AllergySeverity.media,
      ),
    ]);

    await tester.enterText(search(), 'Sésamo negro');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar «Sésamo negro»'));
    await tester.pumpAndSettle();
    expect(field(), findsOneWidget);
    await save(tester);

    expect(sent.single.map((e) => e.toJson()), [
      {'id': 1, 'severity': 'alta'},
      {
        'id': _otherId,
        'severity': 'media',
        'other_text': 'Níspero, Sésamo negro',
      },
    ]);
  });

  testWidgets('medicines: the text travels with the dose', (tester) async {
    final sent = <List<MedicineEntry>>[];
    await pump(tester, const MedicinesSelectionView(), [
      medicinesCatalogProvider.overrideWith((ref) async => const [
            MedicineModel(id: _otherId, name: 'Otro', isOther: true),
          ]),
      userMedicinesProvider.overrideWith(() => _Medicines(sent)),
    ]);

    await tester.tap(find.text('Otro medicamento'));
    await tester.pumpAndSettle();
    await tester.enterText(field(), 'Jarabe de hedera');
    await tester.enterText(find.byType(TextField).last, '5 ml');
    await tester.pumpAndSettle();
    await save(tester);

    expect(sent.single.single.toJson(),
        {'id': _otherId, 'dose': '5 ml', 'other_text': 'Jarabe de hedera'});
  });
}
