import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/acting_for_session.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/storage/local_storage.dart';
import '../../../../core/usecases/usecase.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../providers/dio_provider.dart';
import '../../../../providers/storage_provider.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../home_widgets/next_activity_widget_sync.dart';
import '../../data/datasources/dashboard_remote_data_source.dart';
import '../../data/models/dashboard_summary_model.dart';
import '../../data/repositories/dashboard_repository_impl.dart';
import '../../domain/entities/dashboard_summary.dart';
import '../../domain/repositories/dashboard_repository.dart';
import '../../domain/usecases/get_dashboard_data.dart';

const Duration _dashboardSummaryRefreshThrottle = Duration(seconds: 30);
const String _dashboardSummaryRefreshAttemptedAtSuffix =
    '_refresh_attempted_at';
final Set<String> _dashboardSummaryRefreshInFlightKeys = {};

String _dashboardSummaryCacheKey({
  required String userId,
  required String assignmentId,
}) {
  return '${AppConstants.dashboardSummaryCacheKeyPrefix}_$userId'
      '_assignment_$assignmentId';
}

/// Borra el resumen del dashboard guardado en disco, incluida la marca de
/// tiempo y el throttle de refresco. Lo usan el logout y la sincronización
/// forzada: invalidar el provider no basta, porque un TTL vigente vuelve a
/// pintar el JSON viejo.
Future<void> clearDashboardSummaryDiskCache(LocalStorage storage) {
  final keys = storage
      .getKeys()
      .where(
        (key) => key.startsWith(AppConstants.dashboardSummaryCacheKeyPrefix),
      )
      .toList(growable: false);
  return Future.wait(keys.map(storage.remove));
}

/// Último resumen guardado, aunque ya no esté fresco.
///
/// El home lo pinta al instante y [DashboardNotifier] refresca detrás si el
/// snapshot tiene más de [_dashboardSummaryRefreshThrottle]. Un JSON corrupto
/// se descarta para no dejar la pantalla trabada.
DashboardSummary? _readCachedDashboardSummary({
  required LocalStorage storage,
  required String cacheKey,
}) {
  final raw = storage.getString(cacheKey);
  if (raw == null || raw.isEmpty) return null;

  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return DashboardSummaryModel.fromJson(decoded);
    }
    if (decoded is Map) {
      return DashboardSummaryModel.fromJson(Map<String, dynamic>.from(decoded));
    }
    return null;
  } catch (e) {
    unawaited(storage.remove(cacheKey));
    unawaited(storage.remove('${cacheKey}_cached_at'));
    return null;
  }
}

Future<void> _saveCachedDashboardSummary({
  required LocalStorage storage,
  required String cacheKey,
  required DashboardSummary summary,
}) async {
  final serializable = (summary is DashboardSummaryModel)
      ? summary.toJson()
      : DashboardSummaryModel(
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

  await storage.saveString(cacheKey, jsonEncode(serializable));
  await storage.setCachedAt(cacheKey);
}

bool _shouldRefreshCachedDashboardSummary({
  required LocalStorage storage,
  required String cacheKey,
}) {
  final cachedAt = storage.getCachedAt(cacheKey);
  if (cachedAt == null) return true;

  final now = DateTime.now();
  final cacheAge =
      now.difference(DateTime.fromMillisecondsSinceEpoch(cachedAt));
  if (cacheAge <= _dashboardSummaryRefreshThrottle) {
    return false;
  }

  final lastRefreshAttemptAt = storage.getInt(
    '$cacheKey$_dashboardSummaryRefreshAttemptedAtSuffix',
  );
  if (lastRefreshAttemptAt == null) {
    return true;
  }

  final attemptAge = now.difference(
    DateTime.fromMillisecondsSinceEpoch(lastRefreshAttemptAt),
  );
  return attemptAge > _dashboardSummaryRefreshThrottle;
}

Future<void> _markDashboardSummaryRefreshAttempt({
  required LocalStorage storage,
  required String cacheKey,
}) {
  return storage.saveInt(
    '$cacheKey$_dashboardSummaryRefreshAttemptedAtSuffix',
    DateTime.now().millisecondsSinceEpoch,
  );
}

/// Provider para la fuente de datos remota del dashboard
final dashboardRemoteDataSourceProvider =
    Provider<DashboardRemoteDataSource>((ref) {
  return DashboardRemoteDataSourceImpl(
    dio: ref.read(dioProvider),
    baseUrl: ref.read(apiBaseUrlProvider),
  );
});

/// Provider para el repositorio del dashboard
final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return DashboardRepositoryImpl(
    remoteDataSource: ref.read(dashboardRemoteDataSourceProvider),
    networkInfo: ref.read(networkInfoProvider),
  );
});

