import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../providers/dio_provider.dart';
import '../../../auth/domain/entities/principal_info.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../members/presentation/providers/members_providers.dart';
import '../../data/datasources/units_remote_data_source.dart';
import '../../data/repositories/units_repository_impl.dart';
import '../../domain/entities/member_of_month.dart';
import '../../domain/entities/scoring_category.dart';
import '../../domain/entities/unit.dart';
import '../../domain/entities/unit_member.dart';
import '../../domain/entities/weekly_record.dart';
import '../../domain/repositories/units_repository.dart';
import '../../domain/usecases/add_unit_member.dart';
import '../../domain/usecases/bulk_upsert_weekly_records.dart';
import '../../domain/usecases/create_unit.dart';
import '../../domain/usecases/create_weekly_record.dart';
import '../../domain/usecases/delete_unit.dart';
import '../../domain/usecases/get_club_units.dart';
import '../../domain/usecases/get_member_of_month.dart';
import '../../domain/usecases/get_member_of_month_history.dart';
import '../../domain/usecases/get_scoring_categories.dart';
import '../../domain/usecases/get_unit_detail.dart';
import '../../domain/usecases/get_weekly_records.dart';
import '../../domain/usecases/remove_unit_member.dart';
import '../../domain/usecases/update_unit.dart';
import '../../domain/usecases/update_weekly_record.dart';
import '../../../../core/utils/scoring_week.dart';
import 'unit_member_delta.dart';
import 'package:sacdia_app/core/utils/search_text.dart';

// ── Infrastructure ─────────────────────────────────────────────────────────────

final unitsRemoteDataSourceProvider = Provider<UnitsRemoteDataSource>((ref) {
  return UnitsRemoteDataSourceImpl(
    dio: ref.read(dioProvider),
    baseUrl: ref.read(apiBaseUrlProvider),
  );
});

final unitsRepositoryProvider = Provider<UnitsRepository>((ref) {
  return UnitsRepositoryImpl(
    remoteDataSource: ref.read(unitsRemoteDataSourceProvider),
    networkInfo: ref.read(networkInfoProvider),
  );
});

// ── Use cases ──────────────────────────────────────────────────────────────────

final getClubUnitsUseCaseProvider = Provider<GetClubUnits>((ref) {
  return GetClubUnits(ref.read(unitsRepositoryProvider));
});

final getUnitDetailUseCaseProvider = Provider<GetUnitDetail>((ref) {
  return GetUnitDetail(ref.read(unitsRepositoryProvider));
});

final createUnitUseCaseProvider = Provider<CreateUnit>((ref) {
  return CreateUnit(ref.read(unitsRepositoryProvider));
});

final updateUnitUseCaseProvider = Provider<UpdateUnit>((ref) {
  return UpdateUnit(ref.read(unitsRepositoryProvider));
});

final deleteUnitUseCaseProvider = Provider<DeleteUnit>((ref) {
  return DeleteUnit(ref.read(unitsRepositoryProvider));
});

final addUnitMemberUseCaseProvider = Provider<AddUnitMember>((ref) {
  return AddUnitMember(ref.read(unitsRepositoryProvider));
});

final removeUnitMemberUseCaseProvider = Provider<RemoveUnitMember>((ref) {
  return RemoveUnitMember(ref.read(unitsRepositoryProvider));
});

final getWeeklyRecordsUseCaseProvider = Provider<GetWeeklyRecords>((ref) {
  return GetWeeklyRecords(ref.read(unitsRepositoryProvider));
});

final createWeeklyRecordUseCaseProvider = Provider<CreateWeeklyRecord>((ref) {
  return CreateWeeklyRecord(ref.read(unitsRepositoryProvider));
});

final bulkUpsertWeeklyRecordsUseCaseProvider =
    Provider<BulkUpsertWeeklyRecords>((ref) {
  return BulkUpsertWeeklyRecords(ref.read(unitsRepositoryProvider));
});

final updateWeeklyRecordUseCaseProvider = Provider<UpdateWeeklyRecord>((ref) {
  return UpdateWeeklyRecord(ref.read(unitsRepositoryProvider));
});

final getScoringCategoriesUseCaseProvider =
    Provider<GetScoringCategories>((ref) {
  return GetScoringCategories(ref.read(unitsRepositoryProvider));
});

final getMemberOfMonthUseCaseProvider = Provider<GetMemberOfMonth>((ref) {
  return GetMemberOfMonth(ref.read(unitsRepositoryProvider));
});

