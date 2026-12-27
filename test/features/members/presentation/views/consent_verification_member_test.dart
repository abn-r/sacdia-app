import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/features/members/data/models/join_request_model.dart';
import 'package:sacdia_app/features/members/domain/entities/consent_verification_result.dart';
import 'package:sacdia_app/features/members/domain/entities/join_request.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';
import 'package:sacdia_app/features/members/presentation/utils/join_request_groups.dart';
import 'package:sacdia_app/features/members/presentation/views/consent_verification_view.dart';

import '../../members_test_support.dart';

const _assignment = '12/membership-requests/req-7';

/// A minor who is already a member; only the signed form is pending.
JoinRequest _member({ConsentVerifyBlock? block, bool evidence = true}) =>
    JoinRequest(
      assignmentId: _assignment,
      userId: 'ana-7',
      name: 'Ana',
      paternalSurname: 'Pérez',
      status: JoinRequestStatus.approved,
      consentOnly: true,
      consent: JoinRequestConsent(
        guardianshipId: 'gs-7',
        status: JoinRequestConsentStatus.pending,
        evidenceUploaded: evidence,
        viewerVerifyBlock: block,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  late FakeMembersRepository repo;
  bool? popped;

  setUp(() {
    repo = FakeMembersRepository();
    popped = null;
  });

  Future<void> open(WidgetTester tester, JoinRequest request) async {
    await pumpMembersApp(
      tester,
      size: const Size(800, 2400),
      textScale: 0.5,
      overrides: [membersRepositoryProvider.overrideWithValue(repo)],
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              popped = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => ConsentVerificationView(request: request),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  test('the server flag puts an active member in the review group', () {
    final request = JoinRequestModel.fromJson(const {
      'assignment_id': 'req-7',
      'club_section_id': 12,
      'status': 'active',
      'consent_only': true,
      'user': {'user_id': 'ana-7', 'name': 'Ana'},
      'consent': {'status': 'pending', 'evidence_uploaded': true},
    });

    expect(request.consentOnly, isTrue);
    expect(joinRequestGroupOf(request), JoinRequestGroup.review);
  });

  testWidgets('verifying a member never approves a request', (tester) async {
    repo.verifyResults = [
      const Right(
        ConsentVerificationResult(guardianshipId: 'gs-7', approved: false),
      ),
    ];
    await open(tester, _member());

    expect(find.text('Paso 2 de 2'), findsOneWidget);
    expect(find.text('Confirmar y aprobar'), findsNothing);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar verificación'));
    await tester.pumpAndSettle();

    expect(repo.verifyCalls, [(assignmentId: _assignment, approve: false)]);
    expect(popped, isFalse);
    expect(
        find.text('Consentimiento de Ana Pérez verificado.'), findsOneWidget);
  });

  testWidgets('returning the form asks for a reason and sends it',
      (tester) async {
    await open(tester, _member());

    await tester.tap(find.text('Devolver ficha'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'No se ve la firma');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devolver ficha').last);
    await tester.pumpAndSettle();

    expect(repo.returnCalls, [
      (assignmentId: _assignment, reason: 'No se ve la firma'),
    ]);
    expect(repo.verifyCalls, isEmpty);
    expect(popped, isFalse);
  });

  testWidgets('a failed return stays on the screen with the error',
      (tester) async {
    repo.returnResult = const Left(
      ServerFailure(
        message: 'x',
        code: 409,
        errorCode: 'GUARDIANSHIP_CONSENT_ALREADY_VERIFIED',
      ),
    );
    await open(tester, _member());

    await tester.tap(find.text('Devolver ficha'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'No se ve la firma');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devolver ficha').last);
    await tester.pumpAndSettle();

    expect(popped, isNull);
    expect(find.byType(ConsentVerificationView), findsOneWidget);
  });

  testWidgets('four eyes: who cannot verify cannot return either',
      (tester) async {
    await open(tester, _member(block: ConsentVerifyBlock.selfGuardian));
    expect(find.text('Devolver ficha'), findsNothing);
  });

  testWidgets('without a form there is nothing to return', (tester) async {
    await open(tester, _member(evidence: false));
    expect(find.text('Devolver ficha'), findsNothing);
  });
}
