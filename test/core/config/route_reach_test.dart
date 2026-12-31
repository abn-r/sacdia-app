import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/route_reach.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';

import '../../support/riverpod_test_support.dart';

const _coordinator = UserEntity(
  id: 'u1',
  email: 'u1@example.com',
  postRegisterComplete: true,
  authorization: AuthorizationSnapshot(
    effectivePermissions: [],
    globalGrants: [AuthorizationGrant(roleName: 'general-coordinator')],
    capabilities: ['coordination.hub_view'],
  ),
);

const _member = UserEntity(
  id: 'u2',
  email: 'u2@example.com',
  postRegisterComplete: true,
);

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this.user);

  final UserEntity user;

  @override
  Future<UserEntity?> build() async => user;
}

void main() {
  Future<bool> reaches(UserEntity user, String path) async {
    final container = createTestContainer(
      overrides: [
        authNotifierProvider.overrideWith(() => _FakeAuthNotifier(user)),
      ],
    );
    await container.read(authNotifierProvider.future);
    return container.read(canReachRouteProvider(path));
  }

  test('a coordinator without a club does not reach classes nor honors',
      () async {
    expect(await reaches(_coordinator, RouteNames.homeClasses), isFalse);
    expect(await reaches(_coordinator, RouteNames.homeHonors), isFalse);
    expect(await reaches(_coordinator, RouteNames.homeAchievements), isFalse);
    expect(
      await reaches(_coordinator, RouteNames.certificateImportUpload),
      isFalse,
    );
    expect(await reaches(_coordinator, RouteNames.homeProfile), isTrue);
  });

  test('anyone else reaches them', () async {
    expect(await reaches(_member, RouteNames.homeClasses), isTrue);
    expect(await reaches(_member, RouteNames.homeHonors), isTrue);
  });
}