final getMemberOfMonthHistoryUseCaseProvider =
    Provider<GetMemberOfMonthHistory>((ref) {
  return GetMemberOfMonthHistory(ref.read(unitsRepositoryProvider));
});

// ── State ──────────────────────────────────────────────────────────────────────

/// Estado inmutable del feature de unidades.
class UnitsState {
  /// Lista de unidades disponibles para el usuario.
  final List<Unit> units;

  /// Unidad actualmente seleccionada (null = ninguna).
  final Unit? selectedUnit;

  /// Personas que reciben puntos en la unidad seleccionada (capitán,
  /// secretario y miembros; sin consejeros). No es la lista de gestión.
  final List<UnitMember> members;

  /// Puntos pendientes de guardar por miembro y categoría.
  ///
  /// Estructura: memberId → { categoryId → points }
  /// Cuando no hay categorías configuradas, se usa un único key 'default'.
  final Map<String, Map<int, int>> pendingScores;

  /// Puntos que el servidor ya tiene para la semana, con la misma estructura.
  final Map<String, Map<int, int>> savedScores;

  /// Si ya se guardó la planilla semanal para la unidad activa.
  final bool isSavedToday;

  /// Categorías de puntuación activas para el campo local del club.
  final List<ScoringCategory> categories;

  /// Miembro del Mes actual de la sección (null = no hay datos).
  final MemberOfMonth? memberOfMonth;

  /// Si se está cargando la lista de unidades o miembros.
  final bool isLoading;

  /// Si se está cargando las categorías de puntuación.
  final bool isLoadingCategories;

  /// Si se está cargando el miembro del mes.
  final bool isLoadingMemberOfMonth;

  /// Si se está guardando la planilla semanal de puntos.
  final bool isSaving;

  /// Mensaje de error (null = sin error).
  final String? errorMessage;

  const UnitsState({
    required this.units,
    this.selectedUnit,
    this.members = const [],
    this.pendingScores = const {},
    this.savedScores = const {},
    this.isSavedToday = false,
    this.categories = const [],
    this.memberOfMonth,
    this.isLoading = false,
    this.isLoadingCategories = false,
    this.isLoadingMemberOfMonth = false,
    this.isSaving = false,
    this.errorMessage,
  });

  /// Whether the captured points differ from what the server already has.
  ///
  /// A missing entry and a 0 mean the same, so an untouched sheet never counts.
  bool get hasUnsavedPoints => {...pendingScores.keys, ...savedScores.keys}.any(
        (memberId) {
          final pending = pendingScores[memberId] ?? const <int, int>{};
          final saved = savedScores[memberId] ?? const <int, int>{};
          return {...pending.keys, ...saved.keys}
              .any((id) => (pending[id] ?? 0) != (saved[id] ?? 0));
        },
      );

  /// Puntos máximos totales posibles (suma de maxPoints de todas las categorías).
  ///
  /// Usado para la barra de progreso del miembro.
  int get totalMaxPoints {
    if (categories.isEmpty) return 100; // fallback legacy
    return categories.fold(0, (sum, c) => sum + c.maxPoints);
  }

  /// Calcula el total de puntos pendientes para un miembro dado.
  int totalPendingForMember(String memberId) {
    final scores = pendingScores[memberId] ?? {};
    return scores.values.fold(0, (sum, p) => sum + p);
  }

