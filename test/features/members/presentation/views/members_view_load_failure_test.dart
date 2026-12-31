// R5-03: un fallo al listar los miembros nunca se pinta como «Sin miembros».
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/errors/forbidden.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/members/domain/entities/club_member.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';
import 'package:sacdia_app/features/members/presentation/views/members_view.dart';

import '../../members_test_support.dart';

const _user = UserEntity(
  id: 'user-1',
  email: 'user@example.com',
  name: 'Laura',
  postRegisterComplete: true,
  authorization: AuthorizationSnapshot(
    effectivePermissions: [],
    activeAssignmentId: 'asg-1',
    clubAssignments: [
      AuthorizationGrant(
        assignmentId: 'asg-1',
        roleName: 'counselor',
        clubId: 1,
        sectionId: 12,
        status: 'active',
      ),
    ],
  ),
);

int _refreshCalls = 0;

class _FakeAuth extends AuthNotifier {
  @override
  Future<UserEntity?> build() async => _user;

  @override
  Future<bool> refreshAuthorization({
    Duration minInterval = const Duration(seconds: 30),
  }) async {
    _refreshCalls++;
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(initLocalization);

  late FakeMembersRepository repo;

  setUp(() {
    _refreshCalls = 0;
    repo = FakeMembersRepository();
  });

  Future<void> open(WidgetTester tester) {
    return pumpMembersApp(
      tester,
      overrides: [
        authNotifierProvider.overrideWith(_FakeAuth.new),
        membersRepositoryProvider.overrideWithValue(repo),
      ],
      home: const MembersView(),
    );
  }

  testWidgets(
      '403 on members shows ForbiddenView, not the empty state, '
      'and refreshes the authorization once', (tester) async {
    repo.membersFailure = const ServerFailure(
      message: 'forbidden',
      code: 403,
      errorCode: 'GUARD_PERMISSION_DENIED',
    );
    await open(tester);
    await tester.pumpAndSettle();

    expect(find.byType(ForbiddenView), findsOneWidget);
    expect(find.text('Sin miembros'), findsNothing);
    expect(_refreshCalls, 1);
  });

  testWidgets('other failures show the error state with a working retry', (
    tester,
  ) async {
    repo.membersFailure = const ConnectionFailure(message: 'offline');
    await open(tester);
    await tester.pumpAndSettle();

    expect(find.byType(ForbiddenView), findsNothing);
    expect(find.text('Sin miembros'), findsNothing);
    expect(find.byType(SacErrorState), findsOneWidget);
    expect(_refreshCalls, 0);

    repo.membersFailure = null;
    repo.members = const [
      ClubMember(userId: 'ana', name: 'Ana', currentClass: 'Amigo'),
    ];
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.byType(SacErrorState), findsNothing);
    expect(find.text('Ana'), findsOneWidget);
  });

  testWidgets('success with zero members still shows the empty state', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();

    expect(find.text('Sin miembros'), findsOneWidget);
    expect(find.byType(SacErrorState), findsNothing);
    expect(_refreshCalls, 0);
  });
}
