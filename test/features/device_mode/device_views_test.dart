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
import 'package:sacdia_app/features/device_mode/presentation/views/device_blocked_views.dart';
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
        stubRoute(RouteNames.homeClasses),
        stubRoute(RouteNames.homeActivities),
        GoRoute(
          path: RouteNames.activityDetail,
          builder: (_, s) =>
              Scaffold(body: Text('act:${s.pathParameters['activityId']}')),
        ),
        ...extraRoutes,
      ],
    );
    await tester.pumpAndSettle();
  }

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
