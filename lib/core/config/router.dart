import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/features/activities/presentation/views/activities_list_view.dart';
import 'package:sacdia_app/features/activities/presentation/views/activity_detail_view.dart';
import 'package:sacdia_app/features/certifications/presentation/views/certifications_list_view.dart';
import 'package:sacdia_app/features/certifications/presentation/views/certification_module_view.dart';
import 'package:sacdia_app/features/certifications/presentation/views/certification_view.dart';
import 'package:sacdia_app/features/certifications/presentation/views/requirement_detail_view.dart';
import 'package:sacdia_app/features/certifications/presentation/views/certification_closeout_view.dart';
import 'package:sacdia_app/features/certificate_import/presentation/views/certificate_import_review_view.dart';
import 'package:sacdia_app/features/certificate_import/presentation/views/certificate_import_status_view.dart';
import 'package:sacdia_app/features/certificate_import/presentation/views/certificate_import_upload_view.dart';
import 'package:sacdia_app/features/certificate_import/presentation/widgets/certificate_proof_viewer.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/views/authorizer_request_detail_view.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/views/authorizer_requests_view.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/views/own_investiture_view.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/views/section_investiture_history_view.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/views/section_investiture_view.dart';
import 'package:sacdia_app/features/service_credentials/presentation/views/my_service_credentials_view.dart';
import 'package:sacdia_app/features/service_credentials/presentation/views/service_credential_review_detail_view.dart';
import 'package:sacdia_app/features/service_credentials/presentation/views/service_credential_review_queue_view.dart';
import 'package:sacdia_app/features/service_credentials/presentation/views/service_credential_upload_view.dart';
import 'package:sacdia_app/features/evidence_folder/presentation/views/evidence_folder_view.dart';
import 'package:sacdia_app/features/club/presentation/providers/club_providers.dart';
import 'package:sacdia_app/features/club/presentation/views/club_detail_view.dart';
import 'package:sacdia_app/features/club/presentation/views/club_view.dart';
import 'package:sacdia_app/features/honors/domain/entities/honor.dart';
import 'package:sacdia_app/features/honors/presentation/views/honor_completion_view.dart';
import 'package:sacdia_app/features/honors/presentation/views/honors_catalog_view.dart';
import 'package:sacdia_app/features/honors/presentation/views/honor_detail_view.dart';
import 'package:sacdia_app/features/honors/presentation/views/honor_evidence_view.dart';
import 'package:sacdia_app/features/honors/presentation/views/honor_requirements_view.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_review_refresher.dart';
import 'package:sacdia_app/features/finances/presentation/views/finances_view.dart';
import 'package:sacdia_app/features/resources/presentation/views/resources_view.dart';
import 'package:sacdia_app/features/inventory/presentation/views/inventory_view.dart';
import 'package:sacdia_app/features/insurance/presentation/views/insurance_person_view.dart';
import 'package:sacdia_app/features/insurance/presentation/views/insurance_view.dart';
import 'package:sacdia_app/features/insurance/presentation/views/issue_insurance_view.dart';
import 'package:sacdia_app/features/insurance/presentation/views/reassign_insurance_view.dart';
import 'package:sacdia_app/features/camporees/presentation/views/camporees_list_view.dart';
import 'package:sacdia_app/features/camporees/presentation/views/camporee_detail_view.dart';
import 'package:sacdia_app/features/camporees/presentation/views/camporee_members_view.dart';
import 'package:sacdia_app/features/camporees/presentation/views/camporee_register_member_view.dart';
import 'package:sacdia_app/features/camporees/presentation/views/judge_assignments_view.dart';
import 'package:sacdia_app/features/camporees/presentation/views/judge_score_entry_view.dart';
import 'package:sacdia_app/features/transfers/presentation/views/transfer_request_detail_view.dart';
import 'package:sacdia_app/features/transfers/presentation/views/transfer_requests_view.dart';
import 'package:sacdia_app/features/units/presentation/views/member_of_month_history_view.dart';
import 'package:sacdia_app/features/units/presentation/views/units_list_view.dart';
import 'package:sacdia_app/features/camporees/presentation/views/camporee_payments_view.dart';
import 'package:sacdia_app/features/monthly_reports/presentation/views/monthly_reports_list_view.dart';
import 'package:sacdia_app/features/camporee_orders/presentation/providers/camporee_orders_providers.dart';
import 'package:sacdia_app/features/camporee_orders/presentation/views/camporee_member_order_view.dart';
import 'package:sacdia_app/features/camporee_orders/presentation/views/camporee_order_catalog_view.dart';
import 'package:sacdia_app/features/camporee_orders/presentation/views/camporee_order_detail_view.dart';
import 'package:sacdia_app/features/camporee_orders/presentation/views/camporee_order_review_view.dart';
import 'package:sacdia_app/features/camporee_supplies/presentation/views/camporee_supply_plan_view.dart';
import 'package:sacdia_app/features/payment_orders/domain/entities/payment_order.dart';
import 'package:sacdia_app/features/payment_orders/presentation/views/issue_payment_order_view.dart';
import 'package:sacdia_app/features/payment_orders/presentation/views/payment_order_detail_view.dart';
import 'package:sacdia_app/features/payment_orders/presentation/views/payment_orders_view.dart';
import 'package:sacdia_app/features/monthly_reports/presentation/views/monthly_report_detail_view.dart';
import 'package:sacdia_app/features/monthly_reports/presentation/views/monthly_reports_visible_list_view.dart';
import 'package:sacdia_app/features/role_assignments/presentation/views/role_assignments_view.dart';
import 'package:sacdia_app/features/coordinator/presentation/views/coordinator_hub_view.dart';
import 'package:sacdia_app/features/coordinator/presentation/views/sla_dashboard_view.dart';
import 'package:sacdia_app/features/coordinator/presentation/views/consent_review_view.dart';
import 'package:sacdia_app/features/coordinator/presentation/views/evidence_review_list_view.dart';
import 'package:sacdia_app/features/coordinator/presentation/views/evidence_review_detail_view.dart';
import 'package:sacdia_app/features/coordinator/presentation/views/coordinator_clubs_list_view.dart';
import 'package:sacdia_app/features/coordinator/presentation/views/coordinator_reports_view.dart';
import 'package:sacdia_app/features/coordinator/domain/entities/evidence_review_item.dart';
import 'package:sacdia_app/features/supervision/domain/entities/supervision_operations.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_annual_progress_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_camporee_approvals_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_camporee_orders_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_club_detail_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_clubs_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_enrollments_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_folder_detail_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_folder_section_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_folders_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_operations_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_reports_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_requests_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_union_camporees_view.dart';
import 'package:sacdia_app/features/supervision/presentation/views/supervision_hub_view.dart';
import 'package:sacdia_app/features/notifications/presentation/views/notifications_inbox_view.dart';
import 'package:sacdia_app/features/achievements/presentation/views/achievements_view.dart';
import 'package:sacdia_app/features/master_honors/presentation/views/master_honors_view.dart';
import 'package:sacdia_app/features/support/presentation/views/support_view.dart';
import 'package:sacdia_app/features/support/presentation/views/faq_view.dart';
import 'package:sacdia_app/features/support/presentation/views/report_problem_view.dart';
import 'package:sacdia_app/features/materials/presentation/views/cart_view.dart';
import 'package:sacdia_app/features/materials/presentation/views/catalog_view.dart';
import 'package:sacdia_app/features/materials/presentation/views/order_history_view.dart';
import 'package:sacdia_app/features/materials/presentation/views/order_review_view.dart';
import 'package:sacdia_app/features/materials/presentation/views/upload_receipt_view.dart';
import 'package:sacdia_app/features/rankings/presentation/screens/member_breakdown_screen.dart';
import 'package:sacdia_app/features/rankings/presentation/screens/my_ranking_screen.dart';
import 'package:sacdia_app/features/rankings/presentation/screens/club_rankings_screen.dart';
import 'package:sacdia_app/features/rankings/presentation/screens/section_ranking_screen.dart';

import '../auth/acting_for_session.dart';
import '../analytics/analytics_policy.dart';
import '../analytics/posthog_analytics.dart'
    show createPosthogNavigatorObserver;
import 'access_denied_view.dart';
import 'acting_route_policy.dart';
import 'device_pair_link.dart';
import 'route_not_found_view.dart';
import 'route_screen_policy.dart';
import 'device_route_policy.dart';
import 'route_access.dart';
import 'panel_only_route_policy.dart';
import 'pending_navigation.dart';
import 'release_route_policy.dart';
import 'supervised_route_policy.dart';
import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/auth/presentation/providers/logout_cleanup.dart';
import '../providers/app_bootstrap_provider.dart';
import '../notifications/push_notification_provider.dart';
import '../../features/auth/presentation/providers/welcome_carousel_provider.dart';
import '../../features/auth/presentation/views/forgot_password_view.dart';
import '../../features/auth/presentation/views/login_view.dart';
import '../../features/auth/presentation/views/mfa_challenge_view.dart';
import '../../features/auth/presentation/providers/login_notice_provider.dart';
import '../../features/auth/presentation/views/register_view.dart';
import '../../features/auth/presentation/views/splash_view.dart';
import '../../features/teen/presentation/views/teen_pending_home_view.dart';
import '../../features/device_mode/presentation/providers/device_notice_provider.dart';
import '../../features/device_mode/presentation/providers/device_connectivity_provider.dart';
import '../../features/device_mode/presentation/views/device_blocked_views.dart';
import '../../features/device_mode/presentation/widgets/device_offline_banner.dart';
import '../../features/device_mode/presentation/views/pair_device_view.dart';
import '../../features/auth/presentation/views/panel_only_account_view.dart';
import '../../features/auth/presentation/views/restricted_account_view.dart';
import '../../features/family/presentation/views/add_dependent_view.dart';
import '../../features/family/presentation/views/dependent_detail_view.dart';
import '../../features/family/presentation/views/enable_teen_login_wizard.dart';
import '../../features/family/presentation/views/family_view.dart';
import '../../features/family/presentation/views/guardian_summary_view.dart';
import '../../features/majority_release/presentation/views/adult_claim_view.dart';
import '../../features/majority_release/presentation/views/guardian_released_history_view.dart';
import '../../features/majority_release/presentation/views/release_view.dart';
import '../../features/family/presentation/views/pairing_qr_view.dart';
import '../../features/family/presentation/views/redeem_link_code_view.dart';
import '../../features/auth/presentation/views/welcome_carousel_view.dart';
import '../../features/legal/presentation/views/legal_acceptance_view.dart';
import '../../features/post_registration/presentation/views/post_registration_shell.dart';
import '../../features/dashboard/presentation/views/dashboard_view.dart';
import '../../features/classes/presentation/views/classes_tabs_view.dart';
import '../../features/classes/presentation/views/class_detail_with_progress_view.dart';
import '../../features/classes/presentation/views/class_catalog_view.dart';
import '../../features/classes/presentation/views/teaching_scope_view.dart';
import '../../features/classes/presentation/views/class_members_progress_view.dart';
import '../../features/classes/presentation/views/grouped_class_assign_route_view.dart';
import '../../features/classes/presentation/views/grouped_class_context_gate.dart';
import '../../features/classes/presentation/views/member_progress_view.dart';
import '../../features/classes/presentation/views/class_module_view.dart';
import '../../features/classes/presentation/views/requirement_detail_route_view.dart';
import '../../features/members/presentation/utils/member_requests_notification_route.dart';
import '../../features/members/presentation/views/members_view.dart';
import '../../features/profile/presentation/views/profile_view.dart';
import '../../features/profile/presentation/views/medical_info_view.dart';
import '../animations/page_transitions.dart';
import '../utils/responsive.dart';
import '../../features/auth/domain/entities/authorization_snapshot.dart';
import '../../features/auth/domain/entities/user_entity.dart';
import '../../features/auth/domain/utils/authorization_utils.dart';
import 'package:sacdia_app/core/authorization/access_subject.dart';
import 'package:sacdia_app/core/authorization/screen_catalog.dart';
import 'coordinator_route_access.dart';
import 'supervision_route_access.dart';
import 'dashboard_drill_in.dart';
import 'route_names.dart';
import 'package:sacdia_app/core/widgets/sac_nav_icon.dart';
import 'package:sacdia_app/core/widgets/sac_shell_nav.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';

