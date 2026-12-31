import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/route_access.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';

import '../../features/device_mode/device_test_harness.dart';
import '../../support/riverpod_test_support.dart';

class _FakeAuth extends AuthNotifier {
  _FakeAuth(this.user);

  final UserEntity? user;

  @override
  Future<UserEntity?> build() async => user;
}

void main() {
  group('RouteAccess', () {
    test('an account can open anything the router lets it', () {
      const access = RouteAccess();
      for (final path in [
        RouteNames.homeClassesCatalog,
        RouteNames.homeCertifications,
        RouteNames.honorDetailPath('5'),
        RouteNames.ownInvestiture,
        RouteNames.classDetailPath('3'),
      ]) {
        expect(access.canOpen(path), isTrue, reason: path);
      }
      expect(access.canEnrollClass, isTrue);
      expect(access.canManageActivities, isTrue);
      expect(access.canRsvp, isTrue);
      expect(access.canSeeAttendees, isTrue);
      expect(access.canEditProfile, isTrue);
      expect(access.canSeeMedicalInfo, isTrue);
      expect(access.canProposeInstructor, isTrue);
      expect(access.canManageNotificationPreferences, isTrue);
      expect(access.hasAccountSecurity, isTrue);
      expect(access.canUseAccountTools, isTrue);
      expect(access.canReportProblem, isTrue);
    });

    test('a linked device only opens what the device allowlist lets in', () {
      const access = RouteAccess(isLinkedDevice: true);
      for (final path in [
        RouteNames.classDetailPath('3'),
        RouteNames.classDetailPath('3', enrollmentId: 7),
        RouteNames.classModulePath('3', '9', enrollmentId: 7),
        RouteNames.homeDashboard,
        RouteNames.homeClasses,
        RouteNames.homeActivities,
        RouteNames.homeProfile,
        RouteNames.notificationsInbox,
        RouteNames.activityDetailPath(4),
        RouteNames.homeHonors,
        RouteNames.homeAchievements,
        RouteNames.honorDetailPath('5'),
        RouteNames.certificateImportUpload,
      ]) {
        expect(access.canOpen(path), isTrue, reason: path);
      }
      for (final path in [
        RouteNames.homeClassesCatalog,
        RouteNames.homeCertifications,
        RouteNames.certificationDetailPath('7'),
        RouteNames.homeMasterHonors,
        RouteNames.ownInvestiture,
        RouteNames.coordinator,
        RouteNames.supervision,
        RouteNames.homeMedicalInfo,
      ]) {
        expect(access.canOpen(path), isFalse, reason: path);
      }
      expect(access.canEnrollClass, isFalse);
      // Perfil y Ajustes: lo que el teléfono no lee ni escribe.
      expect(access.canEditProfile, isFalse);
      expect(access.canSeeMedicalInfo, isFalse);
      expect(access.canProposeInstructor, isFalse);
      expect(access.canManageNotificationPreferences, isFalse);
      expect(access.hasAccountSecurity, isFalse);
      expect(access.canUseAccountTools, isFalse);
      expect(access.canReportProblem, isFalse);
      expect(access.canManageActivities, isFalse);
      expect(access.canRsvp, isFalse);
      expect(access.canSeeAttendees, isFalse);
    });

    test('provider follows the session mode', () async {
      final device = createTestContainer(
        overrides: [
          authNotifierProvider.overrideWith(() => _FakeAuth(deviceUser())),
        ],
      );
      addTearDown(device.dispose);
      await device.read(authNotifierProvider.future);
      expect(device.read(routeAccessProvider).isLinkedDevice, isTrue);

      final account = createTestContainer(
        overrides: [
          authNotifierProvider.overrideWith(
            () => _FakeAuth(const UserEntity(id: 'u1')),
          ),
        ],
      );
      addTearDown(account.dispose);
      await account.read(authNotifierProvider.future);
      expect(account.read(routeAccessProvider).isLinkedDevice, isFalse);
    });
  });
}
