import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/providers/riverpod_aliases.dart';
import 'package:sacdia_app/features/activities/domain/entities/activity.dart';
import 'package:sacdia_app/features/activities/presentation/providers/activities_providers.dart';
import 'package:sacdia_app/features/auth/domain/entities/pending_club_membership.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/classes/domain/entities/class_with_progress.dart';
import 'package:sacdia_app/features/classes/domain/entities/progressive_class.dart';
import 'package:sacdia_app/features/classes/presentation/providers/classes_providers.dart';
import 'package:sacdia_app/features/device_mode/presentation/providers/device_connectivity_provider.dart';
import 'package:sacdia_app/features/device_mode/presentation/views/device_activity_detail_view.dart';
import 'package:sacdia_app/features/device_mode/presentation/views/device_agenda_view.dart';
import 'package:sacdia_app/features/device_mode/presentation/views/device_blocked_views.dart';
import 'package:sacdia_app/features/device_mode/presentation/views/device_home_view.dart';
import 'package:sacdia_app/features/qr/domain/entities/qr_member_token.dart';
import 'package:sacdia_app/features/qr/presentation/providers/qr_member_token_provider.dart';

import '../family/family_test_harness.dart';
import 'device_test_harness.dart';

class _FakeQr extends QrMemberTokenNotifier {
  _FakeQr({this.fail = false});

  final bool fail;

  @override
  Future<QrMemberToken> build() async {
    if (fail) throw Exception('403');
    return QrMemberToken(
      token: 'QR-TOKEN-1',
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
      expiresIn: 86400,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initLocalization);

  late FakeDeviceAuth auth;

  List<Override> base({
    List<ProgressiveClass> classes = const [mathClass],
    Object? classesError,
    List<Activity>? activities,
    bool online = true,
    bool qrFails = false,
    FakeDeviceAuth? authOverride,
    int? clubId = 7,
    PendingClubMembership? pending,
    void Function()? onClassesLoad,
    Future<ClassWithProgress> Function()? classDetail,
  }) {
    auth = authOverride ??
        FakeDeviceAuth(
          deviceUser(clubId: clubId, pendingClubMembership: pending),
        );
    return [
      authNotifierProvider.overrideWith(() => auth),
      userClassesProvider.overrideWith((ref) async {
        onClassesLoad?.call();
        if (classesError != null) throw classesError;
        return classes;
      }),
      clubActivitiesProvider.overrideWith(
        (ref, params) async => activities ?? [activity(1)],
      ),
      activityDetailProvider.overrideWith(
        (ref, id) async => activity(
          id,
          attendees: const [
            ActivityAttendee(
                userId: 'x', name: 'Luis', paternalLastName: 'Pérez'),
          ],
        ),
      ),
      classWithProgressProvider.overrideWith(
        (ref, query) async =>
            classDetail != null ? classDetail() : classWithProgress(),
      ),
      qrMemberTokenProvider.overrideWith(() => _FakeQr(fail: qrFails)),
      deviceOnlineProvider.overrideWith((ref) => Stream.value(online)),
    ];
  }

  Future<void> pump(
    WidgetTester tester,
    Widget view, {
    List<Override>? overrides,
    List<GoRoute> extraRoutes = const [],
  }) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await pumpFamilyApp(
      tester,
      overrides: overrides ?? base(),
      routes: [
        GoRoute(path: '/', builder: (_, __) => view),
        stubRoute(RouteNames.deviceClasses),
        stubRoute(RouteNames.deviceAgenda),
        GoRoute(
          path: RouteNames.deviceActivityDetail,
          builder: (_, s) =>
              Scaffold(body: Text('act:${s.pathParameters['activityId']}')),
        ),
        ...extraRoutes,
      ],
    );
    await tester.pumpAndSettle();
  }

