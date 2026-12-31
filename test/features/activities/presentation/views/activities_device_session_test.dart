import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/providers/riverpod_aliases.dart';
import 'package:sacdia_app/core/usecases/cancellation_token.dart';
import 'package:sacdia_app/features/activities/domain/entities/activity.dart';
import 'package:sacdia_app/features/activities/domain/entities/activity_rsvp.dart';
import 'package:sacdia_app/features/activities/domain/repositories/activities_repository.dart';
import 'package:sacdia_app/features/activities/presentation/providers/activities_providers.dart';
import 'package:sacdia_app/features/activities/presentation/views/activities_list_view.dart';
import 'package:sacdia_app/features/activities/presentation/views/activity_detail_view.dart';
import 'package:sacdia_app/features/activities/presentation/widgets/activity_attendees_section.dart';
import 'package:sacdia_app/features/activities/presentation/widgets/activity_virtual_attendance.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/pending_club_membership.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';
import 'package:sacdia_app/shared/models/catalogs/activity_type_model.dart';
import 'package:sacdia_app/providers/catalogs_provider.dart';

import '../../../device_mode/device_test_harness.dart';
import '../../../family/family_test_harness.dart';

/// Permisos y capacidades de un líder: en una cuenta abren las acciones de
/// gestión; en el teléfono vinculado no deben abrir NINGUNA (solo tiene
/// `agenda:read`).
const _staffPermissions = [
  'activities:create',
  'activities:update',
  'activities:delete',
  'attendance:manage',
];

AuthorizationSnapshot _staffAuthorization() => const AuthorizationSnapshot(
      effectivePermissions: _staffPermissions,
      capabilities: ['club.operational_staff'],
    );

/// El teléfono de Ana, pero con un rol de líder.
UserEntity _staffDevice({
  int? clubId = 7,
  PendingClubMembership? pending,
}) =>
    UserEntity(
      id: 'kid-1',
      name: 'Ana',
      postRegisterComplete: true,
      principal: PrincipalInfo(
        kind: PrincipalKind.linkedDevice,
        device: DeviceInfo(
          linkedDeviceId: 'dev-1',
          label: 'Tablet de Ana',
          clubId: clubId,
        ),
      ),
      authorization: _staffAuthorization(),
      pendingClubMembership: pending,
    );

/// La misma persona en una cuenta de adulto.
UserEntity _staffAccount() => UserEntity(
      id: 'u1',
      name: 'Ana',
      postRegisterComplete: true,
      principal: const PrincipalInfo(kind: PrincipalKind.user),
      authorization: _staffAuthorization(),
    );

/// Anota cada llamada. Una petición que el teléfono no puede hacer (RSVP,
/// asistencia, series) aparece aquí y rompe la prueba.
class _SpyRepo implements ActivitiesRepository {
  final calls = <String>[];

  @override
  Future<Either<Failure, MyActivityRsvp>> getMyRsvp(int activityId) async {
    calls.add('getMyRsvp');
    return const Right(MyActivityRsvp(status: null, eligible: false));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(invocation.memberName.toString());
    throw UnimplementedError(invocation.memberName.toString());
  }
}

Activity _activity({
  int platform = 0,
  DateTime? date,
  List<String>? attendees,
}) =>
    Activity(
      id: 5,
      name: 'Caminata al malecón',
      activityPlace: platform == 1 ? '' : 'Malecón de Veracruz',
      activityType: 2,
      platform: platform,
      active: true,
      clubSectionId: 1,
      clubTypeId: 2,
      activityDate: date ?? DateTime.now().add(const Duration(days: 1)),
      activityTime: '08:00',
      linkMeet: platform == 1 ? 'https://meet.google.com/xyz-abcd' : null,
      attendees: attendees,
      creatorName: 'Mateo Herrera',
    );

/// El servidor rechaza la agenda (p. ej. 403 de un club ajeno). Cuenta los
/// intentos para comprobar que «Reintentar» vuelve a pedirla.
class _ForbiddenRepo implements ActivitiesRepository {
  _ForbiddenRepo(
      {this.failure = const ServerFailure(message: 'Forbidden', code: 403)});

  final Failure failure;
  int calls = 0;

