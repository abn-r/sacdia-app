import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sacdia_app/core/auth/acting_for_session.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/profile/presentation/views/settings_view.dart';
import 'package:sacdia_app/providers/storage_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../family/family_test_harness.dart';

const _clubAdult = UserEntity(
  id: 'guardian-1',
  email: 'maria@example.com',
  name: 'María',
  postRegisterComplete: true,
  authorization: AuthorizationSnapshot(
    clubAssignments: [
      AuthorizationGrant(
        assignmentId: 'a-1',
        roleName: 'member',
        clubId: 1,
        sectionId: 1,
        status: 'active',
      ),
    ],
    activeAssignmentId: 'a-1',
  ),
);

/// FP-56: mientras se actúa por un menor, Ajustes no ofrece Mis datos
/// (exportación y borrado de cuenta); Seguridad se queda con lo que es del
/// teléfono (la contraseña y las sesiones se ocultan dentro de la pantalla).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initLocalization();
    PackageInfo.setMockInitialValues(
      appName: 'SACDIA',
      packageName: 'com.sacdia.app',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  Future<void> pump(
    WidgetTester tester, {
    required bool acting,
    UserEntity? user,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(800, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = ActingForSession();
    if (acting) {
      session.enter(const ActingDependent(userId: 'ana-1', firstName: 'Ana'));
    }
    await pumpFamilyApp(
      tester,
      overrides: [
        authNotifierProvider.overrideWith(
          () => user == null ? FakeAuthNotifier() : FakeAuthNotifier(user),
        ),
        actingForSessionProvider.overrideWithValue(session),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      routes: [
        GoRoute(path: '/', builder: (_, __) => const SettingsView()),
      ],
    );
    await tester.pumpAndSettle();
  }

  // «Mis datos» (copia y borrado de cuenta) es del tutor. «Seguridad» siempre
  // está: el desbloqueo biométrico es de este teléfono; la contraseña y las
  // sesiones se deciden dentro de la pantalla (security_view_test).
  const guardianOnly = 'settings.my_data_title';
  const security = 'settings.security_title';

  testWidgets('the guardian sees Seguridad and Mis datos', (tester) async {
    await pump(tester, acting: false);

    expect(find.text(security.tr()), findsOneWidget);
    expect(find.text(guardianOnly.tr()), findsOneWidget);
  });

  testWidgets('while acting Mis datos is gone but Seguridad stays (biometrics)',
      (tester) async {
    await pump(tester, acting: true, user: _clubAdult);

    expect(find.text(guardianOnly.tr()), findsNothing);
    expect(find.text(security.tr()), findsOneWidget);
    expect(
      find.text('settings.section_security_privacy'.tr().toUpperCase()),
      findsOneWidget,
    );
    // El resto de Ajustes sigue disponible.
    expect(find.text('profile.settings.logout_tile'.tr()), findsOneWidget);
    // Actuando por un menor no hay credencial ni cambio de club (R1-22).
    expect(find.text('settings.member_qr'.tr()), findsNothing);
    expect(find.text('profile.settings.change_club_tile'.tr()), findsNothing);
  });

  testWidgets('a guardian with a club sees the credential when not acting',
      (tester) async {
    await pump(tester, acting: false, user: _clubAdult);

    expect(find.text('settings.member_qr'.tr()), findsOneWidget);
    expect(
      find.text('profile.settings.change_club_tile'.tr()),
      findsOneWidget,
    );
  });

  group('supervised teen (FP3-32)', () {
    const teen = UserEntity(
      id: 'teen-1',
      name: 'Ana',
      postRegisterComplete: true,
      serverMode: AccountMode.teenSupervised,
    );

    testWidgets('Seguridad stays; no Mis datos or club change', (tester) async {
      await pump(tester, acting: false, user: teen);

      expect(find.text(security.tr()), findsOneWidget);
      for (final key in [guardianOnly, 'profile.settings.change_club_tile']) {
        expect(find.text(key.tr()), findsNothing, reason: key);
      }
      expect(find.text('profile.settings.logout_tile'.tr()), findsOneWidget);
    });

    testWidgets('an adult with a club still sees the club change',
        (tester) async {
      await pump(tester, acting: false, user: _clubAdult);

      expect(
        find.text('profile.settings.change_club_tile'.tr()),
        findsOneWidget,
      );
    });
  });
}