/// Shared-axis slide for standard forward/back navigation.
Page<void> _sharedAxisBuild(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return sharedAxisPage<void>(key: state.pageKey, child: child);
}

/// Integer query parameter, or null when absent or not a number.
int? _intQuery(GoRouterState state, String key) =>
    int.tryParse(state.uri.queryParameters[key] ?? '');

/// Cross-fade for bottom-nav tab switching (no directional cue needed).
Page<void> _fadeThroughBuild(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return fadeThroughPage<void>(key: state.pageKey, child: child);
}

/// Slide-up for modal-style pages.
Page<void> _slideUpBuild(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return slideUpPage<void>(key: state.pageKey, child: child);
}

/// Provider principal del router de la aplicación.
///
/// IMPORTANT: The GoRouter instance is created ONCE and kept alive for the
/// entire app lifecycle. Auth state changes are handled via [ref.listen] which
/// calls [router.refresh()] — this triggers a re-evaluation of the redirect
/// callback WITHOUT rebuilding the router itself, avoiding race conditions that
/// stem from constructing a new GoRouter mid-navigation.
final routerProvider = Provider<GoRouter>((ref) {
  var wasAuthenticated = ref.read(authNotifierProvider).value != null;

  final initialUser = ref.read(authNotifierProvider).value;
  // La política decide quién se identifica en analítica: nunca un dependiente
  // (FP-49), un adolescente supervisado ni un teléfono vinculado (FP3-30).
  if (initialUser != null) {
    unawaited(
      ref.read(analyticsPolicyProvider).apply(
            initialUser,
            acting: ref.read(actingForSessionProvider).isActing,
          ),
    );
  }

  final router = GoRouter(
    navigatorKey: pushNavigatorKey,
    initialLocation: RouteNames.splash,
    debugLogDiagnostics: kDebugMode,
    observers: [createPosthogNavigatorObserver()],
    errorBuilder: (context, state) => const RouteNotFoundView(),
    redirect: (context, state) {
      // Read the current auth state snapshot without watching it here —
      // watching would cause the Provider to rebuild and recreate the router.
      final authState = ref.read(authNotifierProvider);
      final isLoading = authState.isLoading;
      final user = authState.value;
      final isLoggedIn = user != null;
      final currentPath = state.matchedLocation;
      final bootstrapAsync = ref.read(appBootstrapProvider);

      // Enlace `sacdia://pair?t=<token>` (QR leído con la cámara del sistema):
      // el token se guarda SOLO en memoria y se sigue por splash, para que
      // sobreviva a la carga de la sesión. Nunca se vuelve a poner en una
      // ruta (ni se registra). Un push o enlace que llegue con la sesión
      // cargando se perdería de otro modo (lección de la Fase 2).
      final linkedToken = pairingTokenFromUri(state.uri);
      if (linkedToken != null) {
        ref.read(pairingLinkProvider.notifier).state = linkedToken;
        return RouteNames.splash;
      }

      // Rutas públicas que no requieren autenticación
      const publicRoutes = [
        RouteNames.splash,
        RouteNames.welcome,
        RouteNames.login,
        RouteNames.register,
        RouteNames.forgotPassword,
        // Con sesión, el código ya no hace falta: va al inicio como el login.
        RouteNames.mfaChallenge,
        // Fase 4: reclamar la cuenta con un código (sin credenciales aún).
        RouteNames.adultClaim,
      ];

      final isPublicRoute = publicRoutes.contains(currentPath);

      // Mientras el AuthNotifier está resolviendo el estado inicial,
      // quedarse en splash para que no haya redirects prematuros.
      if (isLoading) {
        if (currentPath == RouteNames.splash) {
          return null;
        }
        return RouteNames.splash;
      }

      // Verificación en dos pasos: hay sesión restringida pero aún no hay
      // usuario. Nada más se abre hasta verificar o cancelar; sin desafío la
      // pantalla del código no tiene sentido y vuelve al login (o al inicio).
      final mfaPending = !isLoggedIn && ref.read(mfaChallengeProvider);
      if (mfaPending) {
        return currentPath == RouteNames.mfaChallenge
            ? null
            : RouteNames.mfaChallenge;
      }
      if (currentPath == RouteNames.mfaChallenge && !isLoggedIn) {
        return RouteNames.login;
      }

      // ── Bootstrap gate (authenticated users only) ──
      if (isLoggedIn) {
        final isBootstrapLoading = bootstrapAsync.isLoading;
        final bootstrapValue = bootstrapAsync.value;

        // Whether the user is already inside the authenticated shell (any
        // /home/* route or post-registration). In this case, do NOT redirect
        // to splash while bootstrap re-validates — doing so causes GoRouter to
        // unmount and immediately remount the StatefulShellRoute in the same
        // frame, which triggers a Duplicate GlobalKey crash.
        // This scenario occurs during a context switch: switchContext() updates
        // authNotifierProvider → AppBootstrapNotifier invalidates itself →
        // bootstrap briefly enters AsyncLoading → router refreshes.
        // Staying put (return null) is safe: the bootstrap will resolve quickly
        // and fire another router.refresh() that re-evaluates correctly.
        final isAlreadyInsideApp =
            !isPublicRoute && currentPath != RouteNames.splash;

        // Still validating permissions → stay on splash (first boot only)
        if (isBootstrapLoading) {
          if (currentPath == RouteNames.splash) return null;
          // User already inside the app (e.g., mid-session context switch) →
          // stay on the current route while bootstrap re-validates silently.
          if (isAlreadyInsideApp) return null;
          return RouteNames.splash;
        }

        // Unexpected error → stay on splash (shows retry UI)
        if (bootstrapAsync.hasError) {
          if (currentPath == RouteNames.splash) return null;
          return RouteNames.splash;
        }

        // Retry UI shown → stay on splash
        if (bootstrapValue is AppBootstrapError) {
          if (currentPath == RouteNames.splash) return null;
          return RouteNames.splash;
        }

        // Nuclear reset happened → go to login
        if (bootstrapValue is AppBootstrapUnauthenticated) {
          return RouteNames.login;
        }

        // AppBootstrapReady → fall through to normal routing
      }

      // RELEASE GATE (Fase 4): un adulto liberado al cumplir la mayoría de edad
      // solo ve el flujo de liberación. Va ANTES del gate legal (la aceptación es
      // parte del flujo y `userNeedsLegalAcceptance` es falso para este modo, así
      // que las dos compuertas nunca se pelean) y devuelve `null` para sus propias
      // rutas (sin bucle). Pendiente: {/release, /access-denied}. Congelado:
      // {/release/frozen, /release (aceptar descongela), /access-denied}.
      if (isLoggedIn && user.isReleased) {
        return releaseRouteRedirect(
          path: currentPath,
          frozen: user.isReleaseFrozen,
        );
      }
      // Quien no está liberado (o ya completó) no tiene nada que hacer en esas
      // pantallas: vuelve al inicio de su modo.
      if (isLoggedIn && isReleaseOnlyRoute(currentPath)) {
        return accountHomeFor(
          user.mode,
          needsPostRegistration: userNeedsPostRegistration(user),
          panelOnly: isPanelOnlyAccount(user),
        );
      }

      // Legal acceptance gate: blocks everything (deep links, post-registration,
      // pastor restriction) until the current Terms/Privacy are accepted. The
      // gate returns null for itself (no loop) and is left only once
      // `legalAcceptancePending` is false.
      if (isLoggedIn && userNeedsLegalAcceptance(user)) {
        // Un teléfono vinculado no puede aceptar términos (no tiene
        // `legal:accept`): ve un bloqueo que pide a su tutor revisarlos.
        if (user.isLinkedDevice) {
          return currentPath == RouteNames.deviceLegalBlock
              ? null
              : RouteNames.deviceLegalBlock;
        }
        return currentPath == RouteNames.legalAcceptance
            ? null
            : RouteNames.legalAcceptance;
      }
      if (currentPath == RouteNames.legalAcceptance) {
        if (!isLoggedIn) return RouteNames.login;
        return accountHomeFor(
          user.mode,
          needsPostRegistration: userNeedsPostRegistration(user),
          panelOnly: isPanelOnlyAccount(user),
        );
      }

      // Un enlace de vinculación recibido mientras la app arrancaba llega a la
      // pantalla de vinculación. Con una sesión de cuenta la pantalla se
      // muestra igual, pero solo para negarse («cierra sesión primero») y sin
      // llamar a la API.
      if (ref.read(pairingLinkProvider) != null &&
          currentPath != RouteNames.devicePair &&
          (currentPath == RouteNames.splash || isPublicRoute) &&
          !(isLoggedIn && user.isLinkedDevice)) {
        return RouteNames.devicePair;
      }

      // Un teléfono que perdió su vinculación vuelve a la pantalla de
      // vinculación (con su aviso), no al login de cuentas.
      if (!isLoggedIn &&
          ref.read(deviceNoticeProvider) != null &&
          currentPath != RouteNames.devicePair) {
        return RouteNames.devicePair;
      }

      // Splash es transitorio: una vez que la carga terminó, siempre salir.
      // T-15 / T-17: landing redirect only fires from splash (post-login entry).
      // Any other path (deep link, mid-session navigation) falls through
      // untouched — this satisfies FR-4 (no re-trigger on context switch) and
      // FR-6 / R5 (deep-link target preserved: GoRouter evaluates the redirect
      // with state.matchedLocation == the final intended path, NOT the transient
      // splash, so deep links never hit this block).
      if (currentPath == RouteNames.splash) {
        if (!isLoggedIn) {
          return unauthenticatedSplashTarget(
            welcomeCarouselSeen: ref.read(welcomeCarouselSeenProvider),
          );
        }
        // Adolescente sin tutor verificado: su pantalla de estado, sin rebote
        // por el inicio. Cuenta sin fecha de nacimiento: el post-registro.
        // Principal desconocido: su pantalla informativa. Cuenta de solo
        // panel: su pantalla, nunca un inicio de club.
        return accountHomeFor(
          user.mode,
          needsPostRegistration: userNeedsPostRegistration(user),
          panelOnly: isPanelOnlyAccount(user),
        );
      }

      // Pantalla de vinculación: pública para quien no tiene sesión.
      if (currentPath == RouteNames.devicePair) {
        if (!isLoggedIn) return null;
        // Ya vinculado: no hay nada que vincular. Una cuenta la abre solo para
        // ver la negativa (sin llamadas a la API).
        if (user.isLinkedDevice) return RouteNames.homeDashboard;
        return null;
      }

      // Sin usuario autenticado → login
      if (!isLoggedIn) {
        return isPublicRoute ? null : RouteNames.login;
      }

      // Quién pasa por el post-registro lo decide el servidor
      // (`onboarding_mode`, ver `userNeedsPostRegistration`): `club` hace los 3
      // pasos, `club_exempt` (pastor o coordinación sin club) los 2 primeros y
      // `panel_only` nunca. La app no exime a nadie por su rol.
      final needsPostRegistration = userNeedsPostRegistration(user);

      // Usuario autenticado en ruta pública → destino home compartido.
      if (isPublicRoute) {
        return accountHomeFor(
          user.mode,
          needsPostRegistration: needsPostRegistration,
          panelOnly: isPanelOnlyAccount(user),
        );
      }

      // Teléfono vinculado de un menor: lista blanca estricta (FP3-52). Va
      // primero y NO sigue: nunca entra al post-registro (un registro
      // incompleto va a su pantalla informativa), ni a "actuar por", ni a la
      // regla del pastor.
      if (user.isLinkedDevice) {
        return deviceRouteRedirect(
          path: currentPath,
          legalPending: false,
          needsRegistration: needsPostRegistration,
        );
      }

      // Adolescente supervisado: pendiente = lista blanca, con tutor = lista
      // negra (FP3-31/32). Va antes que "actuar por" y que el post-registro
      // (un adolescente pendiente sin post-registro va a los pasos 1-3).
      final supervisedTarget = supervisedRouteRedirect(
        mode: user.mode,
        path: currentPath,
        needsPostRegistration: needsPostRegistration,
      );
      if (supervisedTarget != null) return supervisedTarget;

      // Mientras se actúa por un menor, Mi familia no existe (se gestiona desde
      // el perfil propio del tutor): también por enlace profundo.
      if (isBlockedWhileActing(currentPath) &&
          ref.read(actingForSessionProvider).isActing) {
        return RouteNames.homeDashboard;
      }

      // Cuenta de solo panel (`onboarding_mode == panel_only`): la app no tiene
      // tareas para ella. Solo ve su pantalla, `/access-denied` y, si es tutora,
      // Mi familia. Va DESPUÉS de las compuertas por modo de sesión y de "actuar
      // por" (que ganan) y ANTES del post-registro (que nunca completa). Quien no
      // es de solo panel y abre su pantalla vuelve a su inicio.
      final panelOnlyTarget = panelOnlyRouteRedirect(user, currentPath);
      if (panelOnlyTarget != null) return panelOnlyTarget;

      // Usuario autenticado con post-registro incompleto fuera de la ruta de post-registro
      if (needsPostRegistration && currentPath != RouteNames.postRegistration) {
        return RouteNames.postRegistration;
      }

      // Usuario sin nada pendiente en la ruta de post-registro
      // (e.g., navigated back somehow) → redirigir al home compartido.
      if (!needsPostRegistration &&
          currentPath == RouteNames.postRegistration) {
        return RouteNames.homeDashboard;
      }

      // El pastor sin club solo ve «Autorizaciones» y su perfil: cualquier otra
      // ruta (también por enlace profundo) vuelve a su inicio, con las pestañas.
      // El coordinador sin club solo ve el panel de coordinación y lo que éste
      // necesita: lo demás vuelve a su inicio.
      // Con el post-registro pendiente solo se llega aquí estando ya en
      // `/post-registration` (la compuerta de arriba ganó): esa ruta no está en
      // ninguna lista blanca sin club y rebotarla a home forma un bucle.
      if (!needsPostRegistration) {
        final clubLessTarget = clubLessRouteRedirect(user, currentPath);
        if (clubLessTarget != null) return clubLessTarget;
      }

      // Supervisor con territorio sin configurar: las funciones de supervisión
      // no existen para él; cualquier ruta bajo el hub vuelve al hub.
      final unconfiguredTarget = unconfiguredSupervisionRedirect(
        territoryLevel: user.authorization?.territory?.level,
        path: currentPath,
      );
      if (unconfiguredTarget != null) return unconfiguredTarget;

      // ÚLTIMO paso: guard por catálogo de pantallas. Una ruta gobernada por el
      // catálogo (`route_screen_policy.dart`) que la autorización del usuario
      // (permisos, capacidades, roles) no permite va a «Acceso restringido».
      // Sin `authorization` (estado transitorio) se deja pasar, igual que las
      // pestañas del shell (`_filterNavItems`). El servidor sigue siendo quien
      // deniega: esto solo evita pantallas que acabarían en 403.
      final screenId = screenIdForRoute(state.fullPath);
      if (screenId != null &&
          user.authorization != null &&
          !canViewScreen(subjectFromUser(user), screenId)) {
        return RouteNames.accessDenied;
      }

      return null;
    },
    routes: [
      // Splash Screen
      GoRoute(
        path: RouteNames.splash,
        // Sin transición: un cambio de perfil pasa por splash y vuelve a la
        // cáscara. Con animación, la cáscara saliente seguía montada debajo
        // de splash mientras entraba; si el perfil nuevo cargaba antes de que
        // terminara, las dos compartían la GlobalKey del shell y el inicio
        // quedaba en blanco (R1-12).
        pageBuilder: (context, state) => NoTransitionPage<void>(
            key: state.pageKey, child: const SplashView()),
      ),

      GoRoute(
        path: RouteNames.welcome,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const WelcomeCarouselView()),
      ),

      // Login
      GoRoute(
        path: RouteNames.login,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const LoginView()),
      ),

      // Registro
      GoRoute(
        path: RouteNames.register,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const RegisterView()),
      ),

      // Código de verificación en dos pasos
      GoRoute(
        path: RouteNames.mfaChallenge,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const MfaChallengeView()),
      ),

      // Recuperar contraseña
      GoRoute(
        path: RouteNames.forgotPassword,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const ForgotPasswordView()),
      ),

      // Post-registro
      GoRoute(
        path: RouteNames.postRegistration,
        pageBuilder: (context, state) =>
            _slideUpBuild(context, state, const PostRegistrationShell()),
      ),

      // Estado del modo restringido de un adolescente sin tutor verificado.
      GoRoute(
        path: RouteNames.teenPendingHome,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const TeenPendingHomeView()),
      ),

      // Cuenta con un principal desconocido: falla cerrado en una pantalla
      // informativa.
      GoRoute(
        path: RouteNames.restrictedAccount,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const RestrictedAccountView()),
      ),

      // Cuenta de solo panel web: pantalla única (ver
      // `panel_only_route_policy.dart`).
      GoRoute(
        path: RouteNames.panelOnlyAccount,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const PanelOnlyAccountView()),
      ),

      // Teléfono vinculado de un menor de 13 (Fase 3b). La pantalla de
      // vinculación es pública para quien no tiene sesión; el resto solo lo abre
      // la sesión de un dispositivo (ver `device_route_policy.dart`).
      GoRoute(
        path: RouteNames.devicePair,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const PairDeviceView()),
      ),
      GoRoute(
        path: RouteNames.deviceLegalBlock,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const DeviceLegalBlockView()),
      ),
      GoRoute(
        path: RouteNames.deviceRegistrationPending,
        pageBuilder: (context, state) => _sharedAxisBuild(
            context, state, const DeviceRegistrationPendingView()),
      ),

      // Liberación por mayoría de edad (Fase 4). El router solo las deja abrir a
      // un adulto liberado (`release_route_policy.dart`); `/adult-claim` es
      // pública.
      GoRoute(
        path: RouteNames.release,
        pageBuilder: (context, state) =>
            _slideUpBuild(context, state, const ReleaseView()),
      ),
      // `/release/frozen` es un alias: la misma pantalla con el aviso de pausa.
      GoRoute(
        path: RouteNames.releaseFrozen,
        pageBuilder: (context, state) =>
            _slideUpBuild(context, state, const ReleaseView()),
      ),
      GoRoute(
        path: RouteNames.adultClaim,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const AdultClaimView()),
      ),

      // Gate de aceptación legal (fuera del shell, no es ruta pública).
      GoRoute(
        path: RouteNames.legalAcceptance,
        pageBuilder: (context, state) =>
            _slideUpBuild(context, state, const LegalAcceptanceView()),
      ),

      // Shell con navegación adaptativa (bottom bar en phones, rail en tablets).
      //
      // StatefulShellRoute.indexedStack preserves the widget tree of every
      // branch across tab switches, so autoDispose providers are NOT disposed
      // when the user switches tabs. Each StatefulShellBranch gets its own
      // Navigator stack that survives as long as the shell is alive.
      //
      // The four primary nav-bar tabs are modelled as individual branches.
      // Quick-access modules are dashboard drill-ins pushed onto its branch.
      StatefulShellRoute.indexedStack(
        // go_router 17 notifies root observers (PostHog) of shell navigations
        // by default; keep the previous behaviour (no extra screen events).
        notifyRootObserver: false,
        builder: (context, state, navigationShell) =>
            _MainShell(navigationShell: navigationShell),
        branches: [
          // Mantener sólo las 4 tabs primarias como branches preservadas.
          // Los módulos quick-access viven en el branch Dashboard para no
          // retener 18 Navigators/árboles extra después de visitarlos.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.homeDashboard,
                pageBuilder: (context, state) =>
                    _fadeThroughBuild(context, state, const DashboardView()),
              ),

              // Quick-access modules: shell-visible, but not branch-preserved.
              GoRoute(
                path: RouteNames.homeMembers,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  MembersView(
                    initialMode: membersInitialModeForTab(
                      state.uri.queryParameters['tab'],
                    ),
                  ),
                ),
              ),
              GoRoute(
                path: RouteNames.homeClub,
                pageBuilder: (context, state) =>
                    _sharedAxisBuild(context, state, const ClubView()),
              ),
              GoRoute(
                path: RouteNames.homeEvidences,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  const _EvidenceFolderShell(),
                ),
              ),
              GoRoute(
                path: RouteNames.homeFinances,
                pageBuilder: (context, state) =>
                    _sharedAxisBuild(context, state, const FinancesView()),
              ),
              GoRoute(
                path: RouteNames.homeUnits,
                pageBuilder: (context, state) =>
                    _sharedAxisBuild(context, state, const UnitsListView()),
              ),
              GoRoute(
                path: RouteNames.homeGroupedClass,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  const TeachingScopeView(),
                ),
              ),
              GoRoute(
                path: RouteNames.homeInsurance,
                pageBuilder: (context, state) =>
                    _sharedAxisBuild(context, state, const InsuranceView()),
              ),
              GoRoute(
                path: RouteNames.homeInsuranceIssue,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  const IssueInsuranceView(),
                ),
              ),
              GoRoute(
                path: RouteNames.homeInsuranceReassign,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  ReassignInsuranceView(
                    assignmentId: int.tryParse(
                      state.uri.queryParameters['assignment_id'] ?? '',
                    ),
                  ),
                ),
              ),
              GoRoute(
                path: RouteNames.homeInsurancePerson,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  InsurancePersonView(userId: state.pathParameters['userId']!),
                ),
              ),
              GoRoute(
                path: RouteNames.homeInventory,
                pageBuilder: (context, state) =>
                    _sharedAxisBuild(context, state, const InventoryView()),
              ),
              GoRoute(
                path: RouteNames.homeResources,
                pageBuilder: (context, state) =>
                    _sharedAxisBuild(context, state, const ResourcesView()),
              ),
              GoRoute(
                path: RouteNames.homeHonors,
                pageBuilder: (context, state) => _fadeThroughBuild(
                  context,
                  state,
                  const HonorReviewRefresher(child: HonorsCatalogView()),
                ),
              ),
              GoRoute(
                path: RouteNames.homeCertifications,
                pageBuilder: (context, state) => _fadeThroughBuild(
                  context,
                  state,
                  const CertificationsListView(),
                ),
              ),
              GoRoute(
                path: RouteNames.homeCamporees,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  const CamporeesListView(),
                ),
              ),
              GoRoute(
                path: RouteNames.homeAchievements,
                pageBuilder: (context, state) =>
                    _fadeThroughBuild(context, state, const AchievementsView()),
              ),
              GoRoute(
                path: RouteNames.homeMasterHonors,
                pageBuilder: (context, state) =>
                    _fadeThroughBuild(context, state, const MasterHonorsView()),
              ),
              GoRoute(
                path: RouteNames.homeMyRanking,
                pageBuilder: (context, state) =>
                    _fadeThroughBuild(context, state, const MyRankingScreen()),
              ),
              GoRoute(
                path: RouteNames.homeClubRankings,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  const ClubRankingsScreen(),
                ),
              ),
              GoRoute(
                path: RouteNames.homeMaterials,
                pageBuilder: (context, state) =>
                    _sharedAxisBuild(context, state, const OrderHistoryView()),
              ),
              GoRoute(
                path: RouteNames.sectionInvestiture,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  const SectionInvestitureView(),
                ),
              ),
              GoRoute(
                path: RouteNames.sectionInvestitureHistory,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  SectionInvestitureHistoryView(
                    initialTab: state.uri.queryParameters['tab'] == 'yearbook'
                        ? HistoryTab.yearbook
                        : HistoryTab.history,
                  ),
                ),
              ),
              GoRoute(
                path: RouteNames.homeReports,
                pageBuilder: (context, state) => _sharedAxisBuild(
                  context,
                  state,
                  const MonthlyReportsVisibleListView(),
                ),
              ),
            ],
          ),

          // ── Branch 1: Clases ─────────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.homeClasses,
                pageBuilder: (context, state) =>
                    _fadeThroughBuild(context, state, const ClassesTabsView()),
                routes: [
                  // «Clases por club» (informativa), desde Mis Clases.
                  GoRoute(
                    path: 'catalog',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const ClassCatalogView(),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // ── Branch 2: Actividades ────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.homeActivities,
                pageBuilder: (context, state) => _fadeThroughBuild(
                  context,
                  state,
                  const ActivitiesListView(),
                ),
              ),
            ],
          ),

          // ── Branch 3: Perfil ─────────────────────────────────────────────
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.homeProfile,
                pageBuilder: (context, state) =>
                    _fadeThroughBuild(context, state, const ProfileView()),
              ),
            ],
          ),

          // ── Branch 4: Coordinación ───────────────────────────────────────
          // Appended last so existing branch indexes (0-3) stay stable; its
          // nav item is placed before Profile in [_navItemsConfig].
          // The evidence DETAIL route is intentionally NOT nested here: it is
          // a top-level route (below) so it covers the nav bar and its bottom
          // action bar sits in the thumb zone.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.coordinator,
                pageBuilder: (context, state) => _fadeThroughBuild(
                  context,
                  state,
                  const CoordinatorHubView(),
                ),
                routes: [
                  GoRoute(
                    path: 'evidence-review',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const EvidenceReviewListView(),
                    ),
                  ),
                  GoRoute(
                    path: 'clubs',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const CoordinatorClubsListView(),
                    ),
                  ),
                  GoRoute(
                    path: 'sla',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const SLADashboardView(),
                    ),
                  ),
                  GoRoute(
                    path: 'reports',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const CoordinatorReportsView(),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // ── Branch 5: Supervisión ────────────────────────────────────────
          // Territorial supervision (Union / Division). Appended last so the
          // branch indexes 0-4 stay stable.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.supervision,
                pageBuilder: (context, state) => _fadeThroughBuild(
                  context,
                  state,
                  const SupervisionHubView(),
                ),
                routes: [
                  GoRoute(
                    path: 'enrollments',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const SupervisionEnrollmentsView(),
                    ),
                  ),
                  GoRoute(
                    path: 'requests',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const SupervisionRequestsView(),
                    ),
                  ),
                  // Drill-down pushes the same path with the id of the level
                  // below in the query; the server checks it.
                  GoRoute(
                    path: 'operations',
                    pageBuilder: (context, state) {
                      final query = state.uri.queryParameters;
                      return _sharedAxisBuild(
                        context,
                        state,
                        SupervisionOperationsView(
                          query: SupervisionOperationsQuery(
                            divisionId:
                                int.tryParse(query['division_id'] ?? ''),
                            unionId: int.tryParse(query['union_id'] ?? ''),
                            localFieldId:
                                int.tryParse(query['local_field_id'] ?? ''),
                          ),
                        ),
                      );
                    },
                  ),
                  GoRoute(
                    path: 'reports',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const SupervisionReportsView(),
                    ),
                  ),
                  GoRoute(
                    path: 'annual-progress',
                    pageBuilder: (context, state) {
                      final query = state.uri.queryParameters;
                      return _sharedAxisBuild(
                        context,
                        state,
                        SupervisionAnnualProgressView(
                          unionId: int.tryParse(query['union_id'] ?? ''),
                          localFieldId:
                              int.tryParse(query['local_field_id'] ?? ''),
                        ),
                      );
                    },
                  ),
                  GoRoute(
                    path: 'folders',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const SupervisionFoldersView(),
                    ),
                    routes: [
                      GoRoute(
                        path: ':folderId',
                        pageBuilder: (context, state) => _sharedAxisBuild(
                          context,
                          state,
                          SupervisionFolderDetailView(
                            folderId: state.pathParameters['folderId']!,
                          ),
                        ),
                        routes: [
                          GoRoute(
                            path: 'sections/:sectionId',
                            pageBuilder: (context, state) => _sharedAxisBuild(
                              context,
                              state,
                              SupervisionFolderSectionView(
                                folderId: state.pathParameters['folderId']!,
                                sectionId: state.pathParameters['sectionId']!,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'clubs',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const SupervisionClubsView(),
                    ),
                    routes: [
                      GoRoute(
                        path: ':clubId',
                        pageBuilder: (context, state) => _sharedAxisBuild(
                          context,
                          state,
                          SupervisionClubDetailView(
                            clubId: state.pathParameters['clubId']!,
                          ),
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'union-camporees',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      const SupervisionUnionCamporeesView(),
                    ),
                    routes: [
                      GoRoute(
                        path: ':camporeeId/approvals',
                        pageBuilder: (context, state) => _sharedAxisBuild(
                          context,
                          state,
                          SupervisionCamporeeApprovalsView(
                            camporeeId: state.pathParameters['camporeeId']!,
                          ),
                        ),
                      ),
                      GoRoute(
                        path: ':camporeeId/orders',
                        pageBuilder: (context, state) => _sharedAxisBuild(
                          context,
                          state,
                          SupervisionCamporeeOrdersView(
                            camporeeId: state.pathParameters['camporeeId']!,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),

          // ── Branch 6: Clubes del pastor ──────────────────────────────────
          // Read-only clubs of a club-less pastor's districts. Appended last
          // so the branch indexes 0-5 stay stable. Reuses the supervision
          // views; the route-level redirect keeps everyone else out.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.pastorClubs,
                redirect: (context, state) =>
                    isPastorWithoutClub(ref.read(authNotifierProvider).value)
                        ? null
                        : RouteNames.homeDashboard,
                pageBuilder: (context, state) => _fadeThroughBuild(
                  context,
                  state,
                  const SupervisionClubsView(
                    detailPath: RouteNames.pastorClubDetail,
                    emptyBodyKey: 'pastor.clubs.empty_body',
                  ),
                ),
                routes: [
                  GoRoute(
                    path: ':clubId',
                    pageBuilder: (context, state) => _sharedAxisBuild(
                      context,
                      state,
                      SupervisionClubDetailView(
                        clubId: state.pathParameters['clubId']!,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),

      // Información médica del usuario
      GoRoute(
        path: RouteNames.homeMedicalInfo,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const MedicalInfoView()),
      ),

      // Detalle de club
      GoRoute(
        path: RouteNames.clubDetail,
        pageBuilder: (context, state) {
          final clubId = state.pathParameters['clubId']!;
          return _sharedAxisBuild(
            context,
            state,
            ClubDetailView(clubId: clubId),
          );
        },
      ),

      // Detalle de actividad. El widget de inicio navega aquí al tocarlo.
      GoRoute(
        path: RouteNames.activityDetail,
        pageBuilder: (context, state) {
          final activityId =
              int.tryParse(state.pathParameters['activityId'] ?? '') ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            ActivityDetailView(activityId: activityId),
          );
        },
      ),

      // Detalle de clase
      GoRoute(
        path: RouteNames.classDetail,
        pageBuilder: (context, state) {
          final classIdStr = state.pathParameters['classId']!;
          final classId = int.tryParse(classIdStr) ?? 0;
          final enrollmentId = int.tryParse(
            state.uri.queryParameters['enrollmentId'] ?? '',
          );
          final targetUserId = state.uri.queryParameters['targetUserId'];
          return _sharedAxisBuild(
            context,
            state,
            ClassDetailWithProgressView(
              classId: classId,
              enrollmentId: enrollmentId,
              targetUserId: targetUserId,
            ),
          );
        },
      ),

      // Módulo de una clase: sus requisitos agrupados por estado.
      GoRoute(
        path: RouteNames.classModule,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          ClassModuleView(
            classId: int.tryParse(state.pathParameters['classId'] ?? '') ?? 0,
            moduleId: int.tryParse(state.pathParameters['moduleId'] ?? '') ?? 0,
            enrollmentId:
                int.tryParse(state.uri.queryParameters['enrollmentId'] ?? ''),
            targetUserId: state.uri.queryParameters['targetUserId'],
          ),
        ),
      ),

      // Clase agrupada: del listado de clases a un requisito de un miembro.
      // Rutas hermanas de `homeGroupedClass` (pantalla completa, sin la barra
      // inferior); el redirect les aplica el gate de 'app-grouped-class'.
      GoRoute(
        path: RouteNames.homeGroupedClassAssign,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          GroupedClassAssignRouteView(
            yearId: _intQuery(state, 'yearId'),
          ),
        ),
      ),
      GoRoute(
        path: RouteNames.homeGroupedClassClass,
        pageBuilder: (context, state) {
          final classId =
              int.tryParse(state.pathParameters['classId'] ?? '') ?? 0;
          final yearId = _intQuery(state, 'yearId');
          final className = state.uri.queryParameters['className'];
          return _sharedAxisBuild(
            context,
            state,
            GroupedClassContextGate(
              clubId: _intQuery(state, 'clubId'),
              sectionId: _intQuery(state, 'sectionId'),
              builder: (clubId, sectionId) => ClassMembersProgressView(
                clubId: clubId,
                sectionId: sectionId,
                classId: classId,
                className: className,
                yearId: yearId,
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: RouteNames.homeGroupedClassMember,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          MemberProgressView(
            classId: int.tryParse(state.pathParameters['classId'] ?? '') ?? 0,
            userId: state.pathParameters['userId'] ?? '',
            enrollmentId: _intQuery(state, 'enrollmentId'),
            clubId: _intQuery(state, 'clubId'),
            sectionId: _intQuery(state, 'sectionId'),
            yearId: _intQuery(state, 'yearId'),
            className: state.uri.queryParameters['className'],
            memberName: state.uri.queryParameters['memberName'],
          ),
        ),
      ),
      GoRoute(
        path: RouteNames.homeGroupedClassRequirement,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          RequirementDetailRouteView(
            classId: int.tryParse(state.pathParameters['classId'] ?? '') ?? 0,
            userId: state.pathParameters['userId'] ?? '',
            requirementId:
                int.tryParse(state.pathParameters['requirementId'] ?? '') ?? 0,
            enrollmentId: _intQuery(state, 'enrollmentId'),
            memberName: state.uri.queryParameters['memberName'],
          ),
        ),
      ),

      // Detalle de honor
      // The caller may pass the already-loaded Honor object as state.extra
      // to avoid re-fetching the full catalog on every open.
      GoRoute(
        path: RouteNames.honorDetail,
        pageBuilder: (context, state) {
          final honorIdStr = state.pathParameters['honorId']!;
          final honorId = int.tryParse(honorIdStr) ?? 0;
          final initialHonor =
              state.extra is Honor ? state.extra as Honor : null;
          return _sharedAxisBuild(
            context,
            state,
            HonorReviewRefresher(
                child: HonorDetailView(
                    honorId: honorId, initialHonor: initialHonor)),
          );
        },
      ),

      // Evidencia de honor (especialidad inscrita)
      GoRoute(
        path: RouteNames.honorEvidence,
        pageBuilder: (context, state) {
          final honorId = int.tryParse(state.pathParameters['honorId']!) ?? 0;
          final userHonorId =
              int.tryParse(state.pathParameters['userHonorId']!) ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            HonorReviewRefresher(
                child: HonorEvidenceView(
                    honorId: honorId, userHonorId: userHonorId)),
          );
        },
      ),

      // Celebración de honor completado
      GoRoute(
        path: RouteNames.honorCompletion,
        pageBuilder: (context, state) {
          final honorId = int.tryParse(state.pathParameters['honorId']!) ?? 0;
          final userHonorId =
              int.tryParse(state.pathParameters['userHonorId']!) ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            HonorCompletionView(honorId: honorId, userHonorId: userHonorId),
          );
        },
      ),

      // Requisitos de honor — checklist de progreso por requisito
      GoRoute(
        path: RouteNames.honorRequirements,
        pageBuilder: (context, state) {
          final honorId = int.tryParse(state.pathParameters['honorId']!) ?? 0;
          final userHonorId =
              int.tryParse(state.pathParameters['userHonorId']!) ?? 0;
          final honorName = state.uri.queryParameters['name'] ??
              tr('router.honor_requirements.default_title');
          return _sharedAxisBuild(
            context,
            state,
            HonorReviewRefresher(
                child: HonorRequirementsView(
              honorId: honorId,
              userHonorId: userHonorId,
              honorName: honorName,
            )),
          );
        },
      ),

      // Pantalla de la certificación: inscrita (clon de la clase) o disponible.
      GoRoute(
        path: RouteNames.certificationDetail,
        pageBuilder: (context, state) {
          final certificationId =
              int.tryParse(state.pathParameters['certificationId'] ?? '') ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            CertificationView(certificationId: certificationId),
          );
        },
      ),

      // Enlaces viejos al progreso de una certificación: la pantalla de la
      // certificación ya muestra el progreso.
      GoRoute(
        path: RouteNames.certificationProgress,
        redirect: (context, state) => RouteNames.certificationDetailPath(
          state.pathParameters['certificationId'] ?? '',
        ),
      ),

      // Módulo de una certificación: sus requisitos agrupados por estado.
      GoRoute(
        path: RouteNames.certificationModule,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          CertificationModuleView(
            certificationId:
                int.tryParse(state.pathParameters['certificationId'] ?? '') ??
                    0,
            moduleId: int.tryParse(state.pathParameters['moduleId'] ?? '') ?? 0,
          ),
        ),
      ),

      // Detalle de requisito (sección) de certificación — ejecución (Fase 5)
      GoRoute(
        path: RouteNames.certificationRequirementDetail,
        pageBuilder: (context, state) {
          final certificationId =
              int.tryParse(state.pathParameters['certificationId']!) ?? 0;
          final sectionId =
              int.tryParse(state.pathParameters['sectionId']!) ?? 0;
          final enrollmentId = int.tryParse(
                state.uri.queryParameters['enrollmentId'] ?? '',
              ) ??
              0;
          return _sharedAxisBuild(
            context,
            state,
            CertificationRequirementDetailView(
              certificationId: certificationId,
              sectionId: sectionId,
              enrollmentId: enrollmentId,
            ),
          );
        },
      ),

      // Cierre de certificación — comprobante de junta + envío final (Fase 5)
      GoRoute(
        path: RouteNames.certificationCloseout,
        pageBuilder: (context, state) {
          final certificationId =
              int.tryParse(state.pathParameters['certificationId']!) ?? 0;
          final enrollmentId = int.tryParse(
                state.uri.queryParameters['enrollmentId'] ?? '',
              ) ??
              0;
          final certificationName = state.uri.queryParameters['name'];
          return _sharedAxisBuild(
            context,
            state,
            CertificationCloseoutView(
              certificationId: certificationId,
              enrollmentId: enrollmentId,
              certificationName: certificationName,
            ),
          );
        },
      ),

      // Estado de investidura de la propia persona (investidura por autorización)
      GoRoute(
        path: RouteNames.ownInvestiture,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          const OwnInvestitureView(),
        ),
      ),

      // Autorizador de investiduras (pastor, director-lf, assistant-lf).
      GoRoute(
        path: RouteNames.investitureAuthorize,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          const AuthorizerRequestsView(),
        ),
      ),
      GoRoute(
        path: RouteNames.investitureAuthorizeDetail,
        pageBuilder: (context, state) {
          final requestId = state.pathParameters['requestId']!;
          return _sharedAxisBuild(
            context,
            state,
            AuthorizerRequestDetailView(requestId: requestId),
          );
        },
      ),

      // Constancias de servicio (consejería). Las estáticas van antes de la
      // paramétrica. «Mis constancias» y la subida son de la propia cuenta de
      // adulto; la cola de revisión pide `service_credentials.review` (la
      // vista lo comprueba y el servidor filtra por alcance).
      GoRoute(
        path: RouteNames.serviceCredentials,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const MyServiceCredentialsView()),
      ),
      GoRoute(
        path: RouteNames.serviceCredentialsNew,
        pageBuilder: (context, state) => _sharedAxisBuild(
            context, state, const ServiceCredentialUploadView()),
      ),
      GoRoute(
        path: RouteNames.serviceCredentialsReview,
        pageBuilder: (context, state) => _sharedAxisBuild(
            context, state, const ServiceCredentialReviewQueueView()),
      ),
      GoRoute(
        path: RouteNames.serviceCredentialsReviewDetail,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          ServiceCredentialReviewDetailView(
            id: state.pathParameters['credentialId']!,
          ),
        ),
      ),

      // Carga masiva por certificado OCR (member flow).
      //
      // TODO(certificate-import-entrypoint): conectar el acceso visible desde
      // el módulo de evidencias/progreso cuando producto defina el punto exacto.
      // Por ahora dejamos rutas profundas estables sin tocar la navegación
      // principal ni romper el shell existente.
      GoRoute(
        path: RouteNames.certificateImportUpload,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          const CertificateImportUploadRouteView(),
        ),
      ),
      GoRoute(
        path: RouteNames.certificateImportReview,
        pageBuilder: (context, state) {
          final batchId = state.pathParameters['batchId']!;
          return _sharedAxisBuild(
            context,
            state,
            CertificateImportReviewRouteView(
              batchId: batchId,
              localPath: state.extra is String ? state.extra as String : null,
            ),
          );
        },
      ),
      GoRoute(
        path: RouteNames.certificateImportStatus,
        pageBuilder: (context, state) {
          final batchId = state.pathParameters['batchId']!;
          return _sharedAxisBuild(
            context,
            state,
            CertificateImportStatusRouteView(batchId: batchId),
          );
        },
      ),
      GoRoute(
        // Keyed by batch and file, never by item: it must open without rows.
        path: RouteNames.certificateImportProof,
        pageBuilder: (context, state) {
          return fadeThroughPage<void>(
            key: state.pageKey,
            fullscreenDialog: true,
            child: CertificateProofViewer.fromRouteState(state),
          );
        },
      ),

      // Static judge inbox before `/camporee/:camporeeId` so it cannot be
      // parsed as a camporee id. Path is `/judge-assignments`, not nested.
      GoRoute(
        path: RouteNames.camporeeJudgeAssignments,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          const JudgeAssignmentsView(),
        ),
      ),

      // Detalle de camporee
      GoRoute(
        path: RouteNames.camporeeDetail,
        pageBuilder: (context, state) {
          final camporeeIdStr = state.pathParameters['camporeeId']!;
          final camporeeId = int.tryParse(camporeeIdStr) ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            CamporeeDetailView(camporeeId: camporeeId),
          );
        },
      ),

      // Miembros de un camporee
      GoRoute(
        path: RouteNames.camporeeMembers,
        pageBuilder: (context, state) {
          final camporeeIdStr = state.pathParameters['camporeeId']!;
          final camporeeId = int.tryParse(camporeeIdStr) ?? 0;
          final camporeeName = state.uri.queryParameters['name'] ??
              tr('router.camporee_members.default_name');
          return _sharedAxisBuild(
            context,
            state,
            CamporeeMembersView(
              camporeeId: camporeeId,
              camporeeName: camporeeName,
            ),
          );
        },
      ),

      // Captura de puntaje por rúbrica para juez principal
      GoRoute(
        path: RouteNames.camporeeJudgeScoreEntry,
        pageBuilder: (context, state) {
          final eventId = int.tryParse(state.pathParameters['eventId']!) ?? 0;
          final clubSectionId =
              int.tryParse(state.pathParameters['clubSectionId']!) ?? 0;
          final eventTitle = state.uri.queryParameters['eventTitle'];
          final clubLabel = state.uri.queryParameters['clubLabel'];
          return _sharedAxisBuild(
            context,
            state,
            JudgeScoreEntryView(
              eventId: eventId,
              clubSectionId: clubSectionId,
              eventTitle: eventTitle,
              clubLabel: clubLabel,
            ),
          );
        },
      ),

      // Lista de solicitudes de traslado
      GoRoute(
        path: RouteNames.transferRequests,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const TransferRequestsView()),
      ),

      // Detalle de solicitud de traslado
      GoRoute(
        path: RouteNames.transferRequestDetailRoute,
        pageBuilder: (context, state) {
          final requestId = state.pathParameters['requestId']!;
          return _sharedAxisBuild(
            context,
            state,
            TransferRequestDetailView(requestId: requestId),
          );
        },
      ),

      // Registrar miembro en camporee
      GoRoute(
        path: RouteNames.camporeeRegisterMember,
        pageBuilder: (context, state) {
          final camporeeIdStr = state.pathParameters['camporeeId']!;
          final camporeeId = int.tryParse(camporeeIdStr) ?? 0;
          return _slideUpBuild(
            context,
            state,
            CamporeeRegisterMemberView(camporeeId: camporeeId),
          );
        },
      ),

      // Pedidos de mercancía — captura y consolidado (más específicos primero)
      GoRoute(
        path: RouteNames.camporeeOrdersCapture,
        pageBuilder: (context, state) {
          final camporeeId =
              int.tryParse(state.pathParameters['camporeeId']!) ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            CamporeeMemberOrderView(
              camporeeId: camporeeId,
              camporeeType: camporeeKindFromQuery(
                state.uri.queryParameters['type'],
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: RouteNames.camporeeOrdersReview,
        pageBuilder: (context, state) {
          final camporeeId =
              int.tryParse(state.pathParameters['camporeeId']!) ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            CamporeeOrderReviewView(
              camporeeId: camporeeId,
              camporeeType: camporeeKindFromQuery(
                state.uri.queryParameters['type'],
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: RouteNames.camporeeOrders,
        pageBuilder: (context, state) {
          final camporeeId =
              int.tryParse(state.pathParameters['camporeeId']!) ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            CamporeeOrderCatalogView(
              camporeeId: camporeeId,
              camporeeType: camporeeKindFromQuery(
                state.uri.queryParameters['type'],
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: RouteNames.camporeeSupplies,
        pageBuilder: (context, state) {
          final camporeeId =
              int.tryParse(state.pathParameters['camporeeId']!) ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            CamporeeSupplyPlanView(
              camporeeId: camporeeId,
              camporeeType: camporeeKindFromQuery(
                state.uri.queryParameters['type'],
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: RouteNames.camporeeOrderDetail,
        pageBuilder: (context, state) {
          final orderId = state.pathParameters['orderId']!;
          return _sharedAxisBuild(
            context,
            state,
            CamporeeOrderDetailView(orderId: orderId),
          );
        },
      ),

      // Pagos de un miembro en un camporee
      GoRoute(
        path: RouteNames.camporeePayments,
        pageBuilder: (context, state) {
          final camporeeId =
              int.tryParse(state.pathParameters['camporeeId']!) ?? 0;
          final memberId = state.pathParameters['memberId']!;
          final memberName = state.uri.queryParameters['name'];
          return _sharedAxisBuild(
            context,
            state,
            CamporeePaymentsView(
              camporeeId: camporeeId,
              memberId: memberId,
              memberName: memberName,
            ),
          );
        },
      ),

      // Órdenes de pago territoriales — lista
      GoRoute(
        path: RouteNames.paymentOrders,
        pageBuilder: (context, state) {
          final purposeParam = state.uri.queryParameters['purpose'];
          final camporeeIdParam = state.uri.queryParameters['camporee_id'];
          return _sharedAxisBuild(
            context,
            state,
            PaymentOrdersView(
              purpose: purposeParam == null
                  ? null
                  : PaymentOrderPurposeApi.fromApi(purposeParam),
              camporeeId: camporeeIdParam == null
                  ? null
                  : int.tryParse(camporeeIdParam),
            ),
          );
        },
      ),

      // Órdenes de pago — emitir orden de seguro. Enlace antiguo: el flujo
      // vive ahora en el módulo de Seguros.
      GoRoute(
        path: RouteNames.paymentOrderIssueInsurance,
        redirect: (context, state) => RouteNames.homeInsuranceIssue,
      ),

      // Órdenes de pago — detalle
      GoRoute(
        path: RouteNames.paymentOrderDetail,
        pageBuilder: (context, state) {
          final orderId = state.pathParameters['orderId']!;
          return _sharedAxisBuild(
            context,
            state,
            PaymentOrderDetailView(orderId: orderId),
          );
        },
      ),

      // Órdenes de pago — emitir orden de camporee (local o de unión vía
      // ?type=union; en ambos casos cobra el Campo Local del emisor)
      GoRoute(
        path: RouteNames.camporeeIssuePaymentOrder,
        pageBuilder: (context, state) {
          final camporeeId =
              int.tryParse(state.pathParameters['camporeeId']!) ?? 0;
          final camporeeType =
              state.uri.queryParameters['type'] == 'union' ? 'union' : 'local';
          return _sharedAxisBuild(
            context,
            state,
            IssuePaymentOrderView(
              camporeeId: camporeeId,
              camporeeType: camporeeType,
            ),
          );
        },
      ),

      // Lista de informes mensuales de un enrollment
      GoRoute(
        path: RouteNames.monthlyReports,
        pageBuilder: (context, state) {
          final enrollmentId = state.pathParameters['enrollmentId']!;
          return _sharedAxisBuild(
            context,
            state,
            MonthlyReportsListView(enrollmentId: enrollmentId),
          );
        },
      ),

      // Detalle de informe mensual
      GoRoute(
        path: RouteNames.monthlyReportDetail,
        pageBuilder: (context, state) {
          final reportId = state.pathParameters['reportId']!;
          return _sharedAxisBuild(
            context,
            state,
            MonthlyReportDetailView(reportId: reportId),
          );
        },
      ),

      // Asignaciones de rol
      GoRoute(
        path: RouteNames.roleAssignments,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const RoleAssignmentsView()),
      ),

      // Coordinador: fichas de consentimiento por verificar. Top-level (fuera
      // del shell), pantalla completa sobre la barra de navegación. No choca con
      // los hijos del tab (`evidence-review`, `clubs`, `sla`, `reports`).
      GoRoute(
        path: RouteNames.coordinatorConsentReview,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const ConsentReviewView()),
      ),

      // Coordinador: detalle de evidencia. Top-level (fuera del shell) a
      // propósito: pantalla completa sobre la barra de navegación. Para
      // `/coordinator/evidence-review/:type/:id` go_router no confunde esta
      // ruta con el hijo `evidence-review` del tab (ese solo hace match exacto
      // de `/coordinator/evidence-review`; con más segmentos cae a esta).
      GoRoute(
        path: RouteNames.coordinatorEvidenceReviewDetailRoute,
        pageBuilder: (context, state) {
          final typeStr = state.pathParameters['type'] ?? 'folder';
          final id = state.pathParameters['id'] ?? '';
          final type = EvidenceReviewType.fromString(typeStr);
          return _sharedAxisBuild(
            context,
            state,
            EvidenceReviewDetailView(type: type, id: id),
          );
        },
      ),

      // Bandeja de notificaciones
      GoRoute(
        path: RouteNames.notificationsInbox,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const NotificationsInboxView()),
      ),

      // Acceso restringido: destino del guard de rutas por catálogo.
      GoRoute(
        path: RouteNames.accessDenied,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const AccessDeniedView()),
      ),

      // Miembro del Mes — Historial
      GoRoute(
        path: RouteNames.memberOfMonthHistory,
        pageBuilder: (context, state) {
          final clubId =
              int.tryParse(state.pathParameters['clubId'] ?? '') ?? 0;
          final sectionId =
              int.tryParse(state.pathParameters['sectionId'] ?? '') ?? 0;
          return _sharedAxisBuild(
            context,
            state,
            MemberOfMonthHistoryView(clubId: clubId, sectionId: sectionId),
          );
        },
      ),

      // Detalle de logro (deep-link desde notificación push)
      // Opens the achievements list; the UI can scroll to the specific item.
      GoRoute(
        path: RouteNames.achievementDetail,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const AchievementsView()),
      ),

      // Ranking de sección — drill-down fuera del shell (push).
      // Recibe el sectionId como path param para evitar dependencia de contexto.
      GoRoute(
        path: RouteNames.sectionRanking,
        pageBuilder: (context, state) {
          final sectionIdStr = state.pathParameters['sectionId'];
          final sectionId = int.tryParse(sectionIdStr ?? '');
          if (sectionId == null) {
            return _sharedAxisBuild(
              context,
              state,
              const Scaffold(body: Center(child: Text('Sección inválida'))),
            );
          }
          return _sharedAxisBuild(
            context,
            state,
            SectionRankingScreen(sectionId: sectionId),
          );
        },
      ),

      // Desglose de puntaje de un miembro — drill-down desde MyRankingScreen o
      // SectionRankingScreen. Recibe enrollmentId como path param e yearId como
      // query param para construir el request sin dependencia de contexto.
      GoRoute(
        path: RouteNames.memberBreakdown,
        pageBuilder: (context, state) {
          final enrollmentIdStr = state.pathParameters['enrollmentId'];
          final yearIdStr = state.uri.queryParameters['year_id'];
          final enrollmentId = int.tryParse(enrollmentIdStr ?? '');
          final yearId = int.tryParse(yearIdStr ?? '');
          if (enrollmentId == null || yearId == null) {
            return _sharedAxisBuild(
              context,
              state,
              const Scaffold(
                body: Center(child: Text('Parámetros de desglose inválidos')),
              ),
            );
          }
          return _sharedAxisBuild(
            context,
            state,
            MemberBreakdownScreen(enrollmentId: enrollmentId, yearId: yearId),
          );
        },
      ),

      // Soporte / Ayuda — hub principal
      GoRoute(
        path: SupportView.routeName,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const SupportView()),
      ),

      // Soporte — FAQ
      GoRoute(
        path: FaqView.routeName,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const FaqView()),
      ),

      // Soporte — Contacto

      // Soporte — Reportar problema
      GoRoute(
        path: ReportProblemView.routeName,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const ReportProblemView()),
      ),

      // Materiales — catálogo de "Nuevo pedido" (push, fuera del shell)
      GoRoute(
        path: RouteNames.materialsCatalog,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const CatalogView()),
      ),

      // Materiales — enlace antiguo a un producto: abre el catálogo con su hoja
      GoRoute(
        path: RouteNames.materialsProductDetail,
        pageBuilder: (context, state) {
          final productId = state.pathParameters['id']!;
          return _sharedAxisBuild(
            context,
            state,
            CatalogView(openProductId: productId),
          );
        },
      ),

      // Materiales — carrito (push, fuera del shell)
      GoRoute(
        path: RouteNames.materialsCart,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const CartView()),
      ),

      // Materiales — el resumen se fundió con el carrito ("Tu pedido")
      GoRoute(
        path: RouteNames.materialsSummary,
        redirect: (context, state) => RouteNames.materialsCart,
      ),

      // Materiales — el historial es ahora la entrada "Pedidos"
      GoRoute(
        path: RouteNames.materialsHistory,
        redirect: (context, state) => RouteNames.homeMaterials,
      ),

      // Materiales — detalle de orden por folio o ID (push, fuera del shell)
      GoRoute(
        path: RouteNames.materialsOrderDetailRoute,
        pageBuilder: (context, state) {
          final folioOrId = state.pathParameters['folio']!;
          return _sharedAxisBuild(
            context,
            state,
            OrderReviewView(folioOrId: folioOrId),
          );
        },
      ),

      // Materiales — enlace antiguo de pago: abre el pedido con la hoja de pago
      GoRoute(
        path: RouteNames.materialsOrderPaymentRoute,
        pageBuilder: (context, state) {
          final folioOrId = state.pathParameters['folio']!;
          return _sharedAxisBuild(
            context,
            state,
            OrderReviewView(folioOrId: folioOrId, showPaymentOnOpen: true),
          );
        },
      ),

      // Materiales — subir comprobante de pago (push, fuera del shell)
      GoRoute(
        path: RouteNames.materialsOrderReceiptRoute,
        pageBuilder: (context, state) {
          final folioOrId = state.pathParameters['folio']!;
          return _sharedAxisBuild(
            context,
            state,
            UploadReceiptView(folioOrId: folioOrId),
          );
        },
      ),

      // Mi familia: menores a cargo del tutor. Las rutas estáticas van antes de
      // la paramétrica. Mientras se actúa por un menor el redirect las bloquea.
      GoRoute(
        path: RouteNames.family,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const FamilyView()),
      ),
      GoRoute(
        path: RouteNames.familyAdd,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const AddDependentView()),
      ),
      GoRoute(
        path: RouteNames.familyLink,
        pageBuilder: (context, state) =>
            _sharedAxisBuild(context, state, const RedeemLinkCodeView()),
      ),
      GoRoute(
        path: RouteNames.familyReleased,
        pageBuilder: (context, state) => _sharedAxisBuild(
            context, state, const GuardianReleasedHistoryView()),
      ),
      GoRoute(
        path: RouteNames.familyDetail,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          DependentDetailView(
              dependentId: state.pathParameters['dependentId']!),
        ),
      ),
      GoRoute(
        path: RouteNames.familyTeenLogin,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          EnableTeenLoginWizard(
              dependentId: state.pathParameters['dependentId']!),
        ),
      ),
      GoRoute(
        path: RouteNames.familyPairDevice,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          PairingQrView(dependentId: state.pathParameters['dependentId']!),
        ),
      ),
      GoRoute(
        path: RouteNames.familySummary,
        pageBuilder: (context, state) => _sharedAxisBuild(
          context,
          state,
          GuardianSummaryView(
              dependentId: state.pathParameters['dependentId']!),
        ),
      ),
    ],
  );

  // Entrega el destino diferido (push tocado mientras la app cargaba) cuando el
  // router ya puede recibirlo: sesión lista, arranque validado y fuera de
  // splash. Si la política del modo vigente no lo permite, se descarta (el
  // redirect lo habría rebotado). Sin usuario no hay a quién entregarlo.
  void deliverPendingNavigation() {
    final pending = ref.read(pendingNavigationProvider);
    if (pending == null) return;
    final authState = ref.read(authNotifierProvider);
    if (authState.isLoading) return;
    final user = authState.value;
    if (user == null) {
      ref.read(pendingNavigationProvider.notifier).state = null;
      return;
    }
    final bootstrap = ref.read(appBootstrapProvider);
    if (bootstrap.isLoading || bootstrap.value is! AppBootstrapReady) {
      return;
    }
    final location = currentRouterLocation(router);
    if (location == null || location == RouteNames.splash) return;

    ref.read(pendingNavigationProvider.notifier).state = null;
    if (!isPendingNavigationAllowed(
      user: user,
      route: pending.route,
      acting: ref.read(actingForSessionProvider).isActing,
    )) {
      return;
    }
    if (isDashboardDrillIn(pending.route)) {
      openDashboardDrillIn(router, pending.route);
    } else if (pending.replace) {
      router.go(pending.route);
    } else {
      router.push(pending.route);
    }
  }

  // Usuario de la sesión para la que el arranque validó por última vez.
  String? sessionUserId = initialUser?.id;

  // Listen to auth state changes and refresh the router so the redirect
  // callback re-evaluates with the latest state. This replaces the previous
  // ref.watch() pattern which caused the GoRouter instance to be recreated on
  // every state change, introducing race conditions and double redirects.
  ref.listen<AsyncValue<dynamic>>(authNotifierProvider, (_, next) {
    final user = next.value;

    if (user is UserEntity) {
      wasAuthenticated = true;
      // Sesión nueva (vincular el teléfono, iniciar sesión, cambiar de
      // perfil): el resultado del arranque es de la sesión anterior. Este
      // oyente corre ANTES que el del arranque (se suscribió al crear el
      // router; el arranque se vuelve a suscribir en cada reconstrucción), así
      // que sin invalidarlo aquí el redirect decidía con ese resultado viejo:
      // un teléfono vinculado tras «Desvincular este teléfono» iba a /login
      // y rebotaba a /device/pair. No se invalida mientras auth carga (el
      // reintento del arranque recarga auth con el mismo usuario).
      if (!next.isLoading && user.id != sessionUserId) {
        sessionUserId = user.id;
        ref.invalidate(appBootstrapProvider);
      }
      // Mientras se actúa por un dependiente, la analítica sigue con el tutor.
      unawaited(
        ref.read(analyticsPolicyProvider).apply(
              user,
              acting: ref.read(actingForSessionProvider).isActing,
            ),
      );
    } else if (wasAuthenticated && !next.isLoading) {
      clearUserStateOnLogout(ref);
      wasAuthenticated = false;
    }
    if (user == null && !next.isLoading) sessionUserId = null;

    router.refresh();
    deliverPendingNavigation();
  });

  ref.listen<AsyncValue<AppBootstrapState>>(appBootstrapProvider, (_, __) {
    router.refresh();
    deliverPendingNavigation();
  });

  // Empieza o termina un desafío de verificación en dos pasos.
  ref.listen<bool>(mfaChallengeProvider, (_, __) => router.refresh());

  // Cada cambio de ruta (p. ej. salir de splash tras el redirect) es otra
  // oportunidad de entregar el destino diferido.
  // El delegate muere con el router, así que no hace falta quitar el oyente.
  router.routerDelegate.addListener(deliverPendingNavigation);

  return router;
});

