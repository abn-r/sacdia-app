import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sacdia_app/core/auth/acting_for_session.dart';
import 'package:sacdia_app/core/constants/app_constants.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/usecases/usecase.dart';
import 'package:sacdia_app/features/auth/domain/entities/authorization_snapshot.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/dashboard/data/models/dashboard_summary_model.dart';
import 'package:sacdia_app/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:sacdia_app/features/dashboard/domain/repositories/dashboard_repository.dart';
import 'package:sacdia_app/features/dashboard/domain/usecases/get_dashboard_data.dart';
import 'package:sacdia_app/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:sacdia_app/providers/storage_provider.dart';
import '../../../../support/riverpod_test_support.dart';

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this.user);

  UserEntity? user;

  @override
  Future<UserEntity?> build() async => user;
}

class _FakeGetDashboardSummary implements GetDashboardSummary {
  _FakeGetDashboardSummary({
    required this.result,
    this.resultByAssignment,
    this.resolveAssignment,
  });

  final Either<Failure, DashboardSummary> result;
  final Map<String, DashboardSummary>? resultByAssignment;
  final String? Function()? resolveAssignment;

  int calls = 0;

  @override
  Future<Either<Failure, DashboardSummary>> call(
    NoParams params, {
    Object? cancelToken,
  }) async {
    calls++;
    if (resultByAssignment != null) {
      final assignment = resolveAssignment?.call();
      if (assignment != null && resultByAssignment!.containsKey(assignment)) {
        return Right(resultByAssignment![assignment]!);
      }
    }
    return result;
  }

  @override
  DashboardRepository get repository => throw UnimplementedError(
        'repository is intentionally unused in tests',
      );
}

class _ControlledGetDashboardSummary implements GetDashboardSummary {
  int calls = 0;
  final Completer<void> firstCallStarted = Completer<void>();
  final List<Completer<Either<Failure, DashboardSummary>>> _pendingCalls = [];

  @override
  Future<Either<Failure, DashboardSummary>> call(
    NoParams params, {
    Object? cancelToken,
  }) async {
    calls++;
    if (!firstCallStarted.isCompleted) {
      firstCallStarted.complete();
    }

    final completer = Completer<Either<Failure, DashboardSummary>>();
    _pendingCalls.add(completer);
    return completer.future;
  }

  void completeAll(Either<Failure, DashboardSummary> response) {
    for (final call in _pendingCalls) {
      if (!call.isCompleted) {
        call.complete(response);
      }
    }
  }

  @override
  DashboardRepository get repository => throw UnimplementedError(
        'repository is intentionally unused in tests',
      );
}

class _SequencedGetDashboardSummary implements GetDashboardSummary {
  _SequencedGetDashboardSummary(this._responses);

  final List<DashboardSummary> _responses;
  int calls = 0;

  @override
  Future<Either<Failure, DashboardSummary>> call(
    NoParams params, {
    Object? cancelToken,
  }) async {
    return Right(_responses[calls++]);
  }

  @override
  DashboardRepository get repository => throw UnimplementedError(
        'repository is intentionally unused in tests',
      );
}