  UnitsState copyWith({
    List<Unit>? units,
    Unit? selectedUnit,
    bool clearSelectedUnit = false,
    List<UnitMember>? members,
    Map<String, Map<int, int>>? pendingScores,
    Map<String, Map<int, int>>? savedScores,
    bool? isSavedToday,
    List<ScoringCategory>? categories,
    MemberOfMonth? memberOfMonth,
    bool clearMemberOfMonth = false,
    bool? isLoading,
    bool? isLoadingCategories,
    bool? isLoadingMemberOfMonth,
    bool? isSaving,
    String? errorMessage,
    bool clearError = false,
  }) {
    return UnitsState(
      units: units ?? this.units,
      selectedUnit:
          clearSelectedUnit ? null : (selectedUnit ?? this.selectedUnit),
      members: members ?? this.members,
      pendingScores: pendingScores ?? this.pendingScores,
      savedScores: savedScores ?? this.savedScores,
      isSavedToday: isSavedToday ?? this.isSavedToday,
      categories: categories ?? this.categories,
      memberOfMonth:
          clearMemberOfMonth ? null : (memberOfMonth ?? this.memberOfMonth),
      isLoading: isLoading ?? this.isLoading,
      isLoadingCategories: isLoadingCategories ?? this.isLoadingCategories,
      isLoadingMemberOfMonth:
          isLoadingMemberOfMonth ?? this.isLoadingMemberOfMonth,
      isSaving: isSaving ?? this.isSaving,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

// ── Notifier ───────────────────────────────────────────────────────────────────

/// Gestiona el estado del feature de unidades usando la API real.
class UnitsNotifier extends Notifier<UnitsState> {
  @override
  UnitsState build() {
    // Las unidades son del club activo: al cambiar de club se recarga. El
    // cambio de sección dentro del mismo club no cambia la lista (se filtra
    // en cliente por sección).
    ref.watch(clubContextProvider.select((v) => v.value?.clubId));

    // Cargar las unidades del club en cuanto se construye el notifier.
    // isLoading arranca en true para que la primera pintura sea el indicador
    // de carga y no el estado vacío.
    _loadUnits();
    return const UnitsState(units: [], isLoading: true);
  }

  // ── Carga inicial ────────────────────────────────────────────────────────

  Future<void> _loadUnits() async {
    final cancelToken = CancelToken();
    var disposed = false;
    ref.onDispose(() {
      disposed = true;
      cancelToken.cancel();
    });

    try {
      final ctx = await ref.read(clubContextProvider.future);
      if (disposed) return;
      if (ctx == null) {
        state = state.copyWith(isLoading: false);
        return;
      }

      state = state.copyWith(isLoading: true, clearError: true);

      // Cargar unidades y miembro del mes en paralelo
      final unitsFuture = ref.read(getClubUnitsUseCaseProvider).call(
            GetClubUnitsParams(clubId: ctx.clubId),
            cancelToken: cancelToken,
          );

      final memberOfMonthFuture =
          ref.read(getMemberOfMonthUseCaseProvider).call(
                GetMemberOfMonthParams(
                  clubId: ctx.clubId,
                  sectionId: ctx.sectionId,
                ),
                cancelToken: cancelToken,
              );

      final results = await Future.wait([unitsFuture, memberOfMonthFuture]);
      if (disposed) return;
      final unitsResult = results[0] as dynamic;
      final momResult = results[1] as dynamic;

      // Procesar unidades
      unitsResult.fold(
        (failure) => state = state.copyWith(
          isLoading: false,
          errorMessage: failure.message,
        ),
        (units) {
          state = state.copyWith(
            isLoading: false,
            // The server orders by bytes: "Águilas" came after "Leones".
            units: [...units as List<Unit>]
              ..sort((a, b) => compareSearchText(a.name, b.name)),
          );
        },
      );

      if (disposed) return;

      // Procesar miembro del mes (errores no bloquean la vista)
      momResult.fold(
        (_) {}, // error silencioso — el card simplemente no aparece
        (mom) => state = state.copyWith(
          memberOfMonth: mom as MemberOfMonth?,
        ),
      );
    } on DioException catch (error) {
      if (disposed || CancelToken.isCancel(error)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'units.errors.fetch_club_units'.tr(),
      );
    } catch (_) {
      if (disposed) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'units.errors.fetch_club_units'.tr(),
      );
    }
  }

  /// Refresca la lista de unidades desde la API.
  Future<void> refresh() => _loadUnits();

  // ── Categorías ───────────────────────────────────────────────────────────

  /// Carga las categorías de puntuación para el campo local del club.
  ///
  /// El resultado se cachea en el estado. Pasá [forceRefresh] en true para
  /// ignorar el cache y volver a consultar la API.
  Future<void> loadCategories(int localFieldId,
      {bool forceRefresh = false}) async {
    if (state.categories.isNotEmpty && !forceRefresh) return; // ya cargadas

    state = state.copyWith(isLoadingCategories: true);

    final result = await ref
        .read(getScoringCategoriesUseCaseProvider)
        .call(GetScoringCategoriesParams(localFieldId: localFieldId));

    result.fold(
      (failure) => state = state.copyWith(
        isLoadingCategories: false,
        errorMessage: failure.message,
      ),
      (categories) {
        // Inicializar pendingScores con 0 para cada miembro y categoría
        final updatedScores = _buildInitialScores(state.members, categories);
        state = state.copyWith(
          isLoadingCategories: false,
          categories: categories,
          pendingScores: updatedScores,
        );
      },
    );
  }

  Future<void> _loadCurrentWeekScores(Unit unit) async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return;

    final period = getScoringWeekPeriod();
    final week = period.week;
    final year = period.year;

    final result = await ref.read(getWeeklyRecordsUseCaseProvider).call(
          GetWeeklyRecordsParams(clubId: ctx.clubId, unitId: unit.id),
        );

    result.fold(
      (_) {},
      (records) {
        final currentRecords = records
            .where((record) => record.week == week && record.year == year)
            .toList();
        final scores = _buildScoresFromCurrentWeekRecords(
          state.members,
          state.categories,
          currentRecords,
        );
        state = state.copyWith(
          pendingScores: scores,
          savedScores: scores,
          isSavedToday: false,
        );
      },
    );
  }

  // ── Miembro del Mes ──────────────────────────────────────────────────────

  /// Recarga el miembro del mes para la sección actual.
  Future<void> loadMemberOfMonth(int clubId, int sectionId) async {
    state = state.copyWith(isLoadingMemberOfMonth: true);

    final result = await ref
        .read(getMemberOfMonthUseCaseProvider)
        .call(GetMemberOfMonthParams(clubId: clubId, sectionId: sectionId));

    result.fold(
      (_) => state = state.copyWith(
        isLoadingMemberOfMonth: false,
        clearMemberOfMonth: true,
      ),
      (mom) => state = state.copyWith(
        isLoadingMemberOfMonth: false,
        memberOfMonth: mom,
      ),
    );
  }

  // ── Selección de unidad ──────────────────────────────────────────────────

  /// Selecciona una unidad y carga sus miembros desde la API.
  Future<void> selectUnit(Unit unit) async {
    state = state.copyWith(
      selectedUnit: unit,
      members: unit.scoringMembers,
      pendingScores: _buildInitialScores(unit.scoringMembers, state.categories),
      savedScores: const {},
      isSavedToday: false,
      clearError: true,
    );

    var localFieldId = unit.localFieldId;

    if (!unit.hasServerScoringMembers || unit.members.isEmpty) {
      await _loadUnitDetail(unit);
      localFieldId = state.selectedUnit?.localFieldId ?? localFieldId;
    }

    if (localFieldId != null) {
      await loadCategories(localFieldId);
    }

    final selected = state.selectedUnit;
    if (selected != null) {
      await _loadCurrentWeekScores(selected);
    }
  }

  Future<void> _loadUnitDetail(Unit unit) async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return;

    state = state.copyWith(isLoading: true, clearError: true);

    final result = await ref
        .read(getUnitDetailUseCaseProvider)
        .call(GetUnitDetailParams(clubId: ctx.clubId, unitId: unit.id));

    result.fold(
      (failure) => state = state.copyWith(
        isLoading: false,
        errorMessage: failure.message,
      ),
      (detail) {
        state = state.copyWith(
          isLoading: false,
          selectedUnit: detail,
          members: detail.scoringMembers,
          pendingScores:
              _buildInitialScores(detail.scoringMembers, state.categories),
          isSavedToday: false,
        );
      },
    );
  }