// ── Navigation destination data ───────────────────────────────────────────────

class _NavItemConfig {
  final int branchIndex;
  final String route;
  final List<List<dynamic>> icon;
  final String labelKey;
  final String? screenId;

  /// Whether the tab also needs the club operational surface (an active club
  /// membership). Tabs gated purely by role/permission, like coordination,
  /// set this to false so a coordinator without a usable club keeps them.
  final bool requiresClubSurface;

  /// Whether the tab only makes sense for someone who belongs to a club (has a
  /// club grant). «Clases» is the case: a user with no club has none, and the
  /// tab would be an empty screen.
  final bool requiresClubGrant;

  const _NavItemConfig({
    required this.branchIndex,
    required this.route,
    required this.icon,
    required this.labelKey,
    this.screenId,
    this.requiresClubSurface = true,
    this.requiresClubGrant = false,
  });

  String get label => tr(labelKey);
}

const List<_NavItemConfig> _navItemsConfig = [
  _NavItemConfig(
    branchIndex: 0,
    route: RouteNames.homeDashboard,
    icon: HugeIcons.strokeRoundedHome01,
    labelKey: 'router.nav.home',
  ),
  _NavItemConfig(
    branchIndex: 1,
    route: RouteNames.homeClasses,
    icon: HugeIcons.strokeRoundedCourse,
    labelKey: 'router.nav.classes',
    screenId: 'app-classes',
    requiresClubGrant: true,
  ),
  _NavItemConfig(
    branchIndex: 2,
    route: RouteNames.homeActivities,
    icon: HugeIcons.strokeRoundedCalendar01,
    labelKey: 'router.nav.activities',
    screenId: 'activities',
  ),
  // Branch 4 is appended last in the shell, but the tab shows before Profile.
  _NavItemConfig(
    branchIndex: 4,
    route: RouteNames.coordinator,
    icon: HugeIcons.strokeRoundedAnalytics01,
    labelKey: 'router.nav.coordination',
    screenId: 'coordinator-hub',
    requiresClubSurface: false,
  ),
  // Branch 5 (supervision) also sits before Profile. Anyone with
  // `supervision.app_view` gets it, with or without a club.
  _NavItemConfig(
    branchIndex: 5,
    route: RouteNames.supervision,
    icon: HugeIcons.strokeRoundedAnalytics01,
    labelKey: 'router.nav.supervision',
    screenId: 'supervision-hub',
    requiresClubSurface: false,
  ),
  _NavItemConfig(
    branchIndex: 3,
    route: RouteNames.homeProfile,
    icon: HugeIcons.strokeRoundedUser,
    labelKey: 'router.nav.profile',
  ),
];

