import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:sacdia_app/core/providers/keep_alive_during.dart';

import '../../../../core/consent/consent_evidence.dart';
import '../../../../core/errors/failures.dart';
import '../../../../providers/dio_provider.dart';
import '../../../auth/domain/entities/authorization_snapshot.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../classes/data/datasources/classes_remote_data_source.dart';
import '../../../classes/domain/entities/progressive_class.dart';
import '../../../honors/data/datasources/honors_remote_data_source.dart';
import '../../../honors/domain/entities/user_honor.dart';
import '../../../post_registration/data/datasources/personal_info_remote_data_source.dart';
import '../../../post_registration/data/models/allergy_model.dart';
import '../../../post_registration/data/models/disease_model.dart';
import '../../../post_registration/data/models/emergency_contact_model.dart';
import '../../../post_registration/data/models/medicine_model.dart';
import '../../data/datasources/members_remote_data_source.dart';
import '../../data/repositories/members_repository_impl.dart';
import '../../domain/entities/annual_continuation.dart';
import '../../domain/entities/assignable_role.dart';
import '../../domain/entities/club_member.dart';
import '../../domain/entities/join_request.dart';
import '../../domain/repositories/members_repository.dart';
import '../../domain/usecases/assign_club_role.dart';
import '../../domain/usecases/create_minor.dart';
import '../../domain/usecases/get_club_members.dart';
import '../../domain/usecases/get_consent_evidence.dart';
import '../../domain/usecases/get_join_requests.dart';
import '../../domain/usecases/issue_claim_code.dart';
import '../../domain/usecases/upload_consent_evidence.dart';
import '../../domain/usecases/return_consent.dart';
import '../../domain/usecases/verify_consent.dart';
import 'package:sacdia_app/core/utils/search_text.dart';

// ── Infrastructure providers ──────────────────────────────────────────────────

/// Provider de la fuente de datos remota de miembros
final membersRemoteDataSourceProvider =
    Provider<MembersRemoteDataSource>((ref) {
  final dio = ref.read(dioProvider);
  final baseUrl = ref.read(apiBaseUrlProvider);
  return MembersRemoteDataSourceImpl(dio: dio, baseUrl: baseUrl);
});

/// Provider del repositorio de miembros
final membersRepositoryProvider = Provider<MembersRepository>((ref) {
  final networkInfo = ref.read(networkInfoProvider);
  final remoteDataSource = ref.read(membersRemoteDataSourceProvider);
  return MembersRepositoryImpl(
    remoteDataSource: remoteDataSource,
    networkInfo: networkInfo,
  );
});

// ── Use case providers ────────────────────────────────────────────────────────

final getClubMembersUseCaseProvider = Provider<GetClubMembers>((ref) {
  return GetClubMembers(ref.read(membersRepositoryProvider));
});

final getJoinRequestsUseCaseProvider = Provider<GetJoinRequests>((ref) {
  return GetJoinRequests(ref.read(membersRepositoryProvider));
});

final assignClubRoleUseCaseProvider = Provider<AssignClubRole>((ref) {
  return AssignClubRole(ref.read(membersRepositoryProvider));
});

final uploadConsentEvidenceUseCaseProvider =
    Provider<UploadConsentEvidence>((ref) {
  return UploadConsentEvidence(ref.read(membersRepositoryProvider));
});

final getConsentEvidenceUseCaseProvider = Provider<GetConsentEvidence>((ref) {
  return GetConsentEvidence(ref.read(membersRepositoryProvider));
});

final verifyConsentUseCaseProvider = Provider<VerifyConsent>((ref) {
  return VerifyConsent(ref.read(membersRepositoryProvider));
});

final returnConsentUseCaseProvider = Provider<ReturnConsent>((ref) {
  return ReturnConsent(ref.read(membersRepositoryProvider));
});

final createMinorUseCaseProvider = Provider<CreateMinor>((ref) {
  return CreateMinor(ref.read(membersRepositoryProvider));
});

final issueClaimCodeUseCaseProvider = Provider<IssueClaimCode>((ref) {
  return IssueClaimCode(ref.read(membersRepositoryProvider));
});

