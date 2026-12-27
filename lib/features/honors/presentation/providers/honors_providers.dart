import '../utils/honor_submission_readiness.dart';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../auth/presentation/providers/acting_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../../core/config/route_access.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/providers/keep_alive_during.dart';
import '../../../../core/widgets/instructor_selection.dart';
import '../../../../providers/dio_provider.dart';
import '../../../../providers/json_file_cache_provider.dart';
import '../../../../core/storage/cache_first.dart';
import '../../../../core/storage/json_file_cache.dart';
import '../../../../core/usecases/usecase.dart';
import '../../data/models/honor_group_model.dart';
import '../../data/datasources/honors_remote_data_source.dart';
import '../../data/repositories/honors_repository_impl.dart';
import '../../domain/entities/honor.dart';
import '../../domain/entities/honor_category.dart';
import '../../domain/entities/honor_group.dart';
import '../../domain/entities/honor_requirement.dart';
import '../../domain/entities/user_honor.dart';
import '../../domain/entities/user_honor_update.dart';
import '../../domain/entities/user_honor_requirement_progress.dart';
import '../../domain/repositories/honors_repository.dart';
import '../../domain/usecases/cancel_honor_instructor_proposal.dart';
import '../../domain/usecases/get_honor_categories.dart';
import '../../domain/usecases/get_honor_requirements.dart';
import '../../domain/usecases/get_honors.dart';
import '../../domain/usecases/get_user_honor_progress.dart';
import '../../domain/usecases/get_user_honors.dart';
import '../../domain/usecases/propose_honor_instructor.dart';
import '../../domain/usecases/register_user_honor.dart';
import '../../domain/usecases/start_honor.dart';
import '../../domain/usecases/update_requirement_progress.dart';
import '../../domain/usecases/upload_honor_file.dart';
import '../../domain/usecases/upload_requirement_evidence.dart';
import '../../domain/usecases/delete_requirement_evidence.dart';
import '../../../members/presentation/providers/members_providers.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;
import 'package:sacdia_app/core/utils/search_text.dart';

/// Provider para el data source remoto de especialidades
final honorsRemoteDataSourceProvider = Provider<HonorsRemoteDataSource>((ref) {
  final dio = ref.read(dioProvider);
  final baseUrl = ref.read(apiBaseUrlProvider);

  return HonorsRemoteDataSourceImpl(
    dio: dio,
    baseUrl: baseUrl,
  );
});

/// Provider para el repositorio de especialidades
final honorsRepositoryProvider = Provider<HonorsRepository>((ref) {
  final remoteDataSource = ref.read(honorsRemoteDataSourceProvider);
  final networkInfo = ref.read(networkInfoProvider);

  return HonorsRepositoryImpl(
    remoteDataSource: remoteDataSource,
    networkInfo: networkInfo,
  );
});