  // ── Puntos por categoría ─────────────────────────────────────────────────

  /// Ajusta los puntos de un miembro en una categoría específica.
  ///
  /// El valor resultante se clampea entre 0 y [category.maxPoints].
  /// Si la planilla semanal ya fue guardada, no hace nada.
  void adjustCategoryPoints(String memberId, int categoryId, int delta) {
    if (state.isSavedToday) return;

    final memberScores = Map<int, int>.from(
      state.pendingScores[memberId] ?? {},
    );
    final current = memberScores[categoryId] ?? 0;

    // Buscar el maxPoints de la categoría
    final category = state.categories.firstWhere(
      (c) => c.scoringCategoryId == categoryId,
      orElse: () => ScoringCategory(
        scoringCategoryId: categoryId,
        name: '',
        maxPoints: 100,
        originLevel: 'LOCAL_FIELD',
        originId: 0,
      ),
    );

    final updated = category.isBooleanFull
        ? (delta > 0 ? category.maxPoints : 0)
        : category.normalizePoints(current + delta);
    memberScores[categoryId] = updated;

    final newScores = Map<String, Map<int, int>>.from(state.pendingScores);
    newScores[memberId] = memberScores;

    state = state.copyWith(pendingScores: newScores);
  }

  /// Establece el puntaje directo para un miembro en una categoría.
  void setCategoryPoints(String memberId, int categoryId, int value) {
    if (state.isSavedToday) return;

    final category = state.categories.firstWhere(
      (c) => c.scoringCategoryId == categoryId,
      orElse: () => ScoringCategory(
        scoringCategoryId: categoryId,
        name: '',
        maxPoints: 100,
        originLevel: 'LOCAL_FIELD',
        originId: 0,
      ),
    );

    final clamped = category.normalizePoints(value);
    final memberScores = Map<int, int>.from(
      state.pendingScores[memberId] ?? {},
    );
    memberScores[categoryId] = clamped;

    final newScores = Map<String, Map<int, int>>.from(state.pendingScores);
    newScores[memberId] = memberScores;

    state = state.copyWith(pendingScores: newScores);
  }