/// Ids (`user_id`) de los menores que ESTE usuario registró en esta sesión.
///
/// Sirve para avisar de antemano que otra persona debe verificar el
/// consentimiento (cuatro ojos, FP3-62). Es solo una ayuda de interfaz: el
/// servidor es la autoridad y responde 403
/// `GUARDIANSHIP_CUSTODIAN_SELF_VERIFY` si el usuario es el creador, aunque la
/// app no lo recuerde. Vive en memoria y se purga al cambiar de perfil.
final createdMinorUserIdsProvider =
    StateProvider<Set<String>>((ref) => const <String>{});

/// Ids (`user_id`) de los menores cuya ficha subió este usuario desde la
/// pantalla de verificación en esta sesión. Mismo criterio que
/// [createdMinorUserIdsProvider].
final uploadedFormMinorUserIdsProvider =
    StateProvider<Set<String>>((ref) => const <String>{});

/// Ficha firmada vigente de una solicitud de menor, con URL firmada.
///
/// `autoDispose`: la URL caduca a los 15 min y no debe sobrevivir a la pantalla
/// ni a un cambio de perfil. Falla con el [Failure] original (para distinguir
/// `GUARDIANSHIP_EVIDENCE_NOT_FOUND` de `GUARDIANSHIP_EVIDENCE_UNAVAILABLE`).
final joinRequestConsentEvidenceProvider = FutureProvider.autoDispose
    .family<ConsentEvidenceAccess, String>((ref, assignmentId) async {
  final result = await ref.read(getConsentEvidenceUseCaseProvider)(
    assignmentId,
  );
  return result.fold((failure) => throw failure, (access) => access);
});

// ── Context providers — club/section values ──────────────────────────────────

/// Estado del contexto del club activo (clubId, sectionId, roleName, clubTypeName)
class ClubContext {
  final int clubId;
  final int sectionId;
  final int? clubTypeId;

  /// Role name of the active assignment (e.g. 'director', 'counselor').
  /// Null when not available from the authorization grant.
  final String? roleName;

  /// Human-readable club type name (e.g. 'Conquistadores', 'Aventureros').
  /// Populated from the active authorization grant's club_type_name field.
  final String? clubTypeName;

  const ClubContext({
    required this.clubId,
    required this.sectionId,
    this.clubTypeId,
    this.roleName,
    this.clubTypeName,
  });

  // «¿Es director?» o «¿es de la directiva?» no se deducen de [roleName]:
  // se preguntan al servidor con `hasCapability(user, 'club.active_director')`
  // o `hasCapability(user, 'investiture.board')` (authorization_utils.dart).
}

/// Provider del contexto del club activo.
/// Fuente oficial: `authorization.activeGrant` del UserEntity.
///
/// Usa [selectAsync] para que este provider solo se reconstruya cuando el
/// [activeGrant] cambia efectivamente, evitando re-fetches innecesarios por
/// cambios en otras partes del [UserEntity] (e.g. avatar, nombre).
///
/// Con la sesión ya cargada el contexto se resuelve en el mismo build, sin
/// esperar. En Riverpod 3 todo rebuild (cambio de concesión, purga del perfil
/// con `invalidate`) arranca en `AsyncLoading` con el valor ANTERIOR en
/// `.value`; si el build esperara a [selectAsync], una pantalla de la sesión
/// siguiente leería el club de la anterior en su primer frame (y pediría sus
/// datos: 403).
final clubContextProvider = FutureProvider<ClubContext?>((ref) {
  final grant = ref.watch(authNotifierProvider.selectAsync(_activeGrantOf));
  final auth = ref.read(authNotifierProvider);
  if (!auth.isLoading && !auth.hasError && auth.hasValue) {
    grant.ignore();
    return _clubContextFrom(_activeGrantOf(auth.value));
  }
  return grant.then(_clubContextFrom);
});

AuthorizationGrant? _activeGrantOf(UserEntity? user) =>
    user?.authorization?.activeGrant;

ClubContext? _clubContextFrom(AuthorizationGrant? activeGrant) {
  if (activeGrant == null ||
      activeGrant.clubId == null ||
      activeGrant.sectionId == null) {
    return null;
  }

  return ClubContext(
    clubId: activeGrant.clubId!,
    sectionId: activeGrant.sectionId!,
    clubTypeId: activeGrant.clubTypeId,
    roleName: activeGrant.roleName,
    clubTypeName: activeGrant.clubTypeName,
  );
}

// ── Members state ─────────────────────────────────────────────────────────────

