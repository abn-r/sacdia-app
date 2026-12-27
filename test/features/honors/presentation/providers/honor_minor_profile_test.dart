import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/auth/acting_for_session.dart';
import 'package:sacdia_app/core/config/acting_route_policy.dart';
import 'package:sacdia_app/core/config/route_access.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/features/auth/presentation/providers/acting_providers.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';

import '../../../../support/riverpod_test_support.dart';

void main() {
  bool canPropose({ActingDependent? acting, bool device = false}) {
    final container = createTestContainer(
      overrides: [
        actingDependentProvider.overrideWithValue(acting),
        routeAccessProvider
            .overrideWithValue(RouteAccess(isLinkedDevice: device)),
      ],
    );
    return container.read(canProposeInstructorProvider);
  }

  test('only the own profile on an account can propose an instructor', () {
    expect(canPropose(), isTrue);
    expect(canPropose(acting: const ActingDependent(userId: 'ana')), isFalse);
    expect(canPropose(device: true), isFalse);
  });

  test('achievements are closed while viewing a minor', () {
    expect(isBlockedWhileActing(RouteNames.homeAchievements), isTrue);
  });
}