/// Navegación del supervisor territorial sin club: el hub de supervisión (su
/// inicio, `/home/dashboard`), el panel de coordinación si además tiene
/// `coordination.hub_view`, y el perfil. Se construye por usuario.
List<_NavItemConfig> _supervisorNavItems(UserEntity? user) {
  return [
    const _NavItemConfig(
      branchIndex: 0,
      route: RouteNames.homeDashboard,
      icon: HugeIcons.strokeRoundedAnalytics01,
      labelKey: 'router.nav.supervision',
    ),
    if (hasCapability(user, 'coordination.hub_view'))
      const _NavItemConfig(
        branchIndex: 4,
        route: RouteNames.coordinator,
        icon: HugeIcons.strokeRoundedUserGroup,
        labelKey: 'router.nav.coordination',
      ),
    const _NavItemConfig(
      branchIndex: 3,
      route: RouteNames.homeProfile,
      icon: HugeIcons.strokeRoundedUser,
      labelKey: 'router.nav.profile',
    ),
  ];
}

/// Navegación del pastor sin club: «Autorizaciones» (su inicio), «Clubes» (los
/// de sus distritos, solo lectura) y el perfil. El resto de las pestañas
/// pertenece a un miembro de club.
const List<_NavItemConfig> _pastorNavItems = [
  _NavItemConfig(
    branchIndex: 0,
    route: RouteNames.homeDashboard,
    icon: HugeIcons.strokeRoundedMedal01,
    labelKey: 'router.nav.authorizations',
  ),
  _NavItemConfig(
    branchIndex: 6,
    route: RouteNames.pastorClubs,
    icon: HugeIcons.strokeRoundedBuilding04,
    labelKey: 'router.nav.clubs',
  ),
  _NavItemConfig(
    branchIndex: 3,
    route: RouteNames.homeProfile,
    icon: HugeIcons.strokeRoundedUser,
    labelKey: 'router.nav.profile',
  ),
];