/// Provider para el caso de uso de obtener el resumen del dashboard
final getDashboardSummaryProvider = Provider<GetDashboardSummary>((ref) {
  return GetDashboardSummary(ref.read(dashboardRepositoryProvider));
});

/// Notifier para manejar los datos del dashboard
class DashboardNotifier extends AsyncNotifier<DashboardSummary?> {
  bool _isDisposed = false;

  /// Publica la próxima actividad en el widget del sistema.
  ///
  /// El widget se ve FUERA de la app (pantalla de inicio, bloqueo), así que
  /// mientras se actúa por un dependiente no se escribe nada: la actividad del
  /// menor no debe quedar a la vista fuera de la sesión de la app (FP-49).
  void _publishWidget(DashboardSummary summary) {
    if (_isDisposed || ref.read(actingForSessionProvider).isActing) return;
    unawaited(publishNextActivityWidget(summary));
  }

  @override
  Future<DashboardSummary?> build() async {
    // Reaccionar a cambios en la sesión: si el usuario se desloguea, limpiar.
    // También reaccionar a cambios en el contexto activo (club switch) para
    // que el dashboard se refresque con los datos del nuevo club.
    final (userId, activeAssignmentId) = await ref.watch(
      authNotifierProvider.selectAsync(
        (user) => (user?.id, user?.authorization?.activeAssignmentId),
      ),
    );
    if (userId == null) return null;

    // Do NOT fetch the dashboard while the active assignment is unknown.
    // When the datasource runs auto-activation (PATCH /auth/me/context), the
    // auth state briefly has a valid userId but a null activeAssignmentId.
    // Fetching at that moment hits /dashboard/summary before the server context
    // has been updated, returning stale data from the previous session. We wait
    // until the auto-activation completes and the auth state emits a non-null
    // activeAssignmentId before making the dashboard request.
    if (activeAssignmentId == null) return null;

    final cancelToken = CancelToken();
    ref.onDispose(() => cancelToken.cancel());
    ref.onDispose(() {
      _isDisposed = true;
    });

    return _fetchFromCacheOrApi(
      userId: userId,
      activeAssignmentId: activeAssignmentId,
      cancelToken: cancelToken,
    );
  }

  Future<DashboardSummary?> _fetchFromCacheOrApi({
    required String userId,
    required String activeAssignmentId,
    CancelToken? cancelToken,
  }) async {
    final storage = ref.read(localStorageProvider);
    final cacheKey = _dashboardSummaryCacheKey(
      userId: userId,
      assignmentId: activeAssignmentId,
    );

    final cached = _readCachedDashboardSummary(
      storage: storage,
      cacheKey: cacheKey,
    );
    if (cached != null) {
      _publishWidget(cached);
      _scheduleBackgroundRefresh(
        cacheKey: cacheKey,
        userId: userId,
        activeAssignmentId: activeAssignmentId,
      );
      return cached;
    }

    return _fetchAndCache(
      storage: storage,
      cacheKey: cacheKey,
      cancelToken: cancelToken,
    );
  }

  Future<DashboardSummary?> _fetchAndCache({
    required LocalStorage storage,
    required String cacheKey,
    CancelToken? cancelToken,
  }) async {
    final result = await ref.read(getDashboardSummaryProvider)(
      const NoParams(),
      cancelToken: cancelToken,
    );

    final summary = result.fold(
      (failure) => null,
      (dashboard) => dashboard,
    );
    if (summary != null) {
      await _saveCachedDashboardSummary(
        storage: storage,
        cacheKey: cacheKey,
        summary: summary,
      );
      if (!_isDisposed) {
        _publishWidget(summary);
      }
    }

    return summary;
  }

