import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/profile/domain/entities/user_detail.dart';
import 'package:sacdia_app/features/profile/presentation/providers/profile_providers.dart';
import 'package:sacdia_app/features/profile/presentation/views/profile_view.dart';

import '../../../family/family_test_harness.dart';

const _tutor = UserEntity(
  id: 'tutor-1',
  email: 'tutor@example.com',
  name: 'Mateo',
  postRegisterComplete: true,
);

const _ana = UserEntity(
  id: 'ana-1',
  email: 'ana@example.com',
  name: 'Ana',
  postRegisterComplete: true,
);

/// Auth whose user the test switches, like entering a dependent's profile.
class _SwitchableAuth extends FakeAuthNotifier {
  _SwitchableAuth() : super(_tutor);

  void become(UserEntity next) {
    user = next;
    state = AsyncData(next);
  }
}

/// The tutor's profile loads at once; any later load waits for [next].
class _ProfileNotifier extends ProfileNotifier {
  _ProfileNotifier(this.next);

  final Completer<UserDetail?> next;
  var _builds = 0;

  @override
  Future<UserDetail?> build() {
    _builds++;
    if (_builds == 1) {
      return Future.value(
        UserDetail(
          id: 'tutor-1',
          email: 'tutor@example.com',
          name: 'Mateo',
          paternalSurname: 'Herrera',
        ),
      );
    }
    return next.future;
  }

  /// What `updateProfile` does while the save runs.
  void startSaving() => state = const AsyncLoading();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(initLocalization);

  late _SwitchableAuth auth;
  late _ProfileNotifier profile;
  late Completer<UserDetail?> next;

  Future<ProviderContainer> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    auth = _SwitchableAuth();
    next = Completer<UserDetail?>();
    await pumpFamilyApp(
      tester,
      overrides: [
        authNotifierProvider.overrideWith(() => auth),
        profileNotifierProvider
            .overrideWith(() => profile = _ProfileNotifier(next)),
      ],
      routes: [GoRoute(path: '/', builder: (_, __) => const ProfileView())],
    );
    await tester.pumpAndSettle();
    expect(find.text('Mateo Herrera'), findsOneWidget);
    return ProviderScope.containerOf(tester.element(find.byType(ProfileView)));
  }

  testWidgets(
      'after switching to a dependent the tutor profile is not shown while '
      "the dependent's loads", (tester) async {
    final container = await pump(tester);

    // switchProfile: the session changes and the purge reloads the profile.
    auth.become(_ana);
    container.invalidate(profileNotifierProvider, asReload: true);
    await tester.pump();

    expect(find.text('Mateo Herrera'), findsNothing);

    next.complete(
      UserDetail(
        id: 'ana-1',
        email: 'ana@example.com',
        name: 'Ana',
        paternalSurname: 'Herrera',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ana Herrera'), findsOneWidget);
  });

  testWidgets('saving keeps the same profile on screen', (tester) async {
    await pump(tester);

    profile.startSaving();
    await tester.pump();

    expect(find.text('Mateo Herrera'), findsOneWidget);
  });
}