/// Filtros de búsqueda para miembros
class MemberFilters {
  final String searchQuery;
  final String? classFilter;
  final String? roleFilter;
  final bool? enrolledFilter;

  const MemberFilters({
    this.searchQuery = '',
    this.classFilter,
    this.roleFilter,
    this.enrolledFilter,
  });

  MemberFilters copyWith({
    String? searchQuery,
    String? classFilter,
    bool clearClass = false,
    String? roleFilter,
    bool clearRole = false,
    bool? enrolledFilter,
    bool clearEnrolled = false,
  }) {
    return MemberFilters(
      searchQuery: searchQuery ?? this.searchQuery,
      classFilter: clearClass ? null : (classFilter ?? this.classFilter),
      roleFilter: clearRole ? null : (roleFilter ?? this.roleFilter),
      enrolledFilter:
          clearEnrolled ? null : (enrolledFilter ?? this.enrolledFilter),
    );
  }

  bool get hasActiveFilters =>
      searchQuery.isNotEmpty ||
      classFilter != null ||
      roleFilter != null ||
      enrolledFilter != null;

  /// Filtra la lista de miembros según los criterios activos
  List<ClubMember> applyTo(List<ClubMember> members) {
    return members.where((m) {
      // Búsqueda por nombre
      if (searchQuery.isNotEmpty) {
        if (!matchesSearch(m.fullName, searchQuery)) return false;
      }
      // Filtro por clase
      if (classFilter != null && classFilter!.isNotEmpty) {
        final memberClass = (m.currentClass ?? '').toLowerCase();
        if (!memberClass.contains(classFilter!.toLowerCase())) return false;
      }
      // Filtro por rol
      if (roleFilter != null && roleFilter!.isNotEmpty) {
        final wanted = roleFilter!.toLowerCase();
        if (!m.roleNames.any((r) => r.toLowerCase().contains(wanted))) {
          return false;
        }
      }
      // Filtro por estado de inscripción
      if (enrolledFilter != null) {
        if (m.isEnrolled != enrolledFilter) return false;
      }
      return true;
    }).toList();
  }
}

/// Provider para los filtros de miembros (estado mutable)
final memberFiltersProvider =
    StateProvider.autoDispose<MemberFilters>((ref) => const MemberFilters());

/// Provider para los filtros de solicitudes de ingreso
class JoinRequestFilters {
  final String searchQuery;
  final JoinRequestStatus? statusFilter;

  const JoinRequestFilters({
    this.searchQuery = '',
    this.statusFilter,
  });

  JoinRequestFilters copyWith({
    String? searchQuery,
    JoinRequestStatus? statusFilter,
    bool clearStatus = false,
  }) {
    return JoinRequestFilters(
      searchQuery: searchQuery ?? this.searchQuery,
      statusFilter: clearStatus ? null : (statusFilter ?? this.statusFilter),
    );
  }

  List<JoinRequest> applyTo(List<JoinRequest> requests) {
    return requests.where((r) {
      if (searchQuery.isNotEmpty) {
        if (!matchesSearch(r.fullName, searchQuery)) return false;
      }
      if (statusFilter != null && r.status != statusFilter) return false;
      return true;
    }).toList();
  }
}

final joinRequestFiltersProvider =
    StateProvider.autoDispose<JoinRequestFilters>(
        (ref) => const JoinRequestFilters());

/// 403 de las rutas de revisión cuando la sección queda fuera del alcance de un
/// coordinador (sus `coordinator_assignments`).
const String clubScopeRequiredCode = 'GUARD_CLUB_SCOPE_REQUIRED';

// ── Members data ──────────────────────────────────────────────────────────────

/// Datos del notifier de miembros (sin estado de loading/error — lo maneja AsyncValue)
class MembersData {
  final List<ClubMember> members;
  final List<JoinRequest> joinRequests;

  /// El servidor respondió 403 `GUARD_CLUB_SCOPE_REQUIRED` al pedir las
  /// solicitudes: esta sección no está dentro del alcance de quien consulta (un
  /// coordinador cuyo `consent:verify` no cubre la sección). No es "sin
  /// solicitudes": la lista no se pudo ver.
  final bool requestsScopeDenied;

  const MembersData({
    this.members = const [],
    this.joinRequests = const [],
    this.requestsScopeDenied = false,
  });

