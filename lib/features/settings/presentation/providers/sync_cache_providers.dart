import 'package:easy_localization/easy_localization.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/realtime/realtime_ref.dart';
import '../../../../core/realtime/realtime_resource_registry.dart';
import '../../../../providers/catalogs_provider.dart';
import '../../../../providers/json_file_cache_provider.dart';
import '../../../../providers/storage_provider.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../members/presentation/providers/members_providers.dart';
import '../../data/repositories/cache_repository_impl.dart';
import '../../domain/entities/cache_info.dart';
import '../../domain/entities/sync_result.dart';
import '../../domain/repositories/cache_repository.dart';
import 'server_cache_invalidation.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;

/// Singleton repository. Kept non-autoDispose — the repo is cheap and we
/// want [cacheInfoProvider] / mutations to share one instance across
/// rebuilds of the Settings screen.
final cacheRepositoryProvider = Provider<CacheRepository>((ref) {
  final storage = ref.watch(localStorageProvider);
  return CacheRepositoryImpl(localStorage: storage);
});

/// Reactive snapshot of the cache footprint + last sync timestamp.
///
/// Invalidate this provider (via `ref.invalidate(cacheInfoProvider)`) to
/// force a re-scan — used after clearing the cache or after a successful
/// force-sync so the UI picks up the new "hace X min" value.
final cacheInfoProvider = FutureProvider.autoDispose<CacheInfo>((ref) async {
  final repo = ref.watch(cacheRepositoryProvider);
  return repo.getCacheInfo();
});

// ── Force-sync controller ────────────────────────────────────────────────────

/// State for [syncControllerProvider]. Thin enum + optional result — the UI
/// reads `.inProgress` to gate the button and `.lastResult` for the snackbar.
class SyncControllerState {
  final bool inProgress;
  final SyncResult? lastResult;

  const SyncControllerState(
      {required this.inProgress, required this.lastResult});

  const SyncControllerState.idle()
      : inProgress = false,
        lastResult = null;

  SyncControllerState copyWith({bool? inProgress, SyncResult? lastResult}) {
    return SyncControllerState(
      inProgress: inProgress ?? this.inProgress,
      lastResult: lastResult ?? this.lastResult,
    );
  }
}

class SyncController extends Notifier<SyncControllerState> {
  @override
  SyncControllerState build() => const SyncControllerState.idle();

  /// Runs a force-sync. Callers pass a [RealtimeRef] wrapping their own
  /// [WidgetRef] so provider invalidations affect the active tree.
  Future<SyncResult> run(RealtimeRef rtRef) async {
    if (state.inProgress) {
      // Guard against double-taps — return the last known result so the
      // caller can still render something if it wants.
      return state.lastResult ?? const SyncResult.error('busy');
    }
    state = state.copyWith(inProgress: true);
    final repo = ref.read(cacheRepositoryProvider);
    SyncResult result;
    try {
      // Disk first. Invalidating providers while the 24h catalog JSON or the
      // 90s dashboard JSON is still valid just paints the same payload.
      final storage = ref.read(localStorageProvider);
      await bumpCatalogCacheGeneration(storage);
      await clearDashboardSummaryDiskCache(storage);
      await ref.read(jsonFileCacheProvider).deleteAll();
      final ctx = rtRef.read(clubContextProvider).currentValue;
      RealtimeResourceRegistry.invalidateAll(rtRef, ctx?.sectionId ?? -1);
      invalidateSessionServerCaches(rtRef);
      result = await repo.recordSuccessfulSync(DateTime.now());
    } catch (e) {
      String message;
      try {
        message = 'settings.force_sync_error'.tr();
      } catch (_) {
        message = 'Force sync failed';
      }
      result = SyncResult.error(message);
    }
    // Refresh the info tile so "Última sincronización" updates.
    ref.invalidate(cacheInfoProvider);
    state = SyncControllerState(inProgress: false, lastResult: result);
    return result;
  }
}

final syncControllerProvider =
    NotifierProvider.autoDispose<SyncController, SyncControllerState>(
  SyncController.new,
);

// ── Clear-cache controller ───────────────────────────────────────────────────

/// Mode for [ClearCacheController.run] — the UI chooses based on which
/// menu item the user tapped.
enum ClearCacheMode { imagesOnly, allData }

class ClearCacheState {
  final bool inProgress;
  final String? errorMessage;

  const ClearCacheState({required this.inProgress, required this.errorMessage});

  const ClearCacheState.idle()
      : inProgress = false,
        errorMessage = null;
}

class ClearCacheController extends Notifier<ClearCacheState> {
  @override
  ClearCacheState build() => const ClearCacheState.idle();

  Future<bool> run(ClearCacheMode mode) async {
    if (state.inProgress) return false;
    state = const ClearCacheState(inProgress: true, errorMessage: null);
    try {
      final repo = ref.read(cacheRepositoryProvider);
      if (mode == ClearCacheMode.imagesOnly) {
        await repo.clearImageCaches();
      } else {
        await repo.clearAllData();
        ref.read(jsonFileCacheProvider).resetSession();
        final rtRef = RealtimeRef.fromRef(ref);
        final ctx = ref.read(clubContextProvider).currentValue;
        RealtimeResourceRegistry.invalidateAll(rtRef, ctx?.sectionId ?? -1);
        invalidateSessionServerCaches(rtRef);
      }
      ref.invalidate(cacheInfoProvider);
      state = const ClearCacheState(inProgress: false, errorMessage: null);
      return true;
    } catch (e) {
      state =
          ClearCacheState(inProgress: false, errorMessage: userErrorMessage(e));
      return false;
    }
  }
}

final clearCacheControllerProvider =
    NotifierProvider.autoDispose<ClearCacheController, ClearCacheState>(
  ClearCacheController.new,
);