  /// Asigna el máximo de cada categoría al miembro indicado.
  void setAllCategoryPointsForMember(String memberId) {
    if (state.isSavedToday) return;
    if (state.categories.isEmpty) return;

    final newScores = Map<String, Map<int, int>>.from(state.pendingScores);
    newScores[memberId] = {
      for (final category in state.categories)
        category.scoringCategoryId: category.maxPoints,
    };

    state = state.copyWith(pendingScores: newScores);
  }

  /// Limpia todos los puntajes del miembro indicado.
  void clearCategoryPointsForMember(String memberId) {
    if (state.isSavedToday) return;

    final newScores = Map<String, Map<int, int>>.from(state.pendingScores);
    newScores[memberId] = state.categories.isEmpty
        ? {0: 0}
        : {
            for (final category in state.categories)
              category.scoringCategoryId: 0,
          };

    state = state.copyWith(pendingScores: newScores);
  }

  /// Asigna un valor a una categoría para todos los miembros.
  void setCategoryPointsForAllMembers(int categoryId, int value) {
    if (state.isSavedToday) return;

    final category = state.categories.firstWhere(
      (c) => c.scoringCategoryId == categoryId,
      orElse: () => ScoringCategory(
        scoringCategoryId: categoryId,
        name: '',
        maxPoints: 100,
        originLevel: 'LOCAL_FIELD',
        originId: 0,
      ),
    );

    final normalized = category.normalizePoints(value);
    final newScores = <String, Map<int, int>>{};

    for (final member in state.members) {
      final memberScores = Map<int, int>.from(
        state.pendingScores[member.id] ?? {},
      );
      memberScores[categoryId] = normalized;
      newScores[member.id] = memberScores;
    }

    state = state.copyWith(pendingScores: newScores);
  }

  // ── Guardar planilla semanal ─────────────────────────────────────────────

  /// Intenta guardar la planilla semanal de puntos vía API.
  ///
  /// Retorna [true] si se guardó exitosamente.
  /// Retorna [false] si la validación falla o hay un error de red.
  ///
  /// Regla atómica: todos los registros de la unidad se guardan en una sola
  /// transacción backend. Si uno falla, no se persiste ninguno.
  Future<bool> saveSession() async {
    final pendingScores = state.pendingScores;

    if (pendingScores.isEmpty) return false;

    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return false;

    final unit = state.selectedUnit;
    if (unit == null) return false;

    state = state.copyWith(isSaving: true, clearError: true);

    final period = getScoringWeekPeriod();
    final week = period.week;
    final year = period.year;

    final records = pendingScores.entries.map((entry) {
      final memberCategoryScores = entry.value;
      final scores = memberCategoryScores.entries
          .where((e) => e.key > 0)
          .map((e) => {'category_id': e.key, 'points': e.value})
          .toList();
      return BulkWeeklyRecordEntry(
        userId: entry.key,
        attendance: 0,
        punctuality: 0,
        scores: scores,
      );
    }).toList();

    final result = await ref.read(bulkUpsertWeeklyRecordsUseCaseProvider).call(
          BulkUpsertWeeklyRecordsParams(
            clubId: ctx.clubId,
            unitId: unit.id,
            week: week,
            year: year,
            records: records,
          ),
        );

    return result.fold(
      (failure) {
        state = state.copyWith(
          isSaving: false,
          errorMessage: failure.message,
        );
        return false;
      },
      (_) {
        state = state.copyWith(
          isSaving: false,
          isSavedToday: false,
          savedScores: pendingScores,
        );
        return true;
      },
    );
  }

  /// Reinicia los puntos pendientes a 0 para todos los miembros y categorías.
  /// También resetea el flag de guardado.
  void resetSession() {
    final resetScores = _buildInitialScores(state.members, state.categories);
    state = state.copyWith(
      pendingScores: resetScores,
      isSavedToday: false,
    );
  }