Future<ProviderContainer> _buildDashboardContainer({
  required _FakeAuthNotifier authNotifier,
  required GetDashboardSummary useCase,
  required Map<String, Object> initialPrefs,
  ActingForSession? session,
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  final prefs = await SharedPreferences.getInstance();

  return createTestContainer(
    overrides: [
      authNotifierProvider.overrideWith(() => authNotifier),
      getDashboardSummaryProvider.overrideWithValue(useCase),
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (session != null) actingForSessionProvider.overrideWithValue(session),
    ],
  );
}

UserEntity _buildUser({
  required String userId,
  required String activeAssignmentId,
}) {
  return UserEntity(
    id: userId,
    email: '$userId@local.test',
    name: 'Tester',
    postRegisterComplete: true,
    authorization: AuthorizationSnapshot(
      clubAssignments: [
        AuthorizationGrant(
          assignmentId: activeAssignmentId,
          roleName: 'member',
        ),
      ],
      activeAssignmentId: activeAssignmentId,
    ),
  );
}

DashboardSummary _summary({
  required String userName,
  String? clubName,
}) {
  return DashboardSummary(
    userName: userName,
    userAvatar: null,
    clubName: clubName,
    clubType: 'Conquistadores',
    userRole: 'member',
    currentClassName: 'Guías',
    currentClassInvestitureStatus: 'active',
    currentClassId: 1,
    classProgress: 0.2,
    honorsCompleted: 2,
    honorsInProgress: 1,
    upcomingActivities: const [],
  );
}

String _dashboardCacheKey({
  required String userId,
  required String assignmentId,
}) {
  return '${AppConstants.dashboardSummaryCacheKeyPrefix}_${userId}_assignment_$assignmentId';
}

Map<String, dynamic> _summaryJson(DashboardSummary summary) {
  return DashboardSummaryModel(
    userName: summary.userName,
    userAvatar: summary.userAvatar,
    clubName: summary.clubName,
    clubType: summary.clubType,
    userRole: summary.userRole,
    currentClassName: summary.currentClassName,
    currentClassInvestitureStatus: summary.currentClassInvestitureStatus,
    currentClassId: summary.currentClassId,
    classProgress: summary.classProgress,
    honorsCompleted: summary.honorsCompleted,
    honorsInProgress: summary.honorsInProgress,
    upcomingActivities: summary.upcomingActivities,
  ).toJson();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The dashboard publishes the next activity to the home-screen widget.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (_) async => true,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });

  group('Dashboard summary cache', () {
    test('returns cached summary within TTL without immediate refresh',
        () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Aventura');
      final remote = _summary(userName: 'Ana', clubName: 'Live');
      final useCase = _FakeGetDashboardSummary(result: Right(remote));
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          '${key}_cached_at': DateTime.now().millisecondsSinceEpoch,
        },
      );

      final result = await container.read(dashboardNotifierProvider.future);

      expect(result?.clubName, equals('Aventura'));
      expect(useCase.calls, equals(0));
    });

    test(
        'returns cached dashboard immediately and refreshes in background'
        ' without blocking the cached result', () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Aventura');
      final remote = _summary(userName: 'Ana', clubName: 'Live');
      final useCase = _ControlledGetDashboardSummary();
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          '${key}_cached_at': DateTime.now()
              .subtract(const Duration(seconds: 45))
              .millisecondsSinceEpoch,
        },
      );

      final resultFuture = container.read(dashboardNotifierProvider.future);
      bool buildCompleted = false;
      unawaited(resultFuture.then((_) => buildCompleted = true));

      await useCase.firstCallStarted.future;
      await Future<void>.delayed(Duration.zero);

      expect(buildCompleted, isTrue);
      expect(useCase.calls, equals(1));

      useCase.completeAll(Right(remote));
      await Future<void>.delayed(Duration.zero);

      expect(container.read(dashboardNotifierProvider).value?.clubName,
          equals('Live'));
    });

    test('does not block on background refresh failure', () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Cached');
      final useCase = _ControlledGetDashboardSummary();
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          '${key}_cached_at': DateTime.now()
              .subtract(const Duration(seconds: 45))
              .millisecondsSinceEpoch,
        },
      );

      final resultFuture = container.read(dashboardNotifierProvider.future);
      bool buildCompleted = false;
      unawaited(resultFuture.then((_) => buildCompleted = true));

      await useCase.firstCallStarted.future;
      await Future<void>.delayed(Duration.zero);

      expect(buildCompleted, isTrue);
      expect(useCase.calls, equals(1));
      expect(container.read(dashboardNotifierProvider).value?.clubName,
          equals('Cached'));

      useCase.completeAll(
        left(
          const ServerFailure(message: 'server down'),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final state = container.read(dashboardNotifierProvider);
      expect(state.hasError, isFalse);
      expect(state.value?.clubName, equals('Cached'));
    });

    test('throttles background refresh attempts after a transient failure',
        () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Cached');
      final useCase = _ControlledGetDashboardSummary();
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          '${key}_cached_at': DateTime.now()
              .subtract(const Duration(seconds: 45))
              .millisecondsSinceEpoch,
        },
      );

      await container.read(dashboardNotifierProvider.future);
      await useCase.firstCallStarted.future;
      useCase.completeAll(
        left(
          const ServerFailure(message: 'server down'),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(useCase.calls, equals(1));

      container.invalidate(dashboardNotifierProvider);
      final cachedAgain =
          await container.read(dashboardNotifierProvider.future);
      await Future<void>.delayed(Duration.zero);

      expect(cachedAgain?.clubName, equals('Cached'));
      expect(useCase.calls, equals(1));
    });

    test(
        'does not schedule duplicate background refresh for the same cache key',
        () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Cached');
      final useCase = _ControlledGetDashboardSummary();
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          '${key}_cached_at': DateTime.now()
              .subtract(const Duration(seconds: 45))
              .millisecondsSinceEpoch,
        },
      );

      final resultFuture = container.read(dashboardNotifierProvider.future);
      await useCase.firstCallStarted.future;
      await Future<void>.delayed(Duration.zero);

      expect(resultFuture, isA<Future<DashboardSummary?>>());
      expect(useCase.calls, equals(1));

      container.invalidate(dashboardNotifierProvider);
      await container.read(dashboardNotifierProvider.future);

      await Future<void>.delayed(Duration.zero);
      expect(useCase.calls, equals(1));
      useCase.completeAll(Right(cached));
      await Future<void>.delayed(Duration.zero);
    });

    test('shows an expired cache immediately and refreshes it in background',
        () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Old');
      final remote = _summary(userName: 'Ana', clubName: 'Fresh');
      final useCase = _FakeGetDashboardSummary(result: Right(remote));
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          '${key}_cached_at': DateTime.now()
              .subtract(const Duration(minutes: 2))
              .millisecondsSinceEpoch,
        },
      );

      final result = await container.read(dashboardNotifierProvider.future);

      expect(result?.clubName, equals('Old'));

      String? clubName;
      for (var i = 0; i < 20 && clubName != 'Fresh'; i++) {
        await Future<void>.delayed(Duration.zero);
        clubName = container.read(dashboardNotifierProvider).value?.clubName;
      }

      expect(clubName, equals('Fresh'));
      expect(useCase.calls, equals(1));
    });

    test('keeps an expired cache when the background refresh fails', () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Old');
      final useCase = _FakeGetDashboardSummary(
        result: left(const ServerFailure(message: 'server down')),
      );
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          '${key}_cached_at': DateTime.now()
              .subtract(const Duration(minutes: 2))
              .millisecondsSinceEpoch,
        },
      );

      final result = await container.read(dashboardNotifierProvider.future);
      expect(result?.clubName, equals('Old'));

      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }

      final state = container.read(dashboardNotifierProvider);
      expect(state.hasError, isFalse);
      expect(state.value?.clubName, equals('Old'));
      expect(useCase.calls, equals(1));
    });

    test('falls back to API when cached dashboard JSON is invalid', () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final remote = _summary(userName: 'Ana', clubName: 'Recovered');
      final useCase = _FakeGetDashboardSummary(result: Right(remote));
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          key: 'invalid-json',
          '${key}_cached_at': DateTime.now().millisecondsSinceEpoch,
        },
      );

      final result = await container.read(dashboardNotifierProvider.future);

      expect(result?.clubName, equals('Recovered'));
      expect(useCase.calls, equals(1));
    });

    test('scopes dashboard cache by userId and activeAssignmentId', () async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final keyA = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final keyB = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-b',
      );
      final summaryA = _summary(userName: 'Ana', clubName: 'Club A');
      final summaryB = _summary(userName: 'Ana', clubName: 'Club B');
      final useCase = _FakeGetDashboardSummary(
        result: Right(summaryA),
        resultByAssignment: {
          'assign-a': summaryA,
          'assign-b': summaryB,
        },
        resolveAssignment: () =>
            authNotifier.user?.authorization?.activeAssignmentId,
      );
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: useCase,
        initialPrefs: {
          keyA: jsonEncode(_summaryJson(summaryA)),
          '${keyA}_cached_at': DateTime.now().millisecondsSinceEpoch,
          keyB: jsonEncode(_summaryJson(summaryB)),
          '${keyB}_cached_at': DateTime.now().millisecondsSinceEpoch,
        },
      );

      final resultA = await container.read(dashboardNotifierProvider.future);
      expect(resultA?.clubName, equals('Club A'));
      expect(useCase.calls, equals(0));

      authNotifier.user =
          _buildUser(userId: 'user-1', activeAssignmentId: 'assign-b');
      container.invalidate(authNotifierProvider);
      container.invalidate(dashboardNotifierProvider);
      final resultB = await container.read(dashboardNotifierProvider.future);
      expect(resultB?.clubName, equals('Club B'));
      expect(useCase.calls, equals(0));
    });
  });

  group('home-screen widget while acting (W5)', () {
    final widgetCalls = <String>[];

    setUp(() {
      widgetCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('home_widget'),
              (call) async {
        widgetCalls.add(call.method);
        return true;
      });
    });

    Future<void> openDashboard({required ActingForSession session}) async {
      final authNotifier = _FakeAuthNotifier(
        _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
      );
      final key = _dashboardCacheKey(
        userId: 'user-1',
        assignmentId: 'assign-a',
      );
      final cached = _summary(userName: 'Ana', clubName: 'Aventura');
      final remote = _summary(userName: 'Ana', clubName: 'Live');
      final container = await _buildDashboardContainer(
        authNotifier: authNotifier,
        useCase: _FakeGetDashboardSummary(result: Right(remote)),
        session: session,
        initialPrefs: {
          key: jsonEncode(_summaryJson(cached)),
          // Caché vencido: pinta el caché y refresca detrás (2 escrituras).
          '${key}_cached_at': DateTime.now()
              .subtract(const Duration(minutes: 2))
              .millisecondsSinceEpoch,
        },
      );

      await container.read(dashboardNotifierProvider.future);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(
        container.read(dashboardNotifierProvider).value?.clubName,
        'Live',
        reason: 'the background refresh ran',
      );
    }

    test('the guardian own dashboard is published to the widget (control)',
        () async {
      await openDashboard(session: ActingForSession());

      expect(widgetCalls, contains('saveWidgetData'));
    });

    test('acting for a dependent never writes the OS widget', () async {
      final session = ActingForSession()
        ..enter(const ActingDependent(userId: 'ana-1', firstName: 'Ana'));

      await openDashboard(session: session);

      expect(widgetCalls, isEmpty);
    });
  });
  group('invalidate refreshes the dashboard (S5.1)', () {
    late SharedPreferences prefs;
    late _SequencedGetDashboardSummary useCase;
    late ProviderContainer container;
    final cacheKey = _dashboardCacheKey(
      userId: 'user-1',
      assignmentId: 'assign-a',
    );

    setUp(() async {
      useCase = _SequencedGetDashboardSummary([
        _summary(userName: 'Ana', clubName: 'First'),
        _summary(userName: 'Ana', clubName: 'Second'),
        _summary(userName: 'Ana', clubName: 'Third'),
      ]);
      container = await _buildDashboardContainer(
        authNotifier: _FakeAuthNotifier(
          _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
        ),
        useCase: useCase,
        initialPrefs: const {},
      );
      prefs = await SharedPreferences.getInstance();
    });

    // El resumen fresco se sirve desde la caché (TTL); para forzar la red se
    // borra la entrada, como hace el cambio de perfil con la caché de disco.
    Future<void> dropCache() async {
      await prefs.remove(cacheKey);
      await prefs.remove('${cacheKey}_cached_at');
    }

    test('with an active listener it passes through loading and re-fetches',
        () async {
      final seen = <AsyncValue<DashboardSummary?>>[];
      container.listen(
        dashboardNotifierProvider,
        (_, next) => seen.add(next),
      );
      expect(
        (await container.read(dashboardNotifierProvider.future))?.clubName,
        'First',
      );
      seen.clear();
      await dropCache();

      container.invalidate(dashboardNotifierProvider);
      final refreshed = await container.read(dashboardNotifierProvider.future);

      expect(refreshed?.clubName, 'Second');
      expect(useCase.calls, 2);
      expect(
        seen.any((s) => s.isLoading),
        isTrue,
        reason: 'the invalidation is observable as a loading transition',
      );
      expect(seen.last.value?.clubName, 'Second');
    });

    test('with no listener it re-fetches on the next read, never the old value',
        () async {
      await container.read(dashboardNotifierProvider.future);
      await dropCache();

      container.invalidate(dashboardNotifierProvider);
      await Future<void>.delayed(Duration.zero);
      expect(useCase.calls, 1, reason: 'nothing listens: no eager fetch');

      final next = await container.read(dashboardNotifierProvider.future);

      expect(next?.clubName, 'Second');
      expect(useCase.calls, 2);
    });
  });

  group('refresh', () {
    test('a failed pull to refresh keeps the summary and returns the failure',
        () async {
      const failure = ServerFailure(message: 'offline');
      final useCase = _ControlledGetDashboardSummary();
      final container = await _buildDashboardContainer(
        authNotifier: _FakeAuthNotifier(
          _buildUser(userId: 'user-1', activeAssignmentId: 'assign-a'),
        ),
        useCase: useCase,
        initialPrefs: const {},
      );
      final seen = <AsyncValue<DashboardSummary?>>[];
      final first = container.read(dashboardNotifierProvider.future);
      await useCase.firstCallStarted.future;
      useCase.completeAll(
        Right(_summary(userName: 'Ana', clubName: 'First')),
      );
      await first;
      container.listen(
        dashboardNotifierProvider,
        (_, next) => seen.add(next),
      );

      final refresh =
          container.read(dashboardNotifierProvider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);
      useCase.completeAll(const Left(failure));

      expect(await refresh, failure);
      expect(
        container.read(dashboardNotifierProvider).value?.clubName,
        'First',
      );
      expect(seen, isEmpty, reason: 'the home never blanks out');
    });
  });
}
