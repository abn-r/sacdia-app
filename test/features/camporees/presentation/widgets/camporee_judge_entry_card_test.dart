import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/auth/acting_for_session.dart';
import 'package:sacdia_app/core/providers/riverpod_aliases.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/acting_providers.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/camporees/domain/entities/camporee_judge_assignment.dart';
import 'package:sacdia_app/features/camporees/presentation/providers/camporees_providers.dart';
import 'package:sacdia_app/features/camporees/presentation/widgets/camporee_judge_entry_card.dart';

import '../../../../support/riverpod_test_support.dart';

const _pastor = UserEntity(
  id: 'u1',
  email: 'u1@example.com',
  postRegisterComplete: true,
  authorization: AuthorizationSnapshot(
    effectivePermissions: [],
    globalGrants: [AuthorizationGrant(roleName: 'pastor')],
    capabilities: ['investiture.authorize_requests'],
  ),
);

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<UserEntity?> build() async => _pastor;
}

CamporeeJudgeAssignment _assignment(String role) => CamporeeJudgeAssignment(
      assignmentId: 'a1',
      eventId: 7,
      judgeId: 'u1',
      clubSectionId: 12,
      judgeRole: role,
      active: true,
      canSubmitScore: true,
    );

void main() {
  const title = 'dashboard.quick_access.camporee_judge';

  Future<void> pumpCard(
    WidgetTester tester, {
    required Future<List<CamporeeJudgeAssignment>> Function() load,
    List<Override> extra = const [],
  }) async {
    await tester.pumpWidget(
      testProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(_FakeAuthNotifier.new),
          camporeeJudgeAssignmentsProvider.overrideWith((ref) => load()),
          ...extra,
        ],
        child:
            const MaterialApp(home: Scaffold(body: CamporeeJudgeEntryCard())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows with a primary assignment', (tester) async {
    await pumpCard(tester, load: () async => [_assignment('primary')]);

    expect(find.text(title), findsOneWidget);
  });

  testWidgets('hidden without assignments', (tester) async {
    await pumpCard(tester, load: () async => []);

    expect(find.text(title), findsNothing);
  });

  testWidgets('hidden with only an assistant assignment', (tester) async {
    await pumpCard(tester, load: () async => [_assignment('assistant')]);

    expect(find.text(title), findsNothing);
  });

  testWidgets('hidden when the assignments fail', (tester) async {
    await pumpCard(tester, load: () async => throw StateError('down'));

    expect(find.text(title), findsNothing);
  });

  testWidgets('asks nothing while acting for a minor', (tester) async {
    var reads = 0;
    await pumpCard(
      tester,
      load: () async {
        reads++;
        return [_assignment('primary')];
      },
      extra: [
        actingDependentProvider.overrideWithValue(
          const ActingDependent(userId: 'kid', firstName: 'Ana'),
        ),
      ],
    );

    expect(find.text(title), findsNothing);
    expect(reads, 0);
  });
}