  @override
  Future<Either<Failure, List<Activity>>> getClubActivities(
    int clubId, {
    int? clubTypeId,
    int? seriesId,
    RequestCancelToken? cancelToken,
  }) async {
    calls++;
    return Left(failure);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _Auth extends AuthNotifier {
  _Auth(this.user);

  final UserEntity user;

  @override
  Future<UserEntity?> build() async => user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    required UserEntity user,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await pumpFamilyApp(
      tester,
      overrides: [
        authNotifierProvider.overrideWith(() => _Auth(user)),
        activityTypesProvider.overrideWith(
          (ref) async => const [
            ActivityTypeModel(activityTypeId: 1, code: 'reg', name: 'Regular'),
          ],
        ),
        ...overrides,
      ],
      routes: [
        GoRoute(path: '/', builder: (_, __) => screen),
      ],
    );
    await tester.pumpAndSettle();
  }

  group('ActivitiesListView on a linked device', () {
    testWidgets('lists the club of the device, with no create button',
        (tester) async {
      final requested = <int>[];
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        // El rol de líder no abre «Agregar»: el teléfono no puede crear.
        user: _staffDevice(clubId: 7),
        overrides: [
          clubActivitiesProvider.overrideWith((ref, params) async {
            requested.add(params.clubId);
            return [_activity(date: DateTime.now())];
          }),
        ],
      );

      expect(requested, [7]);
      expect(find.text('Caminata al malecón'), findsOneWidget);
      expect(find.text('Agregar'), findsNothing);
    });

    testWidgets('ignores a club context left over from an earlier session',
        (tester) async {
      // Un adulto cierra sesión y el mismo proceso vincula el teléfono: el
      // contexto puede seguir con el club del adulto. La agenda debe pedir
      // el club del teléfono, nunca el ajeno (el servidor responde 403).
      final requested = <int>[];
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: _staffDevice(clubId: 7),
        overrides: [
          clubContextProvider.overrideWith(
            (ref) async => const ClubContext(clubId: 1, sectionId: 1),
          ),
          clubActivitiesProvider.overrideWith((ref, params) async {
            requested.add(params.clubId);
            return [_activity(date: DateTime.now())];
          }),
        ],
      );

      expect(requested, [7]);
    });

    testWidgets('without a club it says so and asks for no activities',
        (tester) async {
      var requests = 0;
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: deviceUser(clubId: null),
        overrides: [
          clubActivitiesProvider.overrideWith((ref, params) async {
            requests++;
            return const [];
          }),
        ],
      );

      expect(find.byKey(const ValueKey('activities_no_club')), findsOneWidget);
      expect(
        find.text('Verás aquí las actividades de tu club cuando te acepten.'),
        findsOneWidget,
      );
      expect(requests, 0);
    });

    testWidgets('without a club but with a pending request it says so',
        (tester) async {
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: deviceUser(
          clubId: null,
          pendingClubMembership: const PendingClubMembership(
            clubName: 'Club Panteras',
            clubTypeName: 'Aventureros',
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('activities_pending_membership')),
        findsOneWidget,
      );
      expect(find.text('Tu solicitud está en revisión'), findsOneWidget);
      expect(
        find.text(
          'Pediste unirte a Club Panteras (Aventureros). Verás aquí sus '
          'actividades cuando te acepten.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('activities_no_club')), findsNothing);
    });

    testWidgets('a pending request without a type uses the short body',
        (tester) async {
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: deviceUser(
          clubId: null,
          pendingClubMembership:
              const PendingClubMembership(clubName: 'Club Panteras'),
        ),
      );

      expect(
        find.text(
          'Pediste unirte a Club Panteras. Verás aquí sus actividades cuando '
          'te acepten.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a pending request never hides an active club agenda',
        (tester) async {
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: deviceUser(
          clubId: 7,
          pendingClubMembership:
              const PendingClubMembership(clubName: 'Club Panteras'),
        ),
        overrides: [
          clubActivitiesProvider.overrideWith(
            (ref, params) async => [_activity(date: DateTime.now())],
          ),
        ],
      );

      expect(
        find.byKey(const ValueKey('activities_pending_membership')),
        findsNothing,
      );
      expect(find.text('Caminata al malecón'), findsOneWidget);
    });
  });

  group('ActivitiesListView on an account (control)', () {
    testWidgets('the same permissions do open «Agregar»', (tester) async {
      await pumpScreen(
        tester,
        const ActivitiesListView(clubId: 7),
        user: _staffAccount(),
        overrides: [
          clubActivitiesProvider.overrideWith(
            (ref, params) async => [_activity(date: DateTime.now())],
          ),
        ],
      );

      expect(find.text('Agregar'), findsOneWidget);
    });

    testWidgets('without a club it shows the same state, not a skeleton',
        (tester) async {
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: const UserEntity(
          id: 'u1',
          postRegisterComplete: true,
          principal: PrincipalInfo(kind: PrincipalKind.user),
        ),
      );

      expect(find.byKey(const ValueKey('activities_no_club')), findsOneWidget);
    });
  });