  // ── CRUD de unidades ─────────────────────────────────────────────────────

  /// Crea una nueva unidad en el club.
  ///
  /// Si [memberUserIds] no está vacío, agrega cada miembro a la unidad recién
  /// creada antes de refrescar la lista.
  /// Retorna [true] si la operación fue exitosa, [false] en caso contrario.
  Future<bool> createUnit({
    required String name,
    required String captainId,
    required String secretaryId,
    required String advisorId,
    String? substituteAdvisorId,
    required int clubTypeId,
    int? clubSectionId,
    List<String> memberUserIds = const [],
  }) async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return false;

    state = state.copyWith(isLoading: true, clearError: true);

    final result =
        await ref.read(createUnitUseCaseProvider).call(CreateUnitParams(
              clubId: ctx.clubId,
              name: name,
              captainId: captainId,
              secretaryId: secretaryId,
              advisorId: advisorId,
              substituteAdvisorId: substituteAdvisorId,
              clubTypeId: clubTypeId,
              clubSectionId: clubSectionId,
            ));

    bool success = false;

    await result.fold(
      (failure) async {
        state = state.copyWith(
          isLoading: false,
          errorMessage: failure.message,
        );
      },
      (unit) async {
        if (memberUserIds.isNotEmpty) {
          final addMember = ref.read(addUnitMemberUseCaseProvider);
          for (final userId in memberUserIds) {
            await addMember.call(AddUnitMemberParams(
              clubId: ctx.clubId,
              unitId: unit.id,
              userId: userId,
            ));
          }
        }
        success = true;
      },
    );

    if (success) {
      await refresh();
    } else {
      state = state.copyWith(isLoading: false);
    }

