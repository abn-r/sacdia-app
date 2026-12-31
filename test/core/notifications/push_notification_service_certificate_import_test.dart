import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/notifications/push_notification_service.dart';

import '../../support/riverpod_test_support.dart';

void main() {
  group('PushNotificationService certificate import review', () {
    const batchId = '3f2b8c1e-9a4d-4e6f-8b1a-0c2d3e4f5a6b';

    late GlobalKey<NavigatorState> navigatorKey;
    late ProviderContainer container;
    late PushNotificationService service;
    late List<String> visited;

    setUp(() {
      navigatorKey = GlobalKey<NavigatorState>();
      container = createTestContainer();
      service = container.read(
        Provider<PushNotificationService>(
          (ref) => PushNotificationService(
            dio: Dio(),
            ref: ref,
            navigatorKey: navigatorKey,
          ),
        ),
      );
      visited = [];
    });

    Future<void> pumpApp(WidgetTester tester) async {
      Page<void> stub(GoRouterState state) {
        visited.add(state.uri.toString());
        return MaterialPage<void>(
          key: state.pageKey,
          child: Scaffold(body: Text('screen ${state.uri}')),
        );
      }

      final router = GoRouter(
        navigatorKey: navigatorKey,
        initialLocation: '/start',
        routes: [
          GoRoute(
            path: '/start',
            pageBuilder: (context, state) => MaterialPage<void>(
              key: state.pageKey,
              child: const Scaffold(body: Text('start')),
            ),
          ),
          GoRoute(
            path: '/certificate-import/:batchId/status',
            pageBuilder: (context, state) => stub(state),
          ),
          GoRoute(
            path: '/certificate-import/:batchId/review',
            pageBuilder: (context, state) => stub(state),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();
    }

    Future<void> tap(
      WidgetTester tester,
      String route, {
      String action = 'batch_reviewed',
    }) async {
      service.handleNotificationTapForTesting(
        RemoteMessage(
          data: {
            'type': 'certificate_import',
            'entity_id': batchId,
            'action': action,
            'route': route,
          },
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final action in ['batch_reviewed', 'item_rejected']) {
      testWidgets('$action opens the batch status screen', (tester) async {
        await pumpApp(tester);
        await tap(
          tester,
          '/certificate-import/$batchId/status',
          action: action,
        );
        expect(visited, ['/certificate-import/$batchId/status']);
      });
    }

    testWidgets('uppercase hex UUID is allowed', (tester) async {
      await pumpApp(tester);
      final upper = batchId.toUpperCase();
      await tap(tester, '/certificate-import/$upper/status');
      expect(visited, ['/certificate-import/$upper/status']);
    });

    for (final route in [
      '/certificate-import/$batchId/review',
      '/certificate-import/abc/status',
      '/certificate-import/abc/status/x',
      '/certificate-import/$batchId/status/x',
      '/certificate-import/$batchId/status?x=1',
      '/certificate-import//status',
    ]) {
      testWidgets('rejects $route', (tester) async {
        await pumpApp(tester);
        await tap(tester, route);
        expect(visited, isEmpty);
      });
    }
  });
}