  /// Número de solicitudes pendientes
  int get pendingRequestsCount =>
      joinRequests.where((r) => r.status == JoinRequestStatus.pending).length;
}

// ── Members notifier ──────────────────────────────────────────────────────────

/// Notifier principal para el módulo de miembros.
/// Usa AsyncNotifier con autoDispose para que el estado de loading/error sea manejado
/// automáticamente por AsyncValue, eliminando los campos manuales isLoading/error,
/// y para liberar memoria cuando el árbol de widgets que lo consume se desmonta.
class MembersNotifier extends AsyncNotifier<MembersData> {
  @override
  Future<MembersData> build() async {
    final cancelToken = CancelToken();
    ref.onDispose(() => cancelToken.cancel());

    // ref.watch sobre clubContextProvider dispara rebuild automático
    // cuando el contexto del club cambia (login, cambio de club, etc.)
    final ctx = await ref.watch(clubContextProvider.future);
    if (ctx == null) return const MembersData();

    final membersResult = await ref.read(getClubMembersUseCaseProvider)(
      GetClubMembersParams(
        clubId: ctx.clubId,
        sectionId: ctx.sectionId,
      ),
      cancelToken: cancelToken,
    );

    // La lista de miembros es obligatoria: si falla (403, red...) el fallo sale
    // como AsyncError y la vista decide (acceso restringido o reintento). Nunca
    // se convierte en «Sin miembros».
    final members = membersResult.fold<List<ClubMember>>(
      (failure) => throw failure,
      (m) => m,
    );

    final requestsResult = await ref.read(getJoinRequestsUseCaseProvider)(
      GetJoinRequestsParams(
        clubId: ctx.clubId,
        sectionId: ctx.sectionId,
      ),
      cancelToken: cancelToken,
    );

    return MembersData(
      members: mergeMembersByPerson(members),
      joinRequests: requestsResult.fold((_) => [], (r) => r),
      requestsScopeDenied: requestsResult.fold(
        (failure) => failure.errorCode == clubScopeRequiredCode,
        (_) => false,
      ),
    );
  }

  /// Asigna un rol de club a un miembro y recarga los datos.
  ///
  /// Devuelve `null` si se asignó; si no, el [Failure] para que la vista
  /// pueda mostrar el motivo que envía el backend (p. ej. cupo lleno).
  Future<Failure?> assignRole({
    required ClubContext context,
    required String userId,
    required String role,
  }) async {
    final result = await ref.read(assignClubRoleUseCaseProvider)(
      AssignClubRoleParams(
        clubId: context.clubId,
        sectionId: context.sectionId,
        userId: userId,
        role: role,
      ),
    );

    return result.fold(
      (failure) => failure,
      (success) {
        if (!success) return const UnexpectedFailure(message: '');
        // The role is already assigned. If nobody watches the members list any
        // more (autoDispose), there is nothing to reload, and Riverpod 3 throws
        // when a disposed notifier touches its Ref.
        if (ref.mounted) ref.invalidateSelf();
        return null;
      },
    );
  }

  /// Ends one role of a member (`DELETE /club-roles/:assignmentId`) and reloads
  /// the list. `null` on success; the [Failure] otherwise.
  Future<Failure?> removeRole(String assignmentId) => ref.keepAliveDuring(
        () async {
          final result = await ref
              .read(membersRepositoryProvider)
              .removeClubRole(assignmentId);
          return result.fold(
            (failure) => failure,
            (success) {
              if (!success) return const UnexpectedFailure(message: '');
              ref.invalidateSelf();
              return null;
            },
          );
        },
      );

  /// Aprueba una solicitud de ingreso y recarga los datos
  Future<bool> approveRequest(String assignmentId) async {
    final repo = ref.read(membersRepositoryProvider);
    final result = await repo.approveJoinRequest(assignmentId);
    return result.fold(
      (_) => false,
      (_) {
        ref.invalidateSelf();
        return true;
      },
    );
  }

  /// Como [approveRequest] pero conserva el fallo, para distinguir
  /// `MR_CONSENT_NOT_VERIFIED` (menor sin ficha verificada) de un error genérico.
  ///
  /// [declaredAgeConfirmed] manda `declared_age_confirmed: true` (solo cuando
  /// el aprobador confirmó la edad declarada).
  Future<Failure?> approveRequestOrFailure(
    String assignmentId, {
    bool declaredAgeConfirmed = false,
  }) async {
    final repo = ref.read(membersRepositoryProvider);
    final result = await repo.approveJoinRequest(
      assignmentId,
      declaredAgeConfirmed: declaredAgeConfirmed,
    );
    return result.fold(
      (failure) => failure,
      (_) {
        ref.invalidateSelf();
        return null;
      },
    );
  }