    return success;
  }

  /// Actualiza los datos de una unidad existente.
  ///
  /// Solo los campos no nulos son enviados al backend.
  /// Retorna [true] si la operación fue exitosa, [false] en caso contrario.
  Future<bool> updateUnit({
    required int unitId,
    String? name,
    String? captainId,
    String? secretaryId,
    String? advisorId,
    String? substituteAdvisorId,
    int? clubTypeId,
    int? clubSectionId,
    List<String>? memberUserIds,
  }) async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return false;

    state = state.copyWith(isLoading: true, clearError: true);

    final result =
        await ref.read(updateUnitUseCaseProvider).call(UpdateUnitParams(
              clubId: ctx.clubId,
              unitId: unitId,
              name: name,
              captainId: captainId,
              secretaryId: secretaryId,
              advisorId: advisorId,
              substituteAdvisorId: substituteAdvisorId,
              clubTypeId: clubTypeId,
              clubSectionId: clubSectionId,
            ));

    bool success = false;

    await result.fold<Future<void>>(
      (failure) async {
        state = state.copyWith(
          isLoading: false,
          errorMessage: failure.message,
        );
      },
      (_) async {
        if (memberUserIds != null) {
          success = await _reconcileUnitMembers(
            ctx.clubId,
            unitId,
            memberUserIds,
          );
        } else {
          success = true;
        }
      },
    );

    if (success) {
      await refresh();
    }

    return success;
  }

  Future<bool> _reconcileUnitMembers(
    int clubId,
    int unitId,
    List<String> desiredUserIds,
  ) async {
    final currentUnit = selectUnitForMemberDelta(
      units: state.units,
      selectedUnit: state.selectedUnit,
      unitId: unitId,
    );

    final delta = computeUnitMemberDelta(
      currentMembers: currentUnit?.members ?? const [],
      desiredUserIds: desiredUserIds,
    );

    if (delta.isEmpty) return true;

    var ok = true;
    final addMember = ref.read(addUnitMemberUseCaseProvider);
    final removeMember = ref.read(removeUnitMemberUseCaseProvider);

    for (final userId in delta.userIdsToAdd) {
      final result = await addMember.call(AddUnitMemberParams(
        clubId: clubId,
        unitId: unitId,
        userId: userId,
      ));
      result.fold((failure) {
        ok = false;
        state = state.copyWith(errorMessage: failure.message);
      }, (_) {});
    }

    for (final member in delta.membersToRemove) {
      final memberId = member.unitMemberId;
      if (memberId == null) {
        ok = false;
        state = state.copyWith(
          errorMessage: 'units.errors.remove_member'.tr(),
        );
        continue;
      }
      final result = await removeMember.call(RemoveUnitMemberParams(
        clubId: clubId,
        unitId: unitId,
        memberId: memberId,
      ));
      result.fold((failure) {
        ok = false;
        state = state.copyWith(errorMessage: failure.message);
      }, (_) {});
    }

    return ok;
  }

  /// Elimina (soft-delete) una unidad del club.
  ///
  /// Retorna [true] si la operación fue exitosa, [false] en caso contrario.
  Future<bool> deleteUnit({required int unitId}) async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return false;

    state = state.copyWith(isLoading: true, clearError: true);

    final result = await ref
        .read(deleteUnitUseCaseProvider)
        .call(DeleteUnitParams(clubId: ctx.clubId, unitId: unitId));

    bool success = false;

    result.fold(
      (failure) => state = state.copyWith(
        isLoading: false,
        errorMessage: failure.message,
      ),
      (_) => success = true,
    );

    if (success) {
      await refresh();
    }

    return success;
  }

  // ── Gestión de miembros de unidad ─────────────────────────────────────────

  /// Agrega un miembro a una unidad y refresca la lista.
  ///
  /// Retorna [true] si la operación fue exitosa, [false] en caso contrario.
  Future<bool> addMemberToUnit({
    required int unitId,
    required String userId,
  }) async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return false;

    state = state.copyWith(isLoading: true, clearError: true);

    final result =
        await ref.read(addUnitMemberUseCaseProvider).call(AddUnitMemberParams(
              clubId: ctx.clubId,
              unitId: unitId,
              userId: userId,
            ));

    bool success = false;

    result.fold(
      (failure) => state = state.copyWith(
        isLoading: false,
        errorMessage: failure.message,
      ),
      (_) => success = true,
    );

    if (success) {
      await refresh();
    }

    return success;
  }

  /// Remueve un miembro de una unidad y refresca la lista.
  ///
  /// Retorna [true] si la operación fue exitosa, [false] en caso contrario.
  Future<bool> removeMemberFromUnit({
    required int unitId,
    required int memberId,
  }) async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return false;

    state = state.copyWith(isLoading: true, clearError: true);

    final result = await ref
        .read(removeUnitMemberUseCaseProvider)
        .call(RemoveUnitMemberParams(
          clubId: ctx.clubId,
          unitId: unitId,
          memberId: memberId,
        ));

    bool success = false;

    result.fold(
      (failure) => state = state.copyWith(
        isLoading: false,
        errorMessage: failure.message,
      ),
      (_) => success = true,
    );

    if (success) {
      await refresh();
    }

    return success;
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Construye el mapa de puntos pendientes inicializado en 0.
  ///
  /// Si no hay categorías aún, usa un único key 0 como placeholder.
  Map<String, Map<int, int>> _buildInitialScores(
    List<UnitMember> members,
    List<ScoringCategory> categories,
  ) {
    if (categories.isEmpty) {
      return {
        for (final m in members) m.id: {0: 0}
      };
    }
    return {
      for (final m in members)
        m.id: {
          for (final c in categories) c.scoringCategoryId: 0,
        },
    };
  }

  Map<String, Map<int, int>> _buildScoresFromCurrentWeekRecords(
    List<UnitMember> members,
    List<ScoringCategory> categories,
    List<WeeklyRecord> currentRecords,
  ) {
    final initial = _buildInitialScores(members, categories);

    for (final record in currentRecords) {
      final scores = Map<int, int>.from(initial[record.userId] ?? {});

      for (final score in record.scores) {
        scores[score.categoryId] = score.points;
      }

      initial[record.userId] = scores;
    }

    return initial;
  }
}

// ── Provider ───────────────────────────────────────────────────────────────────

/// Provider principal para el feature de unidades.
final unitsNotifierProvider = NotifierProvider<UnitsNotifier, UnitsState>(
  UnitsNotifier.new,
);

// ── Liderazgo de unidad ────────────────────────────────────────────────────────