/// Navegación del coordinador sin club: el panel de coordinación (su inicio) y
/// el perfil. El resto de las pestañas pertenece a un miembro de club.
const List<_NavItemConfig> _coordinatorNavItems = [
  _NavItemConfig(
    branchIndex: 0,
    route: RouteNames.homeDashboard,
    icon: HugeIcons.strokeRoundedUserGroup,
    labelKey: 'router.nav.coordination',
  ),
  _NavItemConfig(
    branchIndex: 3,
    route: RouteNames.homeProfile,
    icon: HugeIcons.strokeRoundedUser,
    labelKey: 'router.nav.profile',
  ),
];

List<_NavItemConfig> _filterNavItems(
  List<_NavItemConfig> items,
  UserEntity? user,
  AuthorizationSnapshot? authorization, {
  RouteAccess access = const RouteAccess(),
}) {
  // Teléfono vinculado: la misma barra de los adultos, filtrada solo por lo que
  // puede abrir (Inicio, Clases, Actividades y Perfil; Coordinación y
  // Supervisión no). No se mira el catálogo de pantallas del rol del menor: su
  // rol real puede no traer `app-classes` o `activities` y el teléfono igual
  // abre esas pestañas (el router nunca le aplica el guard por catálogo).
  if (access.isLinkedDevice) {
    return items.where((item) => access.canOpen(item.route)).toList();
  }
  // Without an authorization snapshot the club tabs stay visible (transient
  // state), but role-gated tabs cannot be evaluated and are hidden.
  if (authorization == null) {
    return items.where((item) => item.requiresClubSurface).toList();
  }
  // A coordinator without a club has the hub as dashboard home (Coordination /
  // Profile). The 5th "Coordinación" tab would duplicate it, so it only applies
  // to coordinators WITH a club. Coordination wins over authorizations when
  // someone is both. A territorial supervisor without a club wins over both
  // (its hub is the home; coordination stays as a tab when it also applies).
  if (isSupervisorWithoutClub(user)) return _supervisorNavItems(user);
  if (isCoordinatorWithoutClub(user)) return _coordinatorNavItems;
  if (isPastorWithoutClub(user)) return _pastorNavItems;
  final subject = subjectFromUser(user);

  return items.where((item) {
    final screenId = item.screenId;
    if (screenId == null) return true;
    if (item.requiresClubSurface && !canAccessClubOperationalSurface(user)) {
      return false;
    }
    // «Clases» no existe para quien no tiene club. Los teléfonos vinculados
    // salen antes (rama `isLinkedDevice`) y pastor/coordinación/supervisión sin
    // club tienen su propia barra, así que esto solo afecta a una cuenta
    // normal sin concesión de club.
    if (item.requiresClubGrant && !hasClubGrant(user)) return false;
    return canViewScreen(subject, screenId);
  }).toList();
}