/// Provider para el caso de uso de obtener categorías
final getHonorCategoriesProvider = Provider<GetHonorCategories>((ref) {
  return GetHonorCategories(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de obtener especialidades
final getHonorsProvider = Provider<GetHonors>((ref) {
  return GetHonors(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de obtener especialidades de usuario
final getUserHonorsProvider = Provider<GetUserHonors>((ref) {
  return GetUserHonors(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de iniciar especialidad
final startHonorProvider = Provider<StartHonor>((ref) {
  return StartHonor(ref.read(honorsRepositoryProvider));
});

/// Casos de uso de la propuesta de instructor en una especialidad aprobada.
final proposeHonorInstructorProvider = Provider<ProposeHonorInstructor>((ref) {
  return ProposeHonorInstructor(ref.read(honorsRepositoryProvider));
});

final cancelHonorInstructorProposalProvider =
    Provider<CancelHonorInstructorProposal>((ref) {
  return CancelHonorInstructorProposal(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de registrar especialidad completa
final registerUserHonorProvider = Provider<RegisterUserHonor>((ref) {
  return RegisterUserHonor(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de subir archivo de evidencia general
final uploadHonorFileProvider = Provider<UploadHonorFile>((ref) {
  return UploadHonorFile(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de subir evidencia puntual por requisito.
final uploadRequirementEvidenceProvider =
    Provider<UploadRequirementEvidence>((ref) {
  return UploadRequirementEvidence(ref.read(honorsRepositoryProvider));
});

final deleteRequirementEvidenceProvider =
    Provider<DeleteRequirementEvidence>((ref) {
  return DeleteRequirementEvidence(ref.read(honorsRepositoryProvider));
});

/// Provider para las categorías de especialidades
final honorCategoriesProvider =
    FutureProvider.autoDispose<List<HonorCategory>>((ref) async {
  ref.keepAlive();
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());

  final getHonorCategories = ref.read(getHonorCategoriesProvider);
  final result =
      await getHonorCategories(const NoParams(), cancelToken: cancelToken);

  return result.fold(
    (failure) => throw failure,
    (categories) => categories,
  );
});

/// Lookup a category by id from the cached [honorCategoriesProvider].
/// Avoids repeating `firstWhere` over the full list inside widget builds.
final categoryByIdProvider =
    Provider.autoDispose.family<HonorCategory?, int>((ref, categoryId) {
  final categoriesAsync = ref.watch(honorCategoriesProvider);
  return categoriesAsync.maybeWhen(
    data: (cats) {
      for (final c in cats) {
        if (c.id == categoryId) return c;
      }
      return null;
    },
    orElse: () => null,
  );
});

/// Provider para especialidades filtradas
final honorsProvider = FutureProvider.autoDispose
    .family<List<Honor>, GetHonorsParams>((ref, params) async {
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());

  final getHonors = ref.read(getHonorsProvider);
  final result = await getHonors(params, cancelToken: cancelToken);

  return result.fold(
    (failure) => throw failure,
    (honors) => honors,
  );
});

/// Provider para las especialidades de un usuario.
/// keepAlive: el provider se mantiene vivo mientras el árbol esté montado,
/// evitando re-fetches al cambiar de tab y eliminando el retry loop 429.
final userHonorsProvider =
    FutureProvider.autoDispose<List<UserHonor>>((ref) async {
  ref.keepAlive();
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());

  // Fix 1: use selectAsync to avoid watching the full auth state object.
  // This provider only rebuilds when the userId itself changes, not on every
  // auth state field update.
  final userId = await ref.watch(
    authNotifierProvider.selectAsync((user) => user?.id),
  );

  if (userId == null) {
    throw Exception(tr('errors.user_not_authenticated'));
  }

  final getUserHonors = ref.read(getUserHonorsProvider);
  final result = await getUserHonors(GetUserHonorsParams(userId: userId),
      cancelToken: cancelToken);

  return result.fold(
    (failure) => throw failure,
    (userHonors) => userHonors,
  );
});

/// User honors constrained to the active club section.
///
/// Adventurers only see Adventurer honors. Pathfinders see Pathfinder honors.
/// Master Guides see both Pathfinder and Master Guide honors because their
/// curriculum can reuse Pathfinder specialties plus GM-exclusive ones.
final sectionScopedUserHonorsProvider =
    Provider.autoDispose<AsyncValue<List<UserHonor>>>((ref) {
  final userHonorsAsync = ref.watch(userHonorsProvider);
  final activeClubTypeAsync = ref.watch(activeHonorCatalogClubTypeIdProvider);

  if (userHonorsAsync is AsyncLoading || activeClubTypeAsync is AsyncLoading) {
    return const AsyncValue.loading();
  }
  if (userHonorsAsync is AsyncError) {
    return AsyncValue.error(
        userHonorsAsync.error!, userHonorsAsync.stackTrace!);
  }
  if (activeClubTypeAsync is AsyncError) {
    return AsyncValue.error(
      activeClubTypeAsync.error!,
      activeClubTypeAsync.stackTrace!,
    );
  }

  final activeClubTypeId = activeClubTypeAsync.value;
  final userHonors = userHonorsAsync.currentValue ?? const <UserHonor>[];
  if (activeClubTypeId == null) return AsyncValue.data(userHonors);

  return AsyncValue.data(
    userHonors
        .where((h) => _honorIsVisibleForActiveClubType(
              _honorClubTypeIdFor(h.honorClubTypeId, h.honorClubTypeName),
              activeClubTypeId,
            ))
        .toList(),
  );
});

/// Provider para estadísticas de especialidades del usuario derivadas localmente.
///
/// Computes stats synchronously from [sectionScopedUserHonorsProvider] — no extra API call.
/// Returns an [AsyncValue<Map<String, dynamic>>] with the same shape used
/// across the app:
///   - 'total'       : total user honors
///   - 'validated'   : count with validationStatus == 'APPROVED'
///   - 'completed'   : alias for 'validated' (used by my_honors_view)
///   - 'in_progress' : count not yet APPROVED
final userHonorStatsLocalProvider =
    Provider<AsyncValue<Map<String, dynamic>>>((ref) {
  final userHonorsAsync = ref.watch(sectionScopedUserHonorsProvider);

  return userHonorsAsync.whenData((honors) {
    final total = honors.length;
    final validated = honors.where((h) => h.isCompleted).length;
    final inProgress = total - validated;

    return {
      'total': total,
      'validated': validated,
      'completed': validated,
      'in_progress': inProgress,
    };
  });
});

/// Catálogo agrupado. El primer arranque del proceso pinta el archivo y, si
/// tiene más de un día, lo refresca detrás. Un invalidate posterior va a la red.
final honorsGroupedByCategoryProvider =
    FutureProvider.autoDispose<List<HonorGroup>>((ref) async {
  ref.keepAlive();
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());

  return cacheFirst<List<HonorGroup>>(
    ref: ref,
    cache: ref.read(jsonFileCacheProvider),
    key: kHonorsGroupedCacheKey,
    refreshAfter: const Duration(hours: 24),
    decode: decodeHonorGroupCache,
    encode: encodeHonorGroupCache,
    fetch: () async {
      final repository = ref.read(honorsRepositoryProvider);
      final result = await repository.getHonorsGroupedByCategory(
        cancelToken: cancelToken,
      );
      return result.fold(
        (failure) => throw failure,
        (groups) => groups,
      );
    },
  );
});

/// Notifier para manejar inscripciones en especialidades
class HonorEnrollmentNotifier extends AsyncNotifier<UserHonor?> {
  @override
  Future<UserHonor?> build() async => null;

  /// Inscribir a un usuario en una especialidad
  Future<void> enrollInHonor(String userId, int honorId) async {
    state = const AsyncValue.loading();

    final result = await ref.read(startHonorProvider)(
      StartHonorParams(userId: userId, honorId: honorId),
    );

    state = result.fold(
      (failure) => AsyncValue.error(failure.message, StackTrace.current),
      (userHonor) => AsyncValue.data(userHonor),
    );
  }
}

/// Provider para el notifier de inscripción en especialidades
final honorEnrollmentNotifierProvider =
    AsyncNotifierProvider.autoDispose<HonorEnrollmentNotifier, UserHonor?>(() {
  return HonorEnrollmentNotifier();
});

// ── Honor evidence actions ──────────────────────────────────────────────────

class HonorEvidenceActionsNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  // The evidence screen only `ref.read`s this notifier. Without keeping it
  // alive it is disposed mid-upload, and a file that did reach the server is
  // reported as failed (see keepAliveDuring).
  Future<bool> uploadFile({
    required String userId,
    required int honorId,
    required File file,
    required String fileName,
    HonorFileUploadField uploadField = HonorFileUploadField.images,
    bool skipInvalidation = false,
  }) =>
      ref.keepAliveDuring(() async {
        state = const AsyncValue.loading();

        final result = await ref.read(uploadHonorFileProvider)(
          UploadHonorFileParams(
            userId: userId,
            honorId: honorId,
            file: file,
            fileName: fileName,
            uploadField: uploadField,
          ),
        );

        return result.fold(
          (failure) {
            state = AsyncValue.error(failure.message, StackTrace.current);
            return false;
          },
          (_) {
            state = const AsyncValue.data(null);
            if (!skipInvalidation) {
              invalidateHonorEvidence(honorId);
            }
            return true;
          },
        );
      });

  void invalidateHonorEvidence(int honorId) {
    ref.invalidate(userHonorsProvider);
    ref.invalidate(userHonorForHonorProvider(honorId));
  }

  /// Saves the instructor (the whole choice, `none` removes it).
  ///
  /// Does not touch [state]: the card shows its own progress. On success the
  /// list is refreshed. Returns null when saved, or why it was not.
  Future<Failure?> saveInstructor({
    required String userId,
    required int honorId,
    required InstructorSelection instructor,
  }) =>
      _patch(userId, honorId, honorInstructorPatch(instructor));

  /// Saves the day the member finished the honor.
  Future<Failure?> saveCompletedAt({
    required String userId,
    required int honorId,
    required DateTime completedAt,
  }) =>
      _patch(userId, honorId, honorCompletedAtPatch(completedAt));

  // The info tab calls this with `ref.read(...notifier)` and never watches the
  // provider, so it must stay alive until the list is refreshed.
  Future<Failure?> _patch(
    String userId,
    int honorId,
    Map<String, dynamic> data,
  ) =>
      ref.keepAliveDuring(() async {
        final result = await ref
            .read(honorsRepositoryProvider)
            .updateUserHonor(userId, honorId, data);
        return result.fold(
          (failure) => failure,
          (_) {
            invalidateHonorEvidence(honorId);
            return null;
          },
        );
      });

  Future<bool> deleteEvidenceFile({
    required String userId,
    required UserHonor userHonor,
    required String imageUrl,
  }) =>
      ref.keepAliveDuring(() async {
        state = const AsyncValue.loading();

        final updatedImages =
            userHonor.images.where((url) => url != imageUrl).toList();

        final result = await ref.read(honorsRepositoryProvider).updateUserHonor(
          userId,
          userHonor.honorId,
          {'images': updatedImages},
        );

        return result.fold(
          (failure) {
            state = AsyncValue.error(failure.message, StackTrace.current);
            return false;
          },
          (_) {
            state = const AsyncValue.data(null);
            ref.invalidate(userHonorsProvider);
            ref.invalidate(userHonorForHonorProvider(userHonor.honorId));
            return true;
          },
        );
      });
}

final honorEvidenceActionsNotifierProvider =
    AsyncNotifierProvider.autoDispose<HonorEvidenceActionsNotifier, void>(
  HonorEvidenceActionsNotifier.new,
);

// ── Instructor proposal on an approved honor (D11) ─────────────────────────

/// Proposes or withdraws the instructor of an approved honor. Never touches
/// [state]: the card shows its own progress. It does not use the `PATCH`.
///
/// On success it waits for the refreshed list, so the card swaps straight to
/// the new state. Both methods return null when done, or why they were not.
class InstructorProposalActionsNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<Failure?> propose({
    required String userId,
    required int honorId,
    required InstructorSelection instructor,
  }) async {
    final result = await ref.read(proposeHonorInstructorProvider)(
      ProposeHonorInstructorParams(
        userId: userId,
        honorId: honorId,
        instructor: instructor,
      ),
    );
    return _done(result.fold((f) => f, (_) => null));
  }

  Future<Failure?> cancel({
    required String userId,
    required int honorId,
  }) async {
    final result = await ref.read(cancelHonorInstructorProposalProvider)(
      CancelHonorInstructorProposalParams(userId: userId, honorId: honorId),
    );
    return _done(result.fold((f) => f, (_) => null));
  }

  /// Re-reads the list (the honor or the proposal changed elsewhere).
  Future<void> refresh() async {
    ref.invalidate(userHonorsProvider);
    try {
      await ref.read(userHonorsProvider.future);
    } catch (_) {
      // The screen shows its own load error if the refresh fails.
    }
  }

  Future<Failure?> _done(Failure? failure) async {
    if (failure == null) await refresh();
    return failure;
  }
}

final instructorProposalActionsNotifierProvider =
    AsyncNotifierProvider.autoDispose<InstructorProposalActionsNotifier, void>(
  InstructorProposalActionsNotifier.new,
);

// ── Requirement evidence actions ───────────────────────────────────────────

class RequirementEvidenceActionsNotifier extends AsyncNotifier<void> {
  RequirementEvidenceActionsNotifier(this.arg);

  final int arg;

  @override
  Future<void> build() async {}

  Future<bool> uploadRequirementEvidence({
    required String userId,
    required int honorId,
    required int requirementId,
    required File file,
    void Function(double progress)? onProgress,
  }) =>
      // Callers only `ref.read` this notifier: keep it alive until the upload
      // settles (see keepAliveDuring).
      ref.keepAliveDuring(() async {
        state = const AsyncValue.loading();

        final result = await ref.read(uploadRequirementEvidenceProvider)(
          UploadRequirementEvidenceParams(
            userId: userId,
            honorId: honorId,
            requirementId: requirementId,
            file: file,
            onProgress: onProgress,
          ),
        );

        return result.fold<bool>(
          (failure) {
            state = AsyncValue.error(failure.message, StackTrace.current);
            return false;
          },
          (_) {
            state = const AsyncValue.data(null);
            ref.invalidate(userHonorProgressProvider(honorId));
            return true;
          },
        );
      });

  Future<bool> deleteRequirementEvidence({
    required String userId,
    required int honorId,
    required int requirementId,
    required int evidenceId,
  }) =>
      // Same as the upload: callers only `ref.read` this notifier.
      ref.keepAliveDuring(() async {
        state = const AsyncValue.loading();

        final result = await ref.read(deleteRequirementEvidenceProvider)(
          DeleteRequirementEvidenceParams(
            userId: userId,
            honorId: honorId,
            requirementId: requirementId,
            evidenceId: evidenceId,
          ),
        );

        return result.fold<bool>(
          (failure) {
            state = AsyncValue.error(failure.message, StackTrace.current);
            return false;
          },
          (_) {
            state = const AsyncValue.data(null);
            ref.invalidate(userHonorProgressProvider(honorId));
            return true;
          },
        );
      });
}

final requirementEvidenceActionsNotifierProvider = AsyncNotifierProvider
    .autoDispose
    .family<RequirementEvidenceActionsNotifier, void, int>(
  RequirementEvidenceActionsNotifier.new,
);

// ── Honor completion mode actions ───────────────────────────────────────────

UserHonor _userHonorWithCompletionMode(
  UserHonor userHonor,
  HonorCompletionMode completionMode,
) {
  if (userHonor.completionMode == completionMode) return userHonor;

  return UserHonor(
    id: userHonor.id,
    honorId: userHonor.honorId,
    userId: userHonor.userId,
    active: userHonor.active,
    validate: userHonor.validate,
    validationStatus: userHonor.validationStatus,
    completionMode: completionMode,
    certificate: userHonor.certificate,
    images: userHonor.images,
    document: userHonor.document,
    date: userHonor.date,
    submittedAt: userHonor.submittedAt,
    validatedById: userHonor.validatedById,
    validatedByName: userHonor.validatedByName,
    validatedByRoleName: userHonor.validatedByRoleName,
    validatedByRoleLabel: userHonor.validatedByRoleLabel,
    validatedAt: userHonor.validatedAt,
    rejectionReason: userHonor.rejectionReason,
    honorName: userHonor.honorName,
    honorImageUrl: userHonor.honorImageUrl,
    honorCategoryName: userHonor.honorCategoryName,
    honorCategoryId: userHonor.honorCategoryId,
    honorSkillLevel: userHonor.honorSkillLevel,
    completedAt: userHonor.completedAt,
    instructor: userHonor.instructor,
    instructorProposal: userHonor.instructorProposal,
    supportsInstructorProposal: userHonor.supportsInstructorProposal,
  );
}

final honorCompletionModeOverrideProvider =
    StateProvider<Map<int, UserHonor>>((ref) => const <int, UserHonor>{});

class HonorCompletionModeActionsNotifier extends AsyncNotifier<UserHonor?> {
  @override
  Future<UserHonor?> build() async => null;

  Future<bool> updateCompletionMode({
    required String userId,
    required int honorId,
    required HonorCompletionMode completionMode,
  }) async {
    state = const AsyncValue.loading();

    final result =
        await ref.read(honorsRepositoryProvider).updateHonorCompletionMode(
              userId: userId,
              honorId: honorId,
              completionMode: completionMode,
            );

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.message, StackTrace.current);
        return false;
      },
      (updatedUserHonor) {
        final effectiveUserHonor = _userHonorWithCompletionMode(
          updatedUserHonor,
          completionMode,
        );
        ref.read(honorCompletionModeOverrideProvider.notifier).update(
              (overrides) => {
                ...overrides,
                honorId: effectiveUserHonor,
              },
            );
        state = AsyncValue.data(effectiveUserHonor);
        ref.invalidate(userHonorsProvider);
        ref.invalidate(userHonorForHonorProvider(honorId));
        return true;
      },
    );
  }
}

final honorCompletionModeActionsNotifierProvider = AsyncNotifierProvider
    .autoDispose<HonorCompletionModeActionsNotifier, UserHonor?>(
  HonorCompletionModeActionsNotifier.new,
);

// ── Abandon honor actions ───────────────────────────────────────────────────

/// Leaves an enrolled honor (`DELETE /users/:userId/honors/:honorId`).
///
/// The backend only deactivates the enrollment and rejects honors that are
/// under review or already approved, so callers gate the action with
/// [UserHonor.canAbandon].
class HonorAbandonActionsNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> abandon({
    required String userId,
    required int honorId,
  }) async {
    state = const AsyncValue.loading();

    final result = await ref
        .read(honorsRepositoryProvider)
        .deleteUserHonor(userId, honorId);

    return result.fold(
      (failure) {
        state = AsyncValue.error(failure.message, StackTrace.current);
        return false;
      },
      (_) {
        // A stale work-mode override would keep the honor looking enrolled.
        ref.read(honorCompletionModeOverrideProvider.notifier).update(
              (overrides) => {...overrides}..remove(honorId),
            );
        state = const AsyncValue.data(null);
        ref.invalidate(userHonorsProvider);
        ref.invalidate(userHonorForHonorProvider(honorId));
        ref.invalidate(userHonorProgressProvider(honorId));
        ref.invalidate(honorEnrollmentNotifierProvider);
        return true;
      },
    );
  }
}

final honorAbandonActionsNotifierProvider =
    AsyncNotifierProvider.autoDispose<HonorAbandonActionsNotifier, void>(
  HonorAbandonActionsNotifier.new,
);

// ── Registration Notifier ────────────────────────────────────────────────────

/// Estado del formulario de registro de especialidad
enum HonorRegistrationStatus { idle, loading, success, error }

class HonorRegistrationState {
  final HonorRegistrationStatus status;
  final UserHonor? result;
  final String? errorMessage;

  const HonorRegistrationState({
    this.status = HonorRegistrationStatus.idle,
    this.result,
    this.errorMessage,
  });

  HonorRegistrationState copyWith({
    HonorRegistrationStatus? status,
    UserHonor? result,
    String? errorMessage,
  }) {
    return HonorRegistrationState(
      status: status ?? this.status,
      result: result ?? this.result,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Notifier para manejar el registro completo de especialidades
class HonorRegistrationNotifier extends Notifier<HonorRegistrationState> {
  @override
  HonorRegistrationState build() => const HonorRegistrationState();

  /// Registra la especialidad con los datos del formulario
  Future<bool> register(RegisterUserHonorParams params) async {
    state = state.copyWith(status: HonorRegistrationStatus.loading);

    final result = await ref.read(registerUserHonorProvider)(params);

    return result.fold(
      (failure) {
        state = state.copyWith(
          status: HonorRegistrationStatus.error,
          errorMessage: failure.message,
        );
        return false;
      },
      (userHonor) {
        state = state.copyWith(
          status: HonorRegistrationStatus.success,
          result: userHonor,
        );
        return true;
      },
    );
  }

  /// Resetea el estado del formulario
  void reset() {
    state = const HonorRegistrationState();
  }
}

/// Provider para el notifier de registro de especialidades
final honorRegistrationNotifierProvider = NotifierProvider.autoDispose<
    HonorRegistrationNotifier, HonorRegistrationState>(() {
  return HonorRegistrationNotifier();
});

/// Provider para verificar si el usuario ya tiene registrada una especialidad.
///
/// Plain [Provider] — synchronous derivation of [userHonorsProvider].
/// Returns null while [userHonorsProvider] is still loading (no enrollment
/// data yet), which is the correct default: show the "not enrolled" state
/// until the list resolves. Consumers that need to distinguish "loading" from
/// "not enrolled" should also watch [userHonorsProvider] directly.
final userHonorForHonorProvider =
    Provider.autoDispose.family<UserHonor?, int>((ref, honorId) {
  final userHonor = ref
      .watch(sectionScopedUserHonorsProvider)
      .value
      ?.where((h) => h.honorId == honorId)
      .firstOrNull;

  final override = ref.watch(
    honorCompletionModeOverrideProvider.select(
      (overrides) => overrides[honorId],
    ),
  );

  if (override == null) return userHonor;
  if (userHonor == null) return override;

  return _userHonorWithCompletionMode(userHonor, override.completionMode);
});

// ── Search & filter providers ─────────────────────────────────────────────

/// Search query for the catalog view. Debounce is handled in the UI.
final searchQueryProvider = StateProvider.autoDispose<String>((ref) => '');

/// Currently selected category ID for catalog filtering. null = "Todas".
final selectedCategoryProvider = StateProvider.autoDispose<int?>((ref) => null);

/// Numeric club type IDs used by the active section context.
const int _adventurersClubTypeId = 1;
const int _pathfindersClubTypeId = 2;
const int _masterGuidesClubTypeId = 3;

int? _clubTypeIdFromName(String? clubTypeName) {
  final normalized = clubTypeName?.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) return null;
  if (normalized.contains('aventur')) return _adventurersClubTypeId;
  if (normalized.contains('conquist')) return _pathfindersClubTypeId;
  if (normalized.contains('guia') || normalized.contains('guía')) {
    return _masterGuidesClubTypeId;
  }
  return null;
}

int? _honorClubTypeIdFor(int? clubTypeId, String? clubTypeName) {
  return clubTypeId ?? _clubTypeIdFromName(clubTypeName);
}

bool isAdventurerHonorClubType(int? clubTypeId) {
  return clubTypeId == _adventurersClubTypeId;
}

bool _honorIsVisibleForActiveClubType(
  int? honorClubTypeId,
  int activeClubTypeId,
) {
  if (honorClubTypeId == null) return false;

  if (activeClubTypeId == _masterGuidesClubTypeId) {
    return honorClubTypeId == _pathfindersClubTypeId ||
        honorClubTypeId == _masterGuidesClubTypeId;
  }

  return honorClubTypeId == activeClubTypeId;
}

/// Club type forced by the active club section.
///
/// `null` means there is no active section context, so the catalog falls back
/// to showing all loaded honors instead of hiding content unexpectedly.
final activeHonorCatalogClubTypeIdProvider =
    Provider.autoDispose<AsyncValue<int?>>((ref) {
  final clubContextAsync = ref.watch(clubContextProvider);
  return clubContextAsync.whenData((ctx) {
    return ctx?.clubTypeId ?? _clubTypeIdFromName(ctx?.clubTypeName);
  });
});

/// Fetches ALL honors ONCE from the network via the grouped-by-category endpoint
/// (single DB query, no pagination loop) and flattens the result into a plain list.
/// Category filtering and text search are done locally in [filteredHonorsProvider].
/// Consumers that need a network refresh should invalidate this provider directly.
///
/// autoDispose + keepAlive: survives tab switches without re-fetching, and is
/// properly disposed on logout when ref.invalidate(allHonorsProvider) is called.
final allHonorsProvider = FutureProvider.autoDispose<List<Honor>>((ref) async {
  ref.keepAlive();
  final groupsAsync = await ref.watch(honorsGroupedByCategoryProvider.future);
  return groupsAsync.expand((group) => group.honors).toList();
});

/// Lookup a honor by id from the cached [allHonorsProvider].
/// Replaces O(n) `firstWhere` calls inside widget builds with a derived
/// AsyncValue that re-runs only when the underlying catalog changes.
final honorByIdProvider =
    Provider.autoDispose.family<AsyncValue<Honor?>, int>((ref, honorId) {
  final honorsAsync = ref.watch(allHonorsProvider);
  return honorsAsync.whenData((honors) {
    for (final h in honors) {
      if (h.id == honorId) return h;
    }
    return null;
  });
});

/// All honors filtered by search query and selected category.
/// Used by the redesigned honors_catalog_view.
///
/// Fix 2: now a [Provider] (synchronous) that derives from [allHonorsProvider].
/// Filter/search changes no longer trigger network requests — they filter the
/// already-fetched list locally. The return type is [AsyncValue<List<Honor>>]
/// so existing consumers that call `.when(data:, loading:, error:)` on the
/// result of `ref.watch(filteredHonorsProvider)` continue to work unchanged.
///
/// NOTE: `ref.invalidate(filteredHonorsProvider)` in the catalog view resets
/// only the local filter computation. To also refetch from the network, also
/// call `ref.invalidate(allHonorsProvider)`.
final filteredHonorsProvider =
    Provider.autoDispose<AsyncValue<List<Honor>>>((ref) {
  final query = foldSearchText(ref.watch(searchQueryProvider));
  final activeClubTypeAsync = ref.watch(activeHonorCatalogClubTypeIdProvider);
  final categoryId = ref.watch(selectedCategoryProvider);
  final allHonorsAsync = ref.watch(allHonorsProvider);

  if (activeClubTypeAsync is AsyncLoading) return const AsyncValue.loading();
  if (activeClubTypeAsync is AsyncError) {
    return AsyncValue.error(
      activeClubTypeAsync.error!,
      activeClubTypeAsync.stackTrace!,
    );
  }

  return allHonorsAsync.whenData((honors) {
    final activeClubTypeId = activeClubTypeAsync.value;
    final byClubType = activeClubTypeId == null
        ? honors
        : honors
            .where((h) => _honorIsVisibleForActiveClubType(
                h.clubTypeId, activeClubTypeId))
            .toList();

    // Adventurer specialties do not use the legacy honor category chips.
    final effectiveCategoryId =
        isAdventurerHonorClubType(activeClubTypeId) ? null : categoryId;
    final byCategory = effectiveCategoryId == null
        ? byClubType
        : byClubType.where((h) => h.categoryId == effectiveCategoryId).toList();

    // Text search — only applied when query is at least 2 chars
    if (query.length < 2) return byCategory;
    return byCategory.where((h) => matchesSearch(h.name, query)).toList();
  });
});

/// Combines catalog honors with user honors to determine display status.
/// Returns a list of tuples: (Honor, UserHonor?) for rendering cards.
///
/// Synchronous derivation: filters and search changes do NOT trigger loading
/// states or network requests — they re-compute locally from already-fetched
/// data. The provider passes through AsyncValue states from its upstream
/// dependencies (allHonorsProvider, userHonorsProvider) so the UI shows
/// loading/error only during the initial fetch.
final honorsWithStatusProvider = Provider.autoDispose<
    AsyncValue<List<({Honor honor, UserHonor? userHonor})>>>((ref) {
  final filteredAsync = ref.watch(filteredHonorsProvider);
  final userHonorsAsync = ref.watch(sectionScopedUserHonorsProvider);

  // If either upstream is loading or errored, propagate that state
  if (filteredAsync is AsyncLoading || userHonorsAsync is AsyncLoading) {
    return const AsyncValue.loading();
  }
  if (filteredAsync is AsyncError) {
    return AsyncValue.error(
        (filteredAsync as AsyncError).error, StackTrace.current);
  }
  if (userHonorsAsync is AsyncError) {
    return AsyncValue.error(
        userHonorsAsync.error!, userHonorsAsync.stackTrace!);
  }

  final honors = filteredAsync.value ?? [];
  final userHonors = userHonorsAsync.currentValue ?? [];

  final result = honors.map((honor) {
    final uh = userHonors.cast<UserHonor?>().firstWhere(
          (u) => u!.honorId == honor.id,
          orElse: () => null,
        );
    return (honor: honor, userHonor: uh);
  }).toList();

  return AsyncValue.data(result);
});

// ── Requirements providers ─────────────────────────────────────────────────

/// Provider para el caso de uso de obtener requisitos de una especialidad
final getHonorRequirementsProvider = Provider<GetHonorRequirements>((ref) {
  return GetHonorRequirements(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de obtener progreso de requisitos del usuario
final getUserHonorProgressProvider = Provider<GetUserHonorProgress>((ref) {
  return GetUserHonorProgress(ref.read(honorsRepositoryProvider));
});

/// Provider para el caso de uso de actualizar progreso de requisitos en batch
final updateRequirementProgressProvider =
    Provider<UpdateRequirementProgress>((ref) {
  return UpdateRequirementProgress(ref.read(honorsRepositoryProvider));
});

/// Provider para los requisitos del catálogo de una especialidad.
/// Keyed by honorId.
final honorRequirementsProvider = FutureProvider.autoDispose
    .family<List<HonorRequirement>, int>((ref, honorId) async {
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());

  final useCase = ref.read(getHonorRequirementsProvider);
  final result = await useCase(GetHonorRequirementsParams(honorId: honorId),
      cancelToken: cancelToken);

  return result.fold(
    (failure) => throw failure,
    (requirements) => requirements,
  );
});

/// Provider para el progreso del usuario en los requisitos de una especialidad.
/// Keyed by honorId.
///
/// autoDispose + keepAlive: sobrevive cambios de pestaña sin re-fetchear, y se
/// limpia correctamente en logout cuando se invalida explícitamente.
final userHonorProgressProvider = FutureProvider.autoDispose
    .family<List<UserHonorRequirementProgress>, int>((ref, honorId) async {
  ref.keepAlive();
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());

  final userId = await ref.watch(
    authNotifierProvider.selectAsync((user) => user?.id),
  );

  if (userId == null) {
    throw Exception(tr('errors.user_not_authenticated'));
  }

  final useCase = ref.read(getUserHonorProgressProvider);
  final result = await useCase(
      GetUserHonorProgressParams(userId: userId, honorId: honorId),
      cancelToken: cancelToken);

  return result.fold(
    (failure) => throw failure,
    (progress) => progress,
  );
});

/// Avance de la tarjeta de una especialidad inscrita, con la misma cuenta que
/// su pantalla de trabajo ([computeHonorSubmissionReadiness]): requisitos de
/// primer nivel, donde «elige 3 de 5» se cumple con 3 y un padre por sus incisos.
/// Contar las filas de progreso sumaba padres e incisos que ya no hacen falta.
final honorProgressStatsProvider =
    Provider.family<({int total, int completed, double percentage}), int>(
        (ref, honorId) {
  const none = (total: 0, completed: 0, percentage: 0.0);
  final requirements = ref
      .watch(honorRequirementsProvider(honorId))
      .maybeWhen(data: (list) => list, orElse: () => null);
  final progress = ref
      .watch(userHonorProgressProvider(honorId))
      .maybeWhen(data: (list) => list, orElse: () => null);
  if (requirements == null || progress == null) return none;

  final readiness = computeHonorSubmissionReadiness(
    requirements: requirements,
    progress: progress,
    // Ni la fecha ni el modo cambian la cuenta de requisitos.
    completedAt: null,
    mode: HonorCompletionMode.inApp,
  );
  return (
    total: readiness.totalCount,
    completed: readiness.doneCount,
    percentage: readiness.fraction,
  );
});

// ── RequirementProgressNotifier ────────────────────────────────────────────

/// Notifier para manejar actualizaciones de progreso de requisitos.
///
/// Keyed por honorId para invalidar el provider de progreso correcto.
class RequirementProgressNotifier
    extends AsyncNotifier<List<UserHonorRequirementProgress>?> {
  RequirementProgressNotifier(this.arg);

  final int arg;

  @override
  Future<List<UserHonorRequirementProgress>?> build() async => null;

  /// Actualiza el progreso de múltiples requisitos en una sola operación.
  /// Invalida [userHonorProgressProvider] en caso de éxito.
  Future<bool> bulkUpdate(List<Map<String, dynamic>> updates) =>
      // Callers only `ref.read` this notifier: keep it alive until the update
      // settles (see keepAliveDuring).
      ref.keepAliveDuring(() async {
        state = const AsyncValue.loading();

        final userId = ref.read(authNotifierProvider).value?.id;
        if (userId == null) {
          state = AsyncValue.error(
              tr('errors.user_not_authenticated'), StackTrace.current);
          return false;
        }

        final result = await ref.read(updateRequirementProgressProvider)(
          UpdateRequirementProgressParams(
            userId: userId,
            honorId: arg,
            updates: updates,
          ),
        );

        return result.fold<bool>(
          (failure) {
            state = AsyncValue.error(failure.message, StackTrace.current);
            return false;
          },
          (updated) {
            state = AsyncValue.data(updated);
            ref.invalidate(userHonorProgressProvider(arg));
            return true;
          },
        );
      });
}

/// Provider para [RequirementProgressNotifier].
/// Es autoDispose.family keyed por honorId.
final requirementProgressNotifierProvider = AsyncNotifierProvider.autoDispose
    .family<RequirementProgressNotifier, List<UserHonorRequirementProgress>?,
        int>(RequirementProgressNotifier.new);

/// ¿Este perfil puede proponer instructor? Ni el tutor que ve el perfil de un
/// menor ni el teléfono vinculado tienen `member:write`.
final canProposeInstructorProvider = Provider.autoDispose<bool>(
  (ref) =>
      ref.watch(routeAccessProvider).canProposeInstructor &&
      ref.watch(actingDependentProvider) == null,
);
