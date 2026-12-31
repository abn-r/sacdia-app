import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/members/domain/entities/join_request.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';
import 'package:sacdia_app/features/members/presentation/views/members_view.dart';
import 'package:sacdia_app/features/members/presentation/widgets/declared_age_confirm_dialog.dart';

import '../../members_test_support.dart';

const _director = UserEntity(
  id: 'director-1',
  email: 'director@example.com',
  name: 'Laura',
  postRegisterComplete: true,
  authorization: AuthorizationSnapshot(
    effectivePermissions: ['club_members:approve'],
    activeAssignmentId: 'asg-dir',
    clubAssignments: [
      AuthorizationGrant(
        assignmentId: 'asg-dir',
        roleName: 'director',
        clubId: 1,
        sectionId: 12,
        status: 'active',
      ),
    ],
  ),
);

class _FakeAuth extends AuthNotifier {
  @override
  Future<UserEntity?> build() async => _director;
}

class _EmptyContinuations extends AnnualContinuationsNotifier {
  @override
  Future<AnnualContinuationsState> build() async =>
      const AnnualContinuationsState(items: []);
}

JoinRequest _request({required bool confirmationRequired, int? age = 12}) =>
    JoinRequest(
      assignmentId: '12/membership-requests/req-2',
      userId: 'luis-1',
      name: 'Luis',
      paternalSurname: 'Soto',
      status: JoinRequestStatus.pending,
      requestedAt: DateTime(2026, 10, 12),
      declaredAge: age,
      ageConfirmationRequired: confirmationRequired,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(initLocalization);

  late FakeMembersRepository repo;

  setUp(() => repo = FakeMembersRepository());

  Future<void> openRequests(WidgetTester tester) async {
    await pumpMembersApp(
      tester,
      size: const Size(800, 2400),
      textScale: 0.5,
      overrides: [
        authNotifierProvider.overrideWith(_FakeAuth.new),
        membersRepositoryProvider.overrideWithValue(repo),
        annualContinuationsNotifierProvider.overrideWith(
          _EmptyContinuations.new,
        ),
      ],
      home: const MembersView(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solicitudes').first);
    await tester.pumpAndSettle();
  }

  testWidgets('shows the declared age on the row, singular and plural',
      (tester) async {
    repo.requests = [_request(confirmationRequired: false, age: 12)];
    await openRequests(tester);
    expect(find.text('Declara 12 años'), findsOneWidget);
  });

  testWidgets('no declared age, no extra line', (tester) async {
    repo.requests = [_request(confirmationRequired: false, age: null)];
    await openRequests(tester);
    expect(find.textContaining('Declara'), findsNothing);
  });

  testWidgets('singular age reads «1 año»', (tester) async {
    repo.requests = [_request(confirmationRequired: false, age: 1)];
    await openRequests(tester);
    expect(find.text('Declara 1 año'), findsOneWidget);
  });

  testWidgets(
      'required: dialog first, «Aprobar» locked until ticked, '
      'then the flag is sent', (tester) async {
    repo.requests = [_request(confirmationRequired: true)];
    await openRequests(tester);

    await tester.tap(find.text('Aprobar'));
    await tester.pumpAndSettle();

    expect(find.byType(DeclaredAgeConfirmDialog), findsOneWidget);
    expect(find.text('Confirma la edad declarada'), findsOneWidget);
    expect(
      find.text(
        'Luis Soto declaró tener 12 años al registrarse. Aprueba solo si '
        'corresponde con la persona que conoces.',
      ),
      findsOneWidget,
    );
    expect(repo.approveCalls, isEmpty);

    final approve = find.descendant(
      of: find.byType(DeclaredAgeConfirmDialog),
      matching: find.text('Aprobar'),
    );
    // Locked: tapping does nothing.
    await tester.tap(approve);
    await tester.pumpAndSettle();
    expect(find.byType(DeclaredAgeConfirmDialog), findsOneWidget);
    expect(repo.approveCalls, isEmpty);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(approve);
    await tester.pumpAndSettle();

    expect(repo.approveCalls, ['12/membership-requests/req-2']);
    expect(repo.approveConfirmedFlags, [true]);
  });

  testWidgets('required: cancelling the dialog never calls the API',
      (tester) async {
    repo.requests = [_request(confirmationRequired: true)];
    await openRequests(tester);

    await tester.tap(find.text('Aprobar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.byType(DeclaredAgeConfirmDialog), findsNothing);
    expect(repo.approveCalls, isEmpty);
  });

  testWidgets('not required: approves as before, no dialog, no flag',
      (tester) async {
    repo.requests = [_request(confirmationRequired: false)];
    await openRequests(tester);

    await tester.tap(find.text('Aprobar'));
    await tester.pumpAndSettle();

    expect(find.byType(DeclaredAgeConfirmDialog), findsNothing);
    expect(repo.approveCalls, ['12/membership-requests/req-2']);
    expect(repo.approveConfirmedFlags, [false]);
  });

  testWidgets('a stale list: 409 shows the message and refreshes the list',
      (tester) async {
    repo.requests = [_request(confirmationRequired: false)];
    repo.approveResult = const Left(ServerFailure(
      message: 'server text',
      code: 409,
      errorCode: 'MR_DECLARED_AGE_CONFIRMATION_REQUIRED',
    ));
    await openRequests(tester);
    final listCallsBefore = repo.joinRequestSectionCalls.length;

    // The server now reports the flag.
    repo.requests = [_request(confirmationRequired: true)];
    await tester.tap(find.text('Aprobar'));
    await tester.pumpAndSettle();

    expect(
      find.text('Confirma la edad declarada antes de aprobar esta solicitud.'),
      findsOneWidget,
    );
    expect(find.textContaining('aprobada'), findsNothing);
    expect(repo.joinRequestSectionCalls.length, greaterThan(listCallsBefore));

    // After the refresh the next tap goes through the confirmation dialog.
    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.text('Aprobar'));
    await tester.pumpAndSettle();
    expect(find.byType(DeclaredAgeConfirmDialog), findsOneWidget);
  });
}
