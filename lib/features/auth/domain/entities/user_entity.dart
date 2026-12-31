import 'package:equatable/equatable.dart';

import 'acting_for_info.dart';
import 'authorization_snapshot.dart';
import 'onboarding_mode.dart';
import 'club_membership_outcome.dart';
import 'pending_club_membership.dart';
import 'principal_info.dart';

/// Entidad de usuario para la capa de dominio
class UserEntity extends Equatable {
  final String id;

  /// Nulo para los perfiles de dependientes (menores sin cuenta): no tienen
  /// correo. Todo consumidor debe tolerarlo.
  final String? email;
  final String? name;
  final String? avatar;
  final DateTime? birthday;
  final Map<String, dynamic>? metadata;
  final AuthorizationSnapshot? authorization;
  final DateTime? lastSignInAt;
  final DateTime? createdAt;
  final bool postRegisterComplete;

  /// El servidor exige aceptar una versión vigente de Términos o Privacidad.
  ///
  /// Se deriva de `/auth/me` en cada carga y nunca se cachea. Debe formar parte
  /// de `props`: si no, al limpiarse el flag el estado sería igual al anterior
  /// y el router no se refrescaría.
  final bool legalAcceptancePending;

  /// Presente solo cuando `/auth/me` se pidió con `X-Acting-For`. Se deriva en
  /// cada carga y nunca se cachea.
  final ActingForInfo? actingFor;

  /// Resumen de tutoría (`is_guardian`, `dependents_count`). Nulo mientras se
  /// actúa por un dependiente. Se deriva en cada carga y nunca se cachea.
  final FamilySummary? family;

  /// Principal que el servidor resolvió (`user`, `supervised_user`...). Se
  /// deriva en cada carga y nunca se cachea. Nulo = no informado (servidor
  /// anterior a la Fase 3, sesión restaurada sin red o login recién hecho).
  final PrincipalInfo? principal;

  /// Banderas de la familia (`family_features`). Nulo = no informadas.
  final FamilyFeatures? familyFeatures;

  /// `/auth/me.analytics_anonymous`: `true` obliga a la analítica anónima.
  /// Nulo (ausente o desconocido) cuenta como anónimo: solo `false` explícito
  /// permite identificar (FP3-30, falla cerrado).
  final bool? analyticsAnonymous;

  /// Modo que el servidor declaró de forma explícita (`/auth/me.mode`).
  final AccountMode? serverMode;

  /// Solicitud de ingreso pendiente de un teléfono vinculado o de un
  /// adolescente supervisado sin club (`/auth/me.pending_club_membership`).
  /// Nulo = ausente (servidor anterior) o sin solicitud. Se deriva en cada
  /// carga y nunca se cachea.
  final PendingClubMembership? pendingClubMembership;

  /// La última solicitud de ingreso terminó rechazada o vencida
  /// (`/auth/me.last_club_membership_outcome`). Nulo = nada que avisar.
  /// Se deriva en cada carga y nunca se cachea.
  final ClubMembershipOutcome? lastClubMembershipOutcome;

  /// La autorización ([authorization]) NO viene de una respuesta fresca de
  /// `/auth/me` sino de la caché de disco (restauración sin red). Mientras es
  /// `true` la app no permite mutaciones (POST/PUT/PATCH/DELETE reciben
  /// `AUTHORIZATION_STALE`): lo que el usuario podía hacer pudo cambiar sin
  /// que la app lo sepa. Lo limpia cualquier respuesta fresca de `/auth/me`
  /// (`AuthNotifier.refreshAuthorization`). Debe estar en `props`.
  final bool authorizationStale;

  /// Modo de ingreso que declaró el servidor (`onboarding_mode`). Ausente o
  /// desconocido es `club`. La app lo lee; nunca lo infiere de roles ni clubes.
  final OnboardingMode onboardingMode;

  const UserEntity({
    required this.id,
    this.email,
    this.name,
    this.avatar,
    this.birthday,
    this.metadata,
    this.authorization,
    this.lastSignInAt,
    this.createdAt,
    this.postRegisterComplete = false,
    this.legalAcceptancePending = false,
    this.actingFor,
    this.family,
    this.principal,
    this.familyFeatures,
    this.analyticsAnonymous,
    this.serverMode,
    this.pendingClubMembership,
    this.lastClubMembershipOutcome,
    this.authorizationStale = false,
    this.onboardingMode = OnboardingMode.club,
  });

  /// Género que mandó `/auth/me`. Nulo en una sesión restaurada sin red.
  String? get gender => metadata?['gender'] as String?;

  /// Copia con otro [principal]. Todo lo demás se conserva.
  UserEntity withPrincipal(PrincipalInfo? newPrincipal) => UserEntity(
        id: id,
        email: email,
        name: name,
        avatar: avatar,
        birthday: birthday,
        metadata: metadata,
        authorization: authorization,
        lastSignInAt: lastSignInAt,
        createdAt: createdAt,
        postRegisterComplete: postRegisterComplete,
        legalAcceptancePending: legalAcceptancePending,
        actingFor: actingFor,
        family: family,
        principal: newPrincipal,
        familyFeatures: familyFeatures,
        analyticsAnonymous: analyticsAnonymous,
        serverMode: serverMode,
        pendingClubMembership: pendingClubMembership,
        lastClubMembershipOutcome: lastClubMembershipOutcome,
        authorizationStale: authorizationStale,
        onboardingMode: onboardingMode,
      );