  group('DeviceHomeView', () {
    testWidgets('greets the child and shows progress, activity and credential',
        (tester) async {
      await pump(tester, const DeviceHomeView());

      expect(find.text('Hola, Ana'), findsOneWidget);
      expect(find.text('Amigo'), findsOneWidget);
      expect(find.text('62%'), findsOneWidget);
      expect(find.text('Campamento'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('device_home_credential')), findsOneWidget);
      expect(find.text('Este teléfono: Tablet de Ana'), findsOneWidget);
    });

    testWidgets('pull-to-refresh and app resume re-fetch the home data',
        (tester) async {
      var loads = 0;
      await pump(
        tester,
        const DeviceHomeView(),
        overrides: base(onClassesLoad: () => loads++),
      );
      expect(loads, 1);

      await tester.fling(
        find.byKey(const ValueKey('device_home_list')),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(loads, 2);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(loads, 3);
    });

    testWidgets('the credential card disappears when the server denies it',
        (tester) async {
      await pump(tester, const DeviceHomeView(),
          overrides: base(qrFails: true));

      expect(
          find.byKey(const ValueKey('device_home_credential')), findsNothing);
      expect(find.byKey(const ValueKey('device_home_no_credential')),
          findsOneWidget);
    });

    testWidgets('offers nothing an account has', (tester) async {
      await pump(tester, const DeviceHomeView());

      for (final forbidden in [
        'Mi familia',
        'Perfil',
        'Seguridad',
        'Sesiones',
        'Eliminar cuenta',
        'Exportar',
        'Cambiar contraseña',
        'Cerrar sesión',
      ]) {
        expect(find.text(forbidden), findsNothing, reason: forbidden);
      }
      expect(find.text('Desvincular este teléfono'), findsOneWidget);
    });

    testWidgets('unlinking asks first and then signs out', (tester) async {
      await pump(tester, const DeviceHomeView());

      await tester.ensureVisible(find.byKey(const ValueKey('device_unlink')));
      await tester.tap(find.byKey(const ValueKey('device_unlink')));
      await tester.pumpAndSettle();
      expect(find.text('¿Desvincular este teléfono?'), findsOneWidget);
      expect(auth.signOutCalls, 0);

      await tester.tap(find.text('Desvincular').last);
      await tester.pumpAndSettle();

      expect(auth.signOutCalls, 1);
    });

    testWidgets('cancelling the unlink dialog keeps the session',
        (tester) async {
      await pump(tester, const DeviceHomeView());

      await tester.ensureVisible(find.byKey(const ValueKey('device_unlink')));
      await tester.tap(find.byKey(const ValueKey('device_unlink')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(auth.signOutCalls, 0);
    });

    testWidgets('without classes it explains how to get them', (tester) async {
      await pump(tester, const DeviceHomeView(),
          overrides: base(classes: const []));

      expect(find.textContaining('Todavía no tienes clases'), findsOneWidget);
    });

    testWidgets('without a club there is no activity call', (tester) async {
      await pump(tester, const DeviceHomeView(), overrides: base(clubId: null));

      expect(find.byKey(const ValueKey('device_home_next_activity')),
          findsNothing);
    });
  });

  group('DeviceAgendaView', () {
    testWidgets('lists upcoming activities, never attendees', (tester) async {
      await pump(
        tester,
        const DeviceAgendaView(),
        overrides: base(activities: [
          activity(
            1,
            attendees: const [
              ActivityAttendee(
                  userId: 'x', name: 'Luis', paternalLastName: 'Pérez'),
            ],
          ),
          activity(2,
              name: 'Ayer',
              date: DateTime.now().subtract(const Duration(days: 2))),
        ]),
      );

      expect(find.text('Campamento'), findsOneWidget);
      expect(find.text('Parque Central'), findsOneWidget);
      expect(find.text('Ayer'), findsNothing,
          reason: 'past activities are hidden');
      expect(find.textContaining('Luis'), findsNothing);
    });

    testWidgets('without a club it says so', (tester) async {
      await pump(tester, const DeviceAgendaView(),
          overrides: base(clubId: null));
      expect(
          find.byKey(const ValueKey('device_agenda_no_club')), findsOneWidget);
    });

    testWidgets('without a club but with a pending request it says so',
        (tester) async {
      await pump(
        tester,
        const DeviceAgendaView(),
        overrides: base(
          clubId: null,
          pending: const PendingClubMembership(
            clubName: 'Club Panteras',
            clubTypeName: 'Aventureros',
            clubSectionId: 166,
          ),
        ),
      );
      expect(
          find.byKey(const ValueKey('device_agenda_pending')), findsOneWidget);
      expect(find.text('Tu solicitud está en revisión'), findsOneWidget);
      expect(
        find.text(
          'Pediste unirte a Club Panteras (Aventureros). Verás aquí sus '
          'actividades cuando te acepten.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('device_agenda_no_club')), findsNothing);
    });

    testWidgets('a pending request without a type uses the short body',
        (tester) async {
      await pump(
        tester,
        const DeviceAgendaView(),
        overrides: base(
          clubId: null,
          pending: const PendingClubMembership(clubName: 'Club Panteras'),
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
      await pump(
        tester,
        const DeviceAgendaView(),
        overrides: base(
          pending: const PendingClubMembership(clubName: 'Club Panteras'),
        ),
      );
      expect(find.byKey(const ValueKey('device_agenda_pending')), findsNothing);
      expect(find.text('Campamento'), findsOneWidget);
    });

    testWidgets('with nothing coming up it says so', (tester) async {
      await pump(tester, const DeviceAgendaView(),
          overrides: base(activities: const []));
      expect(find.byKey(const ValueKey('device_agenda_empty')), findsOneWidget);
    });

    testWidgets('tapping an activity opens its detail', (tester) async {
      await pump(tester, const DeviceAgendaView());

      await tester.tap(find.byKey(const ValueKey('device_activity_1')));
      await tester.pumpAndSettle();

      expect(find.text('act:1'), findsOneWidget);
    });
  });

  group('DeviceActivityDetailView', () {
    testWidgets('shows what, when and where, and nobody else', (tester) async {
      await pump(tester, const DeviceActivityDetailView(activityId: 4));

      expect(find.text('Campamento'), findsOneWidget);
      expect(find.text('Parque Central'), findsOneWidget);
      expect(find.text('Trae tu mochila'), findsOneWidget);
      // La entidad trae un asistente; el teléfono jamás lo muestra.
      expect(find.textContaining('Luis'), findsNothing);
      expect(find.textContaining('Pérez'), findsNothing);
    });
  });

  group('blocking screens', () {
    testWidgets('pending terms: the child cannot accept them', (tester) async {
      await pump(tester, const DeviceLegalBlockView());

      expect(find.text('Falta un paso de tu tutor'), findsOneWidget);
      expect(find.textContaining('nuevos términos'), findsOneWidget);
      expect(find.text('Aceptar'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('device_legal_refresh')));
      await tester.pump();
      expect(auth.refreshCalls, 1);
    });

    testWidgets('incomplete registration never opens post-registration',
        (tester) async {
      await pump(tester, const DeviceRegistrationPendingView());

      expect(find.text('Falta terminar tu registro'), findsOneWidget);
      await tester
          .tap(find.byKey(const ValueKey('device_registration_refresh')));
      await tester.pump();
      expect(auth.refreshCalls, 1);
    });

    testWidgets('both can unlink the phone', (tester) async {
      await pump(tester, const DeviceLegalBlockView());
      await tester.tap(find.byKey(const ValueKey('device_blocked_unlink')));
      await tester.pump();
      expect(auth.signOutCalls, 1);
    });
  });
}
