import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/camporees/presentation/providers/camporees_providers.dart';
import 'package:sacdia_app/features/dashboard/domain/entities/dashboard_pending.dart';
import 'package:sacdia_app/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:sacdia_app/features/dashboard/presentation/providers/dashboard_pending_provider.dart';
import 'package:sacdia_app/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:sacdia_app/features/dashboard/presentation/views/dashboard_view.dart';
import 'package:sacdia_app/features/dashboard/presentation/widgets/dashboard_club_line.dart';
import 'package:sacdia_app/features/dashboard/presentation/widgets/quick_access_grid.dart';
import 'package:sacdia_app/features/dashboard/presentation/widgets/quick_access_items.dart';
import 'package:sacdia_app/features/enrollment/presentation/providers/enrollment_providers.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';
import 'package:sacdia_app/features/profile/domain/entities/user_detail.dart';
import 'package:sacdia_app/features/profile/presentation/providers/profile_providers.dart';

import '../../support/capability_fixtures.dart';
import '../family/family_test_harness.dart';
import 'device_test_harness.dart';

/// El inicio de los adultos (`DashboardView`) en el teléfono vinculado: mismo
/// inicio, otras compuertas. Lo que el menor "puede ver" por su rol real (líder,
/// director) no abre nada que el dispositivo no pueda abrir.

class _LoadedDashboard extends DashboardNotifier {
  _LoadedDashboard(this.summary);

  final DashboardSummary? summary;

  @override
  Future<DashboardSummary?> build() async => summary;
}

class _NullProfile extends ProfileNotifier {
  @override
  Future<UserDetail?> build() async => null;
}

const _summary = DashboardSummary(
  userName: 'Ana',
  clubName: 'Club Águilas',
  clubType: 'Conquistadores',
  userRole: 'member',
  currentClassName: 'Amigo',
  currentClassId: 3,
  classProgress: 0.4,
  honorsCompleted: 2,
  honorsInProgress: 1,
  upcomingActivities: [],
);

const _permissions = ['reports:read', 'club_members:read', 'finances:read'];

/// Rol real del menor: `member` o líder (`director`, con capacidades de junta).
AuthorizationSnapshot _authorization(String role) {
  final base = withDerivedCapabilities(
    AuthorizationSnapshot(
      effectivePermissions: _permissions,
      activeAssignmentId: 'a-1',
      clubAssignments: [
        AuthorizationGrant(
          assignmentId: 'a-1',
          roleName: role,
          clubId: 7,
          clubName: 'Club Águilas',
          clubTypeName: 'Conquistadores',
          sectionId: 2,
          status: 'active',
        ),
        AuthorizationGrant(
          assignmentId: 'a-2',
          roleName: role,
          clubId: 8,
          clubName: 'Club Pumas',
          clubTypeName: 'Aventureros',
          sectionId: 3,
          status: 'active',
        ),
      ],
    ),
  );
  return AuthorizationSnapshot(
    effectivePermissions: base.effectivePermissions,
    clubAssignments: base.clubAssignments,
    activeAssignmentId: base.activeAssignmentId,
    capabilities: [
      ...base.capabilities,
      if (role == 'director') 'club.administrative_staff',
    ],
  );
}

UserEntity _device(String role) => UserEntity(
      id: 'kid-1',
      name: 'Ana',
      postRegisterComplete: true,
      principal: const PrincipalInfo(
        kind: PrincipalKind.linkedDevice,
        device: DeviceInfo(
          linkedDeviceId: 'dev-1',
          label: 'Tablet de Ana',
          clubId: 7,
        ),
      ),
      authorization: _authorization(role),
    );

UserEntity _account(String role) => UserEntity(
      id: 'u-1',
      name: 'Ana',
      postRegisterComplete: true,
      principal: const PrincipalInfo(kind: PrincipalKind.user),
      authorization: _authorization(role),
    );

class _Calls {
  int judge = 0;
  int pending = 0;
  int enrollment = 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  late FakeDeviceAuth auth;
  late _Calls calls;