  /// Modo de la cuenta para enrutar (FP3-31). Falla cerrado:
  ///
  /// - Un principal de tipo desconocido es [AccountMode.restricted] aunque el
  ///   servidor declare otro modo: la app no sabe qué es esa cuenta.
  /// - `age_unknown_user` es [AccountMode.profileIncomplete] (no hay fecha de
  ///   nacimiento: ni adulto ni menor).
  /// - Un adolescente supervisado cuyo estado no se pudo leer cuenta como
  ///   pendiente (el lado restrictivo).
  /// - Un principal ausente es adulto (servidor anterior a la Fase 3): el
  ///   servidor sigue siendo quien deniega.
  AccountMode get mode {
    final p = principal;
    if (p != null) {
      if (p.kind == PrincipalKind.unknown) return AccountMode.restricted;
      // El principal manda sobre cualquier `mode` declarado: un teléfono
      // vinculado nunca se trata como cuenta.
      if (p.kind == PrincipalKind.linkedDevice) return AccountMode.linkedDevice;
      if (p.kind == PrincipalKind.ageUnknownUser) {
        return AccountMode.profileIncomplete;
      }
      // Adulto liberado (Fase 4): el principal manda, igual que el teléfono.
      if (p.kind == PrincipalKind.releasedUser) return AccountMode.released;
    }
    final explicit = serverMode;
    if (explicit != null) return explicit;
    if (p != null && p.kind == PrincipalKind.supervisedUser) {
      return p.supervision?.status == SupervisionStatus.active
          ? AccountMode.teenSupervised
          : AccountMode.teenPending;
    }
    return AccountMode.adult;
  }

  /// Club del menor. Un teléfono vinculado lo recibe en `/auth/me.club`; si no
  /// vino, cae a la asignación activa de `authorization`.
  int? get deviceClubId =>
      principal?.device?.clubId ?? authorization?.activeGrant?.clubId;

  /// Sesión de un teléfono vinculado de un menor (Fase 3b).
  bool get isLinkedDevice => mode == AccountMode.linkedDevice;

  /// Adulto liberado que aún no reclamó su cuenta (Fase 4).
  bool get isReleased => mode == AccountMode.released;

  /// Bloque `principal.release` (solo un adulto liberado lo trae).
  ReleaseInfo? get release => isReleased ? principal?.release : null;

  /// Liberado y congelado. Un bloque ausente cuenta como pendiente: la
  /// pantalla de aceptación sirve para los dos estados y el servidor decide.
  bool get isReleaseFrozen => release?.isFrozen ?? false;

  /// La liberación por mayoría de edad está activa en el servidor.
  bool get majorityReleaseEnabled => familyFeatures?.majorityRelease ?? false;

  /// La cuenta tiene un correo que nunca se confirmó (`/auth/me.email_verified`
  /// = `false` explícito). Ausente o nulo (servidor anterior, perfil sin
  /// correo) no pide nada. Nunca mientras se actúa por un menor ni en un
  /// teléfono vinculado: no es su correo.
  bool get needsEmailVerification =>
      email != null &&
      metadata?['email_verified'] == false &&
      actingFor == null &&
      !isLinkedDevice;

  /// Cuenta de un menor bajo supervisión (pendiente o con tutor).
  bool get isSupervisedTeen =>
      mode == AccountMode.teenPending || mode == AccountMode.teenSupervised;

  /// Cuenta restringida que NO es un menor supervisado: sin fecha de
  /// nacimiento (`profile_incomplete`) o de un tipo que la app no reconoce.
  bool get isRestrictedAccount =>
      mode == AccountMode.profileIncomplete || mode == AccountMode.restricted;

  /// Cualquier cuenta que no sea adulta: no tiene Mi familia, funciones de
  /// tutor ni selector de perfiles.
  bool get isLimitedAccount => mode != AccountMode.adult;

  /// Un adulto en su propia sesión, sin actuar por un menor. Es a quien el
  /// servidor deja usar las rutas que no declaran un alcance; a cualquier otra
  /// sesión le responde 403 (`PRINCIPAL_SCOPE_DENIED` o
  /// `ACTING_FOR_SCOPE_DENIED`).
  bool get isOwnAdultSession =>
      !isLimitedAccount &&
      actingFor == null &&
      principal?.kind != PrincipalKind.guardianActing;

  /// Se puede identificar a esta cuenta en analítica: solo si el servidor lo
  /// dijo explícitamente (`analytics_anonymous == false`) y es un adulto
  /// conocido. Un principal ausente cuenta como `user` (servidor antiguo).
  bool get canIdentifyInAnalytics =>
      analyticsAnonymous == false &&
      !isLimitedAccount &&
      (principal?.kind ?? PrincipalKind.user) == PrincipalKind.user;

  @override
  List<Object?> get props => [
        id,
        email,
        name,
        avatar,
        birthday,
        metadata,
        authorization,
        lastSignInAt,
        createdAt,
        postRegisterComplete,
        legalAcceptancePending,
        actingFor,
        family,
        principal,
        familyFeatures,
        analyticsAnonymous,
        serverMode,
        pendingClubMembership,
        lastClubMembershipOutcome,
        authorizationStale,
        onboardingMode,
      ];
}