  /// Rechaza una solicitud de ingreso y recarga los datos
  Future<bool> rejectRequest(
    String assignmentId, {
    required String reason,
  }) async {
    final repo = ref.read(membersRepositoryProvider);
    final result = await repo.rejectJoinRequest(assignmentId, reason: reason);
    return result.fold(
      (_) => false,
      (_) {
        ref.invalidateSelf();
        return true;
      },
    );
  }

  /// Refresca todos los datos invalidando el notifier
  Future<void> refresh() async {
    ref.invalidateSelf();
  }
}

/// Provider del notifier de miembros
final membersNotifierProvider =
    AsyncNotifierProvider.autoDispose<MembersNotifier, MembersData>(
  MembersNotifier.new,
);

// ── Derived / computed providers ──────────────────────────────────────────────

/// Miembros filtrados según los filtros activos
final filteredMembersProvider = Provider.autoDispose<List<ClubMember>>((ref) {
  final data = ref.watch(membersNotifierProvider).value;
  final members = data?.members ?? [];
  final filters = ref.watch(memberFiltersProvider);
  return filters.applyTo(members);
});

/// Solicitudes filtradas según los filtros activos
final filteredJoinRequestsProvider =
    Provider.autoDispose<List<JoinRequest>>((ref) {
  final data = ref.watch(membersNotifierProvider).value;
  final requests = data?.joinRequests ?? [];
  final filters = ref.watch(joinRequestFiltersProvider);
  return filters.applyTo(requests);
});

/// Número de solicitudes pendientes (para el badge del tab)
final pendingRequestsCountProvider = Provider.autoDispose<int>((ref) {
  return ref.watch(membersNotifierProvider).value?.pendingRequestsCount ?? 0;
});

/// Clases únicas presentes en la lista de miembros (para el filtro).
///
/// El orden es el de [sortClassFilterOptions]: id de catálogo ascendente.
final availableClassesProvider = Provider.autoDispose<List<String>>((ref) {
  final members = ref.watch(membersNotifierProvider).value?.members ?? [];
  final classes = <String>[];
  final seen = <String>{};
  for (final member in members) {
    final name = member.currentClass?.trim();
    if (name == null || name.isEmpty || !seen.add(name)) continue;
    classes.add(name);
  }
  return sortClassFilterOptions(
    classes,
    members,
    noClassLabel: tr('members.errors.no_class'),
    guideMajorsLabel: tr('members.guide_majors_group'),
  );
});