/// Pestañas de la barra principal para [user] (ruta y clave de traducción).
@visibleForTesting
List<({String route, String labelKey})> shellNavItemsForTesting(
  UserEntity? user,
) {
  return [
    for (final item in _filterNavItems(
      _navItemsConfig,
      user,
      user?.authorization,
      access: RouteAccess(isLinkedDevice: user?.isLinkedDevice ?? false),
    ))
      (route: item.route, labelKey: item.labelKey),
  ];
}

// ── Main shell — adaptive navigation ─────────────────────────────────────────

/// Shell principal con navegación adaptativa:
/// - Phones (< 600dp): Material 3 NavigationBar en la parte inferior.
/// - Tablets / landscape (>= 600dp): NavigationRail a la izquierda.
///
/// Uses [StatefulNavigationShell] so each branch keeps its widget tree alive
/// across tab switches, preventing autoDispose providers from being disposed
/// on every tab change.
///
/// Watches [authNotifierProvider] scoped to the authorization sub-state so
/// the tab list rebuilds reactively when permissions change (e.g. context switch).
class _MainShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const _MainShell({required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authNotifierProvider.select((v) => v.value));
    final authorization = user?.authorization;

    final access = ref.watch(routeAccessProvider);
    final filteredItems = _filterNavItems(
      _navItemsConfig,
      user,
      authorization,
      access: access,
    );
    // Solo el teléfono vinculado avisa que está sin red (ve lo último guardado
    // y no puede subir ni enviar nada).
    final showOfflineBanner = access.isLinkedDevice &&
        !isDeviceOnline(ref.watch(deviceOnlineProvider));
    final body = showOfflineBanner
        ? Column(
            children: [
              const SafeArea(bottom: false, child: DeviceOfflineBanner()),
              Expanded(child: navigationShell),
            ],
          )
        : navigationShell;

    // Map the shell's current branch index to the filtered UI position.
    // Quick-access branches are not shown in the nav bar, so we fall back to
    // index 0 (Dashboard) for those cases.
    final currentBranchIndex = navigationShell.currentIndex;
    final selectedIndex = () {
      final uiIdx = filteredItems.indexWhere(
        (item) => item.branchIndex == currentBranchIndex,
      );
      return uiIdx < 0 ? 0 : uiIdx;
    }();

    final useRail = Responsive.isTablet(context);
    final scheme = Theme.of(context).colorScheme;
    final destinations = [
      for (final item in filteredItems)
        SacShellDestination(
          icon: SacNavIcon(
            icon: item.icon,
            color: useRail ? scheme.onSurfaceVariant : null,
          ),
          selectedIcon: SacNavIcon(
            icon: item.icon,
            selected: true,
            color: useRail ? scheme.primary : null,
          ),
          label: item.label,
        ),
    ];
    // Tapping the active tab again returns to its root, so a drill-in like
    // Members is never a dead end.
    void select(int uiIndex) {
      final branch = filteredItems[uiIndex].branchIndex;
      // The profile branch stays alive: a review decided meanwhile would not
      // show until the app is resumed.
      if (filteredItems[uiIndex].route == RouteNames.homeProfile) {
        refreshHonorsUnderReview(
          read: ref.read,
          invalidate: ref.invalidate,
          exists: ref.exists,
        );
      }
      navigationShell.goBranch(
        branch,
        initialLocation: branch == navigationShell.currentIndex,
      );
    }

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            SacShellNavRail(
              selectedIndex: selectedIndex,
              onSelected: select,
              destinations: destinations,
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: SacShellNavBar(
        selectedIndex: selectedIndex,
        onSelected: select,
        destinations: destinations,
      ),
    );
  }
}

/// Shell que obtiene el clubSectionId del contexto activo y pasa a [EvidenceFolderView].
///
/// Si el contexto aún no está disponible muestra un loading.
/// Si no hay sección activa muestra un mensaje de error con instrucción.
class _EvidenceFolderShell extends ConsumerWidget {
  const _EvidenceFolderShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clubSectionAsync = ref.watch(currentClubSectionProvider);

    return clubSectionAsync.when(
      loading: () => Scaffold(
        body: Center(
          child: LoadingAnimationWidget.waveDots(
            color: SacAccent.of(context).color,
            size: 30,
          ),
        ),
      ),
      error: (e, _) => Scaffold(
        appBar: SacTopBar(
          title: tr('router.evidence_folder.title'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              tr(
                'router.evidence_folder.context_error',
                namedArgs: {
                  'error': e.toString().replaceFirst('Exception: ', ''),
                },
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
      data: (section) {
        if (section == null) {
          return Scaffold(
            appBar: SacTopBar(
              title: tr('router.evidence_folder.title'),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  tr('router.evidence_folder.no_active_club'),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        return EvidenceFolderView(clubSectionId: section.id.toString());
      },
    );
  }
}
