import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/errors/exceptions.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/members/data/models/club_member_model.dart';
import 'package:sacdia_app/features/members/domain/entities/club_member.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';
import 'package:sacdia_app/features/members/presentation/views/member_profile_view.dart';

import '../../../family/family_test_harness.dart';

const _director = UserEntity(
  id: 'director-1',
  email: 'd@example.com',
  name: 'Dir',
  postRegisterComplete: true,
  authorization: AuthorizationSnapshot(
    effectivePermissions: ['health:read', 'users:read_detail'],
  ),
);

const _instructor = UserEntity(
  id: 'instructor-1',
  email: 'i@example.com',
  name: 'Ins',
  postRegisterComplete: true,
  authorization: AuthorizationSnapshot(
    effectivePermissions: ['health:read', 'club_roles:read'],
  ),
);

const _row = ClubMember(userId: 'u-1', name: 'Ana', isEnrolled: false);

Future<void> _pump(
  WidgetTester tester, {
  required Object medicalError,
  ClubMember row = _row,
  UserEntity viewer = _director,
  Map<String, dynamic> detailJson = const {'user_id': 'u-1', 'name': 'Ana'},
}) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpFamilyApp(
    tester,
    overrides: [
      authNotifierProvider.overrideWith(() => FakeAuthNotifier(viewer)),
      memberDetailProvider('u-1')
          .overrideWith((ref) async => ClubMemberModel.fromJson(detailJson)),
      memberClassesProvider('u-1').overrideWith((ref) async => []),
      memberHonorsProvider('u-1').overrideWith((ref) async => []),
      memberAllergiesProvider('u-1').overrideWith((ref) => throw medicalError),
      memberDiseasesProvider('u-1').overrideWith((ref) => throw medicalError),
      memberMedicinesProvider('u-1').overrideWith((ref) => throw medicalError),
      memberEmergencyContactsProvider('u-1')
          .overrideWith((ref) => throw medicalError),
    ],
    routes: [
      GoRoute(path: '/', builder: (_, __) => MemberProfileView(member: row)),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(initLocalization);

  testWidgets('403 on the medical cards: waiting-for-approval text, no retry',
      (tester) async {
    await _pump(tester, medicalError: AuthException(message: 'x', code: 403));

    expect(
      find.text('Disponible cuando se apruebe la solicitud'),
      findsNWidgets(4),
    );
    expect(find.byType(SacErrorState), findsNothing);
  });

  testWidgets('an instructor sees the profile without medical cards',
      (tester) async {
    await _pump(
      tester,
      medicalError: AuthException(message: 'x', code: 403),
      viewer: _instructor,
    );

    expect(find.text('Especialidades'), findsOneWidget);
    expect(
      find.text('Disponible cuando se apruebe la solicitud'),
      findsNothing,
    );
  });

  testWidgets('the gender code is shown as a word', (tester) async {
    await _pump(
      tester,
      medicalError: AuthException(message: 'x', code: 403),
      detailJson: const {'user_id': 'u-1', 'name': 'Ana', 'gender': 'F'},
    );

    expect(find.text('Femenino'), findsOneWidget);
    expect(find.text('F'), findsNothing);
  });

  testWidgets('any other error keeps the inline error with retry',
      (tester) async {
    await _pump(
      tester,
      medicalError: ServerException(message: 'boom', code: 500),
    );

    expect(
        find.text('Disponible cuando se apruebe la solicitud'), findsNothing);
    expect(find.byType(SacErrorState), findsNWidgets(4));
  });

  testWidgets('an applicant is not shown as enrolled (detail omits the flag)',
      (tester) async {
    await _pump(tester, medicalError: AuthException(message: 'x', code: 403));

    expect(find.text('No inscrito'), findsWidgets);
    expect(find.text('Inscrito'), findsNothing);
  });

  testWidgets('an enrolled list row stays enrolled in the detail',
      (tester) async {
    await _pump(
      tester,
      medicalError: AuthException(message: 'x', code: 403),
      row: const ClubMember(userId: 'u-1', name: 'Ana', isEnrolled: true),
    );

    expect(find.text('Inscrito'), findsWidgets);
  });
}