/// Roles únicos presentes en la lista de miembros (para el filtro)
final availableRolesProvider = Provider.autoDispose<List<String>>((ref) {
  final members = ref.watch(membersNotifierProvider).value?.members ?? [];
  final roles = members
      .expand((m) => m.roleNames)
      .where((r) => r.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  return roles;
});

/// Miembros agrupados por clase progresiva
final membersByClassProvider =
    Provider.autoDispose<Map<String, List<ClubMember>>>((ref) {
  final members = ref.watch(filteredMembersProvider);
  return groupMembersByClass(
    members,
    noClassLabel: tr('members.errors.no_class'),
    guideMajorsLabel: tr('members.guide_majors_group'),
  );
});

/// Agrupa miembros por clase y ordena los grupos por su ID de catálogo.
///
/// Quien no cursa una clase de esta sección, pero es Guía Mayor y tiene un
/// cargo de la directiva, va en [guideMajorsLabel]. El resto sin clase de la
/// sección queda en [noClassLabel].
Map<String, List<ClubMember>> groupMembersByClass(
  List<ClubMember> members, {
  required String noClassLabel,
  required String guideMajorsLabel,
}) {
  final groupedMembers = <String, List<ClubMember>>{};
  final classIds = <String, int?>{};

  for (final member in members) {
    final sectionClass = member.currentClass?.trim();
    final label = sectionClass != null && sectionClass.isNotEmpty
        ? sectionClass
        : member.hasGuideMajorClass && member.isSectionBoard
            ? guideMajorsLabel
            : noClassLabel;
    groupedMembers.putIfAbsent(label, () => []).add(member);

    if (sectionClass != null &&
        sectionClass.isNotEmpty &&
        member.currentClassId != null) {
      classIds[label] ??= member.currentClassId;
    }
  }

  final sortedLabels = groupedMembers.keys.toList()
    ..sort((a, b) {
      final rankA = _classGroupRank(a, noClassLabel, guideMajorsLabel);
      final rankB = _classGroupRank(b, noClassLabel, guideMajorsLabel);
      if (rankA != rankB) return rankA.compareTo(rankB);

      final idA = classIds[a];
      final idB = classIds[b];
      if (idA != null && idB != null) {
        final comparison = idA.compareTo(idB);
        return comparison == 0 ? a.compareTo(b) : comparison;
      }
      if (idA != null) return -1;
      if (idB != null) return 1;
      return a.compareTo(b);
    });

  return {
    for (final label in sortedLabels)
      label: groupedMembers[label]!
        ..sort((a, b) => compareSearchText(a.fullName, b.fullName)),
  };
}

int _classGroupRank(
  String label,
  String noClassLabel,
  String guideMajorsLabel,
) {
  if (label == noClassLabel) return 2;
  if (label == guideMajorsLabel) return 1;
  return 0;
}

int _classFilterRank(
  String label,
  String noClassLabel,
  String guideMajorsLabel,
) {
  if (label == noClassLabel || label == 'Sin clase') return 2;
  if (label == guideMajorsLabel || label == 'Guías Mayores') return 1;
  return 0;
}

/// Orden progresivo de Conquistadores. Solo aplica si la clase no tiene id.
const _conquistadoresClassOrder = <String, int>{
  'Amigo': 0,
  'Compañero': 1,
  'Explorador': 2,
  'Orientador': 3,
  'Viajero': 4,
  'Guía': 5,
};

/// Ordena las opciones del filtro de clase como [groupMembersByClass].
///
/// Con id, gana el menor [ClubMember.currentClassId] visto para ese nombre.
/// Sin id, las seis clases de Conquistadores van en orden progresivo y el
/// resto por nombre. Guías Mayores queda antes de Sin clase, ambas al final.
List<String> sortClassFilterOptions(
  List<String> options,
  List<ClubMember> members, {
  required String noClassLabel,
  required String guideMajorsLabel,
}) {
  final classIds = <String, int>{};
  for (final member in members) {
    final name = member.currentClass?.trim();
    final id = member.currentClassId;
    if (name == null || name.isEmpty || id == null) continue;
    final known = classIds[name];
    if (known == null || id < known) classIds[name] = id;
  }

  final sorted = List<String>.of(options);
  sorted.sort(
    (a, b) => _compareClassFilterOption(
      a,
      b,
      classIds,
      noClassLabel: noClassLabel,
      guideMajorsLabel: guideMajorsLabel,
    ),
  );
  return sorted;
}

int _compareClassFilterOption(
  String a,
  String b,
  Map<String, int> classIds, {
  required String noClassLabel,
  required String guideMajorsLabel,
}) {
  final left = a.trim();
  final right = b.trim();
  final rankA = _classFilterRank(left, noClassLabel, guideMajorsLabel);
  final rankB = _classFilterRank(right, noClassLabel, guideMajorsLabel);
  if (rankA != rankB) return rankA.compareTo(rankB);

  final idA = classIds[left];
  final idB = classIds[right];
  if (idA != null && idB != null) {
    final comparison = idA.compareTo(idB);
    return comparison == 0 ? left.compareTo(right) : comparison;
  }
  if (idA != null) return -1;
  if (idB != null) return 1;
  return _compareClassNamesWithoutId(left, right);
}

int _compareClassNamesWithoutId(String a, String b) {
  final canonA = _conquistadoresClassOrder[a];
  final canonB = _conquistadoresClassOrder[b];
  if (canonA != null && canonB != null) return canonA.compareTo(canonB);
  if (canonA != null) return -1;
  if (canonB != null) return 1;
  return a.compareTo(b);
}

// ── Member detail provider ─────────────────────────────────────────────────────

/// Obtiene el detalle completo de un miembro por su userId.
/// Keyed por userId — se cachea de forma independiente por cada miembro visitado.
final memberDetailProvider =
    FutureProvider.autoDispose.family<ClubMember, String>((ref, userId) async {
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());
  final repo = ref.read(membersRepositoryProvider);
  final result = await repo.getMemberDetail(userId, cancelToken: cancelToken);
  return result.fold(
    (failure) => throw failure,
    (member) => member,
  );
});