  Future<void> _refreshInBackground({
    required LocalStorage storage,
    required String cacheKey,
    required String userId,
    required String activeAssignmentId,
  }) async {
    if (_dashboardSummaryRefreshInFlightKeys.contains(cacheKey)) {
      return;
    }

    _dashboardSummaryRefreshInFlightKeys.add(cacheKey);
    try {
      final result = await ref.read(getDashboardSummaryProvider)(
        const NoParams(),
        cancelToken: CancelToken(),
      );
      final summary = result.fold((_) => null, (dashboard) => dashboard);
      if (summary == null) return;

      await _saveCachedDashboardSummary(
        storage: storage,
        cacheKey: cacheKey,
        summary: summary,
      );

      final (refreshedUserId, refreshedActiveAssignmentId) = await ref.read(
        authNotifierProvider.selectAsync(
          (user) => (user?.id, user?.authorization?.activeAssignmentId),
        ),
      );
      if (refreshedUserId != userId ||
          refreshedActiveAssignmentId != activeAssignmentId) {
        return;
      }
      if (_isDisposed) {
        return;
      }

      _publishWidget(summary);
      state = AsyncValue.data(summary);
    } catch (_) {
      // Ignore background refresh failures so valid cached data stays visible.
      // Next build/focused refresh can recover from transient API issues.
    } finally {
      _dashboardSummaryRefreshInFlightKeys.remove(cacheKey);
    }
  }

  void _scheduleBackgroundRefresh({
    required String cacheKey,
    required String userId,
    required String activeAssignmentId,
  }) {
    final storage = ref.read(localStorageProvider);
    if (!_shouldRefreshCachedDashboardSummary(
      storage: storage,
      cacheKey: cacheKey,
    )) {
      return;
    }

    unawaited(
      _markDashboardSummaryRefreshAttempt(
        storage: storage,
        cacheKey: cacheKey,
      ),
    );
    unawaited(
      _refreshInBackground(
        storage: storage,
        cacheKey: cacheKey,
        userId: userId,
        activeAssignmentId: activeAssignmentId,
      ),
    );
  }

  /// Recargar los datos del dashboard.
  ///
  /// Si ya había un resumen en pantalla se queda visible mientras recarga y
  /// también si la recarga falla: en ese caso devuelve el fallo para que la
  /// vista avise. Sin resumen previo, el fallo queda en el estado.
  Future<Failure?> refresh() async {
    final previous = state.currentValue;
    if (previous == null) state = const AsyncValue.loading();

    final cancelToken = CancelToken();
    ref.onDispose(() => cancelToken.cancel());

    final (userId, activeAssignmentId) = await ref.read(
      authNotifierProvider.selectAsync(
        (user) => (user?.id, user?.authorization?.activeAssignmentId),
      ),
    );
    if (userId == null || activeAssignmentId == null) {
      state = const AsyncValue.data(null);
      return null;
    }

    final storage = ref.read(localStorageProvider);
    final cacheKey = _dashboardSummaryCacheKey(
      userId: userId,
      assignmentId: activeAssignmentId,
    );

    final result = await ref.read(getDashboardSummaryProvider)(
      const NoParams(),
      cancelToken: cancelToken,
    );

    final (failure, summary) = result.fold(
      (failure) => (failure, null),
      (dashboard) => (null, dashboard),
    );
    if (summary == null) {
      if (failure != null && previous != null) return failure;
      state = failure == null
          ? const AsyncValue.data(null)
          : AsyncValue.error(failure, StackTrace.current);
      return failure;
    }

    await _saveCachedDashboardSummary(
      storage: storage,
      cacheKey: cacheKey,
      summary: summary,
    );
    _publishWidget(summary);
    state = AsyncValue.data(summary);
    return null;
  }
}

/// Provider para el notifier del dashboard
final dashboardNotifierProvider =
    AsyncNotifierProvider<DashboardNotifier, DashboardSummary?>(() {
  return DashboardNotifier();
});
