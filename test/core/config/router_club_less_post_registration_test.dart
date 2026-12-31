import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/router.dart';
import 'package:sacdia_app/core/providers/app_bootstrap_provider.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/onboarding_mode.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';

import '../../support/riverpod_test_support.dart';

/// R5-01: a club-less `club_exempt` account with the post-registration still
/// pending must stay on `/post-registration`; the club-less guard used to send
/// it to `/home/dashboard`, whose gate sent it back (redirect loop).
UserEntity _user({
  required List<String> capabilities,
  required bool postRegisterComplete,
}) =>
    UserEntity(
      id: 'u1',
      email: 'u1@example.com',
      postRegisterComplete: postRegisterComplete,
      onboardingMode: OnboardingMode.clubExempt,
      authorization: AuthorizationSnapshot(
        effectivePermissions: const ['clubs:read'],
        capabilities: capabilities,
      ),
    );

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this.user);

  final UserEntity? user;

  @override
  Future<UserEntity?> build() async => user;
}

class _ReadyBootstrap extends AppBootstrapNotifier {
  @override
  Future<AppBootstrapState> build() async => const AppBootstrapReady();
}

void main() {
  late BuildContext context;

  Future<ProviderContainer> setUpRouter(
    WidgetTester tester,
    UserEntity user,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (buildContext) {
            context = buildContext;
            return const SizedBox();
          },
        ),
      ),
    );
    final container = createTestContainer(
      overrides: [
        authNotifierProvider.overrideWith(() => _FakeAuthNotifier(user)),
        appBootstrapProvider.overrideWith(_ReadyBootstrap.new),
      ],
    );
    addTearDown(() => container.read(routerProvider).dispose());
    await container.read(authNotifierProvider.future);
    await container.read(appBootstrapProvider.future);
    return container;
  }

  Future<String?> redirectFor(ProviderContainer container, String location) {
    final router = container.read(routerProvider);
    final state = GoRouterState(
      router.configuration,
      uri: Uri.parse(location),
      matchedLocation: location,
      path: location,
      fullPath: location,
      pathParameters: const {},
      pageKey: ValueKey(location),
    );
    return Future.value(router.configuration.topRedirect(context, state));
  }

  const accounts = {
    'supervisor': ['supervision.app_view'],
    'coordinator': ['coordination.hub_view'],
    'pastor': ['admin_panel.pastor_only'],
  };

  for (final entry in accounts.entries) {
    group('club-less ${entry.key}', () {
      testWidgets('pending post-registration: stays on /post-registration',
          (tester) async {
        final container = await setUpRouter(
          tester,
          _user(capabilities: entry.value, postRegisterComplete: false),
        );
        // The gate sends them in, and the club-less guard lets them stay.
        expect(
          await redirectFor(container, RouteNames.homeDashboard),
          RouteNames.postRegistration,
        );
        expect(
            await redirectFor(container, RouteNames.postRegistration), isNull);
      });

      testWidgets('completed post-registration: lands on /home/dashboard',
          (tester) async {
        final container = await setUpRouter(
          tester,
          _user(capabilities: entry.value, postRegisterComplete: true),
        );
        expect(
          await redirectFor(container, RouteNames.postRegistration),
          RouteNames.homeDashboard,
        );
        expect(await redirectFor(container, RouteNames.homeDashboard), isNull);
      });
    });
  }
}