// ── Assignable roles provider ─────────────────────────────────────────────────

/// Parámetros del provider de roles asignables.
class AssignableRolesParams {
  final int clubId;
  final int sectionId;
  final String userId;

  const AssignableRolesParams({
    required this.clubId,
    required this.sectionId,
    required this.userId,
  });

  @override
  bool operator ==(Object other) =>
      other is AssignableRolesParams &&
      other.clubId == clubId &&
      other.sectionId == sectionId &&
      other.userId == userId;

  @override
  int get hashCode => Object.hash(clubId, sectionId, userId);
}

/// Roles de club con elegibilidad para un miembro en una sección.
final assignableRolesProvider = FutureProvider.autoDispose
    .family<AssignableRolesResult, AssignableRolesParams>((ref, params) async {
  final repo = ref.read(membersRepositoryProvider);
  final result = await repo.getAssignableRoles(
    clubId: params.clubId,
    sectionId: params.sectionId,
    userId: params.userId,
  );
  return result.fold(
    (failure) => throw failure,
    (data) => data,
  );
});

// ── Medical data providers scoped to a specific userId ────────────────────────

/// Provider del data source de información personal reutilizable fuera del módulo
/// de post-registro (no expone autoDispose para poder ser usado en family providers).
final _personalInfoDsProvider = Provider<PersonalInfoRemoteDataSource>((ref) {
  final dio = ref.read(dioProvider);
  final baseUrl = ref.read(apiBaseUrlProvider);
  return PersonalInfoRemoteDataSourceImpl(dio: dio, baseUrl: baseUrl);
});

/// Alergias de un usuario específico (solo lectura, para vista de perfil de miembro).
final memberAllergiesProvider = FutureProvider.autoDispose
    .family<List<AllergyModel>, String>((ref, userId) async {
  final ds = ref.read(_personalInfoDsProvider);
  return ds.getUserAllergies(userId);
});

/// Enfermedades de un usuario específico (solo lectura, para vista de perfil de miembro).
final memberDiseasesProvider = FutureProvider.autoDispose
    .family<List<DiseaseModel>, String>((ref, userId) async {
  final ds = ref.read(_personalInfoDsProvider);
  return ds.getUserDiseases(userId);
});

/// Medicamentos de un usuario específico (solo lectura, para vista de perfil de miembro).
final memberMedicinesProvider = FutureProvider.autoDispose
    .family<List<MedicineModel>, String>((ref, userId) async {
  final ds = ref.read(_personalInfoDsProvider);
  return ds.getUserMedicines(userId);
});

/// Contactos de emergencia de un usuario específico (solo lectura, para vista de perfil de miembro).
final memberEmergencyContactsProvider = FutureProvider.autoDispose
    .family<List<EmergencyContactModel>, String>((ref, userId) async {
  final ds = ref.read(_personalInfoDsProvider);
  return ds.getEmergencyContacts(userId);
});

// ── Classes and honors data providers for member profile ─────────────────────

/// Data source de clases reutilizable desde el módulo de miembros.
final _classesDsForMembersProvider = Provider<ClassesRemoteDataSource>((ref) {
  return ClassesRemoteDataSourceImpl(
    dio: ref.read(dioProvider),
    baseUrl: ref.read(apiBaseUrlProvider),
  );
});

/// Data source de especialidades reutilizable desde el módulo de miembros.
final _honorsDsForMembersProvider = Provider<HonorsRemoteDataSource>((ref) {
  return HonorsRemoteDataSourceImpl(
    dio: ref.read(dioProvider),
    baseUrl: ref.read(apiBaseUrlProvider),
  );
});

/// Clases progresivas de un usuario específico (solo lectura, para vista de perfil de miembro).
final memberClassesProvider = FutureProvider.autoDispose
    .family<List<ProgressiveClass>, String>((ref, userId) async {
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());
  final ds = ref.read(_classesDsForMembersProvider);
  final models = await ds.getUserClasses(userId, cancelToken: cancelToken);
  return models.map((m) => m.toEntity()).toList();
});