  group('ActivityDetailView on a linked device', () {
    Future<_SpyRepo> pumpDetail(
      WidgetTester tester, {
      required UserEntity user,
      required Activity activity,
    }) async {
      final repo = _SpyRepo();
      await pumpScreen(
        tester,
        ActivityDetailView(
          activityId: activity.id,
          mapBuilder: (_, __, ___) => const SizedBox(),
        ),
        user: user,
        overrides: [
          activityDetailProvider.overrideWith((ref, id) async => activity),
          activitiesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      return repo;
    }

    final moreAction = find.byKey(const ValueKey('activity-more-action'));

    testWidgets(
        'a virtual activity shows no RSVP, no attendance, no ⋯, '
        'and makes no forbidden request', (tester) async {
      final repo = await pumpDetail(
        tester,
        user: _staffDevice(),
        activity: _activity(platform: 1, attendees: const ['a']),
      );

      expect(find.text('Caminata al malecón'), findsOneWidget);
      // Lo que sí puede: unirse a la reunión.
      expect(
          find.byKey(const ValueKey('activity-footer-join')), findsOneWidget);
      expect(find.byType(ActivityVirtualAttendance), findsNothing);
      expect(find.byType(ActivityAttendeesSection), findsNothing);
      expect(find.text('ASISTENCIA'), findsNothing);
      expect(find.text('Confirmar asistencia'), findsNothing);
      expect(moreAction, findsNothing);
      expect(repo.calls, isEmpty);
    });

    testWidgets('an in-person activity offers the QR, never staff attendance',
        (tester) async {
      final repo = await pumpDetail(
        tester,
        user: _staffDevice(),
        activity: _activity(),
      );

      expect(find.byKey(const ValueKey('activity-footer-qr')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity-footer-attendance')),
          findsNothing);
      expect(moreAction, findsNothing);
      expect(repo.calls, isEmpty);
    });
  });

  group('ActivityDetailView on an account (control)', () {
    testWidgets('the same permissions open every staff action', (tester) async {
      final repo = _SpyRepo();
      final activity = _activity(
        platform: 1,
        attendees: const ['a'],
        date: DateTime.now(),
      );
      await pumpScreen(
        tester,
        ActivityDetailView(activityId: activity.id),
        user: _staffAccount(),
        overrides: [
          activityDetailProvider.overrideWith((ref, id) async => activity),
          activitiesRepositoryProvider.overrideWithValue(repo),
        ],
      );

      expect(
          find.byKey(const ValueKey('activity-more-action')), findsOneWidget);
      expect(find.byType(ActivityAttendeesSection), findsOneWidget);
      expect(find.text('ASISTENCIA'), findsOneWidget);
      expect(find.text('Confirmar asistencia'), findsOneWidget);
      expect(repo.calls, contains('getMyRsvp'));
    });

    testWidgets('a virtual activity confirms nobody before its day',
        (tester) async {
      final activity = _activity(platform: 1, attendees: const []);
      await pumpScreen(
        tester,
        ActivityDetailView(activityId: activity.id),
        user: _staffAccount(),
        overrides: [
          activityDetailProvider.overrideWith((ref, id) async => activity),
          activitiesRepositoryProvider.overrideWithValue(_SpyRepo()),
        ],
      );

      expect(find.text('ASISTENCIA'), findsOneWidget);
      expect(find.text('Confirmar asistencia'), findsNothing);
    });

    testWidgets('staff gets the attendance footer on an in-person activity',
        (tester) async {
      final activity = _activity();
      await pumpScreen(
        tester,
        ActivityDetailView(
          activityId: activity.id,
          mapBuilder: (_, __, ___) => const SizedBox(),
        ),
        user: _staffAccount(),
        overrides: [
          activityDetailProvider.overrideWith((ref, id) async => activity),
          activitiesRepositoryProvider.overrideWithValue(_SpyRepo()),
        ],
      );

      expect(find.byKey(const ValueKey('activity-footer-attendance')),
          findsOneWidget);
    });
  });

  group('ActivitiesListView when the agenda fails to load', () {
    Future<void> expectErrorWithRetry(
      WidgetTester tester,
      _ForbiddenRepo repo,
    ) async {
      expect(repo.calls, 1);
      // Nunca «No hay actividades disponibles»: el club no está vacío, la
      // carga falló.
      expect(find.text('No hay actividades disponibles'), findsNothing);
      expect(find.text('Error al cargar actividades'), findsOneWidget);

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(repo.calls, 2);
      expect(find.text('Error al cargar actividades'), findsOneWidget);
    }

    testWidgets('on a linked device it shows the error with retry',
        (tester) async {
      final repo = _ForbiddenRepo();
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: _staffDevice(clubId: 7),
        overrides: [activitiesRepositoryProvider.overrideWithValue(repo)],
      );

      await expectErrorWithRetry(tester, repo);
    });

    testWidgets('on an account it shows the error with retry', (tester) async {
      final repo = _ForbiddenRepo();
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: _staffAccount(),
        overrides: [
          clubContextProvider.overrideWith(
            (ref) async => const ClubContext(clubId: 7, sectionId: 1),
          ),
          activitiesRepositoryProvider.overrideWithValue(repo),
        ],
      );

      await expectErrorWithRetry(tester, repo);
    });

    testWidgets('a connection failure says so and keeps the retry',
        (tester) async {
      final repo = _ForbiddenRepo(
        failure: const ConnectionFailure(message: 'unreachable'),
      );
      await pumpScreen(
        tester,
        const ActivitiesListView(),
        user: _staffDevice(clubId: 7),
        overrides: [activitiesRepositoryProvider.overrideWithValue(repo)],
      );

      expect(find.text('Sin conexión'), findsOneWidget);
      expect(find.text('Error de conexión. Comprueba tu red.'), findsOneWidget);
      expect(find.text('Error al cargar actividades'), findsNothing);

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(repo.calls, 2);
      expect(find.text('Sin conexión'), findsOneWidget);
    });
  });
}