/// ¿El usuario actual dirige (capitán, secretario, consejero o suplente) al
/// menos una unidad de la sección activa?
///
/// Deriva de [unitsNotifierProvider] (`GET /clubs/:clubId/units`, que ya trae
/// solo unidades activas); no hace otra petición. Falla cerrado: es `false`
/// mientras carga (usuario, contexto de club o unidades), si la carga falló
/// (lista vacía), al actuar por un menor y en los modos que no usan el
/// inicio de miembro (adolescente pendiente, cuenta restringida, dispositivo).
/// Es un derivado (sin estado propio), por eso no va en el registro de perfil.
final leadsUnitInActiveSectionProvider = Provider<bool>((ref) {
  final identity = ref.watch(
    authNotifierProvider.select((auth) {
      final user = auth.value;
      final eligible = user != null &&
          !auth.isLoading &&
          user.actingFor == null &&
          // Adultos y adolescentes con tutor verificado (el backend les abre
          // el registro semanal con `member:write`). El adolescente pendiente
          // no tiene datos de club.
          (user.mode == AccountMode.adult ||
              user.mode == AccountMode.teenSupervised);
      return (userId: eligible ? user.id : null);
    }),
  );
  final userId = identity.userId;
  if (userId == null) return false;

  final sectionId = ref.watch(
    clubContextProvider.select((ctx) => ctx.value?.sectionId),
  );
  if (sectionId == null) return false;

  final units = ref.watch(
    unitsNotifierProvider
        .select((state) => state.isLoading ? null : state.units),
  );
  if (units == null) return false;

  return units.any(
    (unit) => unit.clubSectionId == sectionId && unit.isLedBy(userId),
  );
});

// ── Member of Month History Provider ──────────────────────────────────────────

/// Estado para el historial paginado del Miembro del Mes.
class MemberOfMonthHistoryState {
  final List<MemberOfMonth> items;
  final int currentPage;
  final int totalItems;
  final bool isLoading;
  final bool hasMore;
  final String? errorMessage;

  const MemberOfMonthHistoryState({
    this.items = const [],
    this.currentPage = 0,
    this.totalItems = 0,
    this.isLoading = false,
    this.hasMore = true,
    this.errorMessage,
  });

  MemberOfMonthHistoryState copyWith({
    List<MemberOfMonth>? items,
    int? currentPage,
    int? totalItems,
    bool? isLoading,
    bool? hasMore,
    String? errorMessage,
    bool clearError = false,
  }) {
    return MemberOfMonthHistoryState(
      items: items ?? this.items,
      currentPage: currentPage ?? this.currentPage,
      totalItems: totalItems ?? this.totalItems,
      isLoading: isLoading ?? this.isLoading,
      hasMore: hasMore ?? this.hasMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Parámetros para el historial del Miembro del Mes.
class MemberOfMonthHistoryParams {
  final int clubId;
  final int sectionId;

  const MemberOfMonthHistoryParams({
    required this.clubId,
    required this.sectionId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MemberOfMonthHistoryParams &&
          other.clubId == clubId &&
          other.sectionId == sectionId;

  @override
  int get hashCode => Object.hash(clubId, sectionId);
}

/// Notifier para el historial paginado del Miembro del Mes.
class MemberOfMonthHistoryNotifier extends Notifier<MemberOfMonthHistoryState> {
  MemberOfMonthHistoryNotifier(this.arg);

  final MemberOfMonthHistoryParams arg;

  static const _pageSize = 12;

  @override
  MemberOfMonthHistoryState build() {
    // Cargar la primera página al construir
    Future.microtask(() => fetchNextPage());
    return const MemberOfMonthHistoryState();
  }

  Future<void> fetchNextPage() async {
    if (state.isLoading || !state.hasMore) return;

    final cancelToken = CancelToken();
    ref.onDispose(() => cancelToken.cancel());

    state = state.copyWith(isLoading: true, clearError: true);

    final nextPage = state.currentPage + 1;

    final result = await ref.read(getMemberOfMonthHistoryUseCaseProvider).call(
        GetMemberOfMonthHistoryParams(
          clubId: arg.clubId,
          sectionId: arg.sectionId,
          page: nextPage,
          limit: _pageSize,
        ),
        cancelToken: cancelToken);

    result.fold(
      (failure) => state = state.copyWith(
        isLoading: false,
        errorMessage: failure.message,
      ),
      (response) {
        final totalLoaded = state.items.length + response.data.length;

        state = state.copyWith(
          items: [...state.items, ...response.data],
          currentPage: nextPage,
          totalItems: response.total,
          isLoading: false,
          hasMore: totalLoaded < response.total,
        );
      },
    );
  }
}

/// Provider para el historial del Miembro del Mes.
///
/// Se parametriza con [MemberOfMonthHistoryParams] para soportar múltiples secciones.
final memberOfMonthHistoryProvider = NotifierProvider.autoDispose.family<
    MemberOfMonthHistoryNotifier,
    MemberOfMonthHistoryState,
    MemberOfMonthHistoryParams>(
  MemberOfMonthHistoryNotifier.new,
);