/// Especialidades de un usuario específico (solo lectura, para vista de perfil de miembro).
final memberHonorsProvider = FutureProvider.autoDispose
    .family<List<UserHonor>, String>((ref, userId) async {
  final cancelToken = CancelToken();
  ref.onDispose(() => cancelToken.cancel());
  final ds = ref.read(_honorsDsForMembersProvider);
  final models = await ds.getUserHonors(userId, cancelToken: cancelToken);
  return models.map((m) => m.toEntity()).toList();
});

// ── Annual Continuations ──────────────────────────────────────────────────────

/// Estado del notifier de no inscritos anuales.
class AnnualContinuationsState {
  final List<AnnualContinuation> items;
  final Set<String> selectedIds;

  const AnnualContinuationsState({
    this.items = const [],
    this.selectedIds = const {},
  });

  AnnualContinuationsState copyWith({
    List<AnnualContinuation>? items,
    Set<String>? selectedIds,
  }) {
    return AnnualContinuationsState(
      items: items ?? this.items,
      selectedIds: selectedIds ?? this.selectedIds,
    );
  }

  List<AnnualContinuation> get enrollableItems =>
      items.where((m) => !m.isBlocked).toList();

  String? get periodLabel {
    for (final item in items) {
      final name = item.ecclesiasticalYearName;
      if (name != null && name.isNotEmpty) return name;
    }
    return null;
  }
}

/// Notifier para la lista de continuaciones anuales de la sección activa.
class AnnualContinuationsNotifier
    extends AsyncNotifier<AnnualContinuationsState> {
  @override
  Future<AnnualContinuationsState> build() async {
    final ctx = await ref.watch(clubContextProvider.future);
    if (ctx == null) return const AnnualContinuationsState();

    final repo = ref.read(membersRepositoryProvider);
    final result = await repo.getAnnualContinuations(ctx.sectionId);

    return result.fold(
      (failure) => throw failure,
      (items) {
        final selectedIds =
            items.where((m) => !m.isBlocked).map((m) => m.userId).toSet();
        return AnnualContinuationsState(items: items, selectedIds: selectedIds);
      },
    );
  }

  void toggleSelection(String userId) {
    final current = state.value;
    if (current == null) return;
    if (current.items.any((m) => m.userId == userId && m.isBlocked)) {
      return;
    }
    final selected = Set<String>.from(current.selectedIds);
    if (selected.contains(userId)) {
      selected.remove(userId);
    } else {
      selected.add(userId);
    }
    state = AsyncValue.data(current.copyWith(selectedIds: selected));
  }

  /// Marca a todos los elegibles (los bloqueados nunca se seleccionan).
  void selectAll() {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(
      current.copyWith(
        selectedIds: current.enrollableItems.map((m) => m.userId).toSet(),
      ),
    );
  }

  /// Desmarca a todos.
  void clearAll() {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(current.copyWith(selectedIds: const {}));
  }

  /// Inscribe los IDs seleccionados elegibles.
  /// Recarga auth y purga datos operativos de la sección.
  Future<ContinuationBatchResult?> submit() async {
    final ctx = await ref.read(clubContextProvider.future);
    if (ctx == null) return null;

    final current = state.value;
    if (current == null) return null;

    final toSubmit = current.selectedIds
        .where(
          (id) => current.items.any((m) => m.userId == id && !m.isBlocked),
        )
        .toList();

    if (toSubmit.isEmpty) {
      return const ContinuationBatchResult();
    }

    final repo = ref.read(membersRepositoryProvider);
    final result = await repo.submitAnnualContinuations(
      sectionId: ctx.sectionId,
      userIds: toSubmit,
    );

    return await result.fold<Future<ContinuationBatchResult?>>(
      (_) async => null,
      (data) async {
        await ref
            .read(authNotifierProvider.notifier)
            .refreshCurrentUser(keepCurrentOnFailure: true);
        ref.invalidateSelf();
        ref.invalidate(membersNotifierProvider);
        ref.invalidate(clubContextProvider);
        ref.invalidate(dashboardNotifierProvider);
        return data;
      },
    );
  }
}

final annualContinuationsNotifierProvider = AsyncNotifierProvider.autoDispose<
    AnnualContinuationsNotifier, AnnualContinuationsState>(
  AnnualContinuationsNotifier.new,
);