  Future<void> pump(
    WidgetTester tester,
    UserEntity user, {
    DashboardSummary? summary = _summary,
    DashboardPending? pending,
  }) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    auth = FakeDeviceAuth(user);
    calls = _Calls();
    await pumpFamilyApp(
      tester,
      overrides: [
        authNotifierProvider.overrideWith(() => auth),
        dashboardNotifierProvider.overrideWith(() => _LoadedDashboard(summary)),
        profileNotifierProvider.overrideWith(_NullProfile.new),
        dashboardPendingProvider.overrideWith((ref) async {
          calls.pending++;
          return pending;
        }),
        currentEnrollmentProvider.overrideWith((ref) async {
          calls.enrollment++;
          return null;
        }),
        camporeeJudgeAssignmentsProvider.overrideWith((ref) async {
          calls.judge++;
          return [];
        }),
        userHonorStatsLocalProvider.overrideWithValue(
          const AsyncValue.data(<String, dynamic>{
            'total': 0,
            'validated': 0,
            'completed': 0,
            'in_progress': 0,
          }),
        ),
      ],
      routes: [
        GoRoute(path: '/', builder: (_, __) => const DashboardView()),
      ],
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(DashboardView)));

  group('linked device, member home', () {
    testWidgets(
        'renders the adult home, with no unlink row (it lives in Ajustes)',
        (tester) async {
      await pump(tester, _device('member'));

      expect(find.byType(DashboardView), findsOneWidget);
      // Mismo inicio que los adultos: saludo, «Para ti» con la credencial.
      expect(find.text('Para ti'), findsOneWidget);
      expect(find.text('Credencial'), findsOneWidget);
      // Nada propio del teléfono: «Desvincular» está en Ajustes.
      expect(find.text('Este teléfono: Tablet de Ana'), findsNothing);
      expect(find.byKey(const ValueKey('device_unlink')), findsNothing);
      expect(find.text('Desvincular este teléfono'), findsNothing);
    });

    testWidgets('shows Especialidades but hides Recursos in «Para ti»',
        (tester) async {
      await pump(tester, _device('member'));

      expect(find.text('Especialidades'), findsOneWidget);
      expect(find.text('Recursos'), findsNothing);
      expect(find.text('Credencial'), findsOneWidget);
    });

    testWidgets('offers nothing an account has', (tester) async {
      await pump(tester, _device('member'));

      for (final forbidden in [
        'Mi familia',
        'Perfil',
        'Seguridad',
        'Eliminar cuenta',
        'Cerrar sesión',
      ]) {
        expect(find.text(forbidden), findsNothing, reason: forbidden);
      }
    });

    testWidgets('without a summary it shows the plain error state',
        (tester) async {
      await pump(tester, _device('member'), summary: null);

      expect(find.text('No se pudo cargar el dashboard'), findsOneWidget);
      expect(find.byKey(const ValueKey('device_unlink')), findsNothing);
    });
  });

  group('linked device with a leader role', () {
    testWidgets('shows no quick-access tile it cannot open', (tester) async {
      await pump(tester, _device('director'));

      final items = containerOf(tester).read(visibleQuickAccessItemsProvider);
      expect(items, isEmpty);
      expect(find.text('Acceso rápido'), findsNothing);
      expect(find.text('Reportes'), findsNothing);
      expect(find.text('Miembros'), findsNothing);
    });

    testWidgets('makes none of the requests the device is denied',
        (tester) async {
      await pump(tester, _device('director'));

      expect(calls.judge, 0, reason: 'camporee-judges/me/assignments');
      expect(calls.pending, 0, reason: 'a staff-only list of links');
      expect(calls.enrollment, 0, reason: 'enrollments/current (403)');
    });

    testWidgets('staff home drops «Pendientes» and has no unlink row',
        (tester) async {
      await pump(
        tester,
        _device('director'),
        pending: const DashboardPending(
          total: 1,
          urgent: 0,
          items: [
            PendingItem(
              type: PendingItemType.monthlyReport,
              count: 1,
              severity: PendingSeverity.warning,
            ),
          ],
        ),
      );

      expect(find.byKey(const ValueKey('device_unlink')), findsNothing);
      expect(find.text('Pendientes'), findsNothing);
    });

    testWidgets('the club line has no switcher', (tester) async {
      await pump(tester, _device('director'));

      expect(find.byType(DashboardClubLine), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DashboardClubLine),
          matching: find.byType(SacPressable),
        ),
        findsNothing,
      );
    });
  });

  group('account (control: nothing changes for adults)', () {
    testWidgets('member keeps Especialidades, Recursos and no unlink row',
        (tester) async {
      await pump(tester, _account('member'));

      expect(find.text('Especialidades'), findsOneWidget);
      expect(find.byKey(const ValueKey('device_unlink')), findsNothing);
      expect(find.textContaining('Este teléfono'), findsNothing);
    });

    testWidgets('leader keeps its quick access and its requests',
        (tester) async {
      await pump(tester, _account('director'));

      final items = containerOf(tester).read(visibleQuickAccessItemsProvider);
      expect(items, isNotEmpty);
      expect(find.byType(QuickAccessGrid), findsOneWidget);
      expect(find.text('Acceso rápido'), findsOneWidget);
      expect(calls.judge, greaterThan(0));
      expect(calls.enrollment, greaterThan(0));
      expect(find.byKey(const ValueKey('device_unlink')), findsNothing);
    });

    testWidgets('the club line still opens the switcher with two clubs',
        (tester) async {
      await pump(tester, _account('director'));

      expect(
        find.descendant(
          of: find.byType(DashboardClubLine),
          matching: find.byType(SacPressable),
        ),
        findsOneWidget,
      );
    });
  });
}
