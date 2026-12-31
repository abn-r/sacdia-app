import '../../../majority_release/presentation/widgets/majority_notice_banner.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/core/widgets/sac_profile_image.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/animations/staggered_list_animation.dart';
import 'package:go_router/go_router.dart';
import 'package:sacdia_app/core/config/route_access.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/route_reach.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/utils/role_utils.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/features/classes/presentation/providers/classes_providers.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';

import '../../../auth/presentation/providers/acting_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../family/presentation/widgets/family_profile_entry.dart';
import '../../../service_credentials/presentation/widgets/service_credentials_entries.dart';
import '../widgets/email_verification_prompt.dart';
import '../../../teen/presentation/widgets/supervision_info_card.dart';
import '../../../certifications/presentation/providers/certifications_providers.dart';
import '../../domain/entities/user_detail.dart';
import '../providers/profile_providers.dart';
import '../utils/profile_context_resolver.dart';
import '../../../achievements/presentation/widgets/achievement_profile_summary.dart';
import '../widgets/class_status_circles.dart';
import '../widgets/profile_classes_section.dart';
import '../widgets/profile_certifications_section.dart';
import '../widgets/profile_honors_section.dart';
import '../widgets/profile_section_header_actions.dart';
import '../widgets/setting_tile.dart';
import '../../../virtual_card/presentation/views/virtual_card_view.dart';
import 'edit_profile_view.dart';
import 'medical_info_view.dart';
import 'settings_view.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;
import 'package:sacdia_app/core/widgets/sac_error_state.dart';

// ─── Main screen ─────────────────────────────────────────────────────────────

class ProfileView extends ConsumerWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileState = ref.watch(profileNotifierProvider);
    // El teléfono vinculado ve este mismo perfil sin lo que no puede leer ni
    // escribir (ver `RouteAccess`).
    final access = ref.watch(routeAccessProvider);
    final hPad = Responsive.horizontalPadding(context);

    final c = context.sac;

    // Use cached data if available so the header shows immediately on re-visits.
    // Only this user's: after a logout or a switch to a dependent the purge
    // reloads the provider still holding the previous profile. The notifier's
    // own reloads (saving, refreshing) keep the current profile on screen.
    final userId = ref.watch(authNotifierProvider.select((v) => v.value?.id));
    // previous-value-checked: kept only when it is this user's profile.
    final previous = profileState.value;
    final cachedProfile =
        previous != null && previous.id.trim() == userId?.trim()
            ? previous
            : null;
    final isFirstLoad = cachedProfile == null && profileState.isLoading;

    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: profileState.when(
          skipLoadingOnReload: cachedProfile != null,
          data: (profile) {
            if (profile == null) {
              return const _ProfileLoadError();
            }

            final authUser = ref.watch(
              authNotifierProvider.select((v) => v.value),
            );

            final activeGrant = authUser?.authorization?.activeGrant;
            final activeRoleName = activeGrant?.roleName;
            final resolvedClubType = resolveProfileClubType(
              profileClubType: profile.clubType,
              activeClubTypeName: activeGrant?.clubTypeName,
            );
            // Same rule as Mis clases: only for someone eligible for a
            // certification or already enrolled in one.
            final showCertifications =
                ref.watch(certificationsAccessProvider).currentValue ?? false;

            return _ProfileScrollBody(
              profile: profile,
              activeRoleName: activeRoleName,
              resolvedClubType: resolvedClubType,
              showCertifications: showCertifications,
              access: access,
              acting: ref.watch(actingDependentProvider) != null,
              hPad: hPad,
              onSettings: () => Navigator.push(
                context,
                SacSharedAxisRoute(builder: (_) => const SettingsView()),
              ),
              onQr: () => Navigator.push(
                context,
                SacSharedAxisRoute(builder: (_) => const VirtualCardView()),
              ),
              onRefresh: () async {
                await ref.read(profileNotifierProvider.notifier).refresh();
                ref.invalidate(userClassesProvider);
                ref.invalidate(userHonorsProvider);
                ref.invalidate(userCertificationsProvider);
                // userHonorStatsLocalProvider recomputes automatically when
                // userHonorsProvider is invalidated.
              },
              onRefreshClasses: () => ref.invalidate(userClassesProvider),
              onRefreshCertifications: () =>
                  ref.invalidate(userCertificationsProvider),
              onRefreshHonors: () {
                ref.invalidate(userHonorsProvider);
                // userHonorStatsLocalProvider recomputes automatically.
              },
            );
          },
          loading: () {
            // On first load (no cached data) show a header skeleton so
            // the page layout is stable from the first frame.
            if (isFirstLoad) {
              return _ProfileFirstLoadSkeleton(hPad: hPad);
            }
            // Should not reach here: this user's profile stays visible during
            // background reloads (skipLoadingOnReload).
            return const SizedBox.shrink();
          },
          error: (error, stack) => _ProfileLoadError(error: error),
        ),
      ),
    );
  }
}

// ─── Private Widgets ────────────────────────────────────────────────────────

/// The profile could not be read. Retrying never needs a restart, and Settings
/// (with sign out) stays within reach.
class _ProfileLoadError extends ConsumerWidget {
  const _ProfileLoadError({this.error});

  final Object? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        children: [
          Expanded(
            child: SacErrorState(
              title: 'profile.view.load_error'.tr(),
              message: error == null ? null : userErrorMessage(error),
              onRetry: () => ref.invalidate(profileNotifierProvider),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SacButton.text(
              text: 'nav.settings'.tr(),
              icon: HugeIcons.strokeRoundedSettings01,
              onPressed: () => Navigator.push(
                context,
                SacSharedAxisRoute(builder: (_) => const SettingsView()),
              ),
            ),
          ),
        ],
      );
}

/// Scrollable body shared between the data and (cached) loading states.
/// Extracted to avoid code duplication and keep [_ProfileViewState.build]
/// focused on state routing.
class _ProfileScrollBody extends StatelessWidget {
  final UserDetail profile;

  /// Raw club role name from the active grant (e.g. "director", "instructor").
  /// Null when the user has no active club assignment.
  final String? activeRoleName;

  /// Club type resolved from the active grant first, then profile fallback.
  final String? resolvedClubType;

  /// Certifications are exclusive to invested Master Guides.
  final bool showCertifications;

  /// Qué puede leer y escribir esta sesión (el teléfono vinculado, menos).
  final RouteAccess access;

  /// Un tutor está viendo el perfil de un menor.
  final bool acting;

  final double hPad;
  final Future<void> Function() onRefresh;
  final VoidCallback onRefreshClasses;
  final VoidCallback onRefreshCertifications;
  final VoidCallback onRefreshHonors;
  final VoidCallback onSettings;
  final VoidCallback onQr;

  const _ProfileScrollBody({
    required this.profile,
    required this.activeRoleName,
    required this.resolvedClubType,
    required this.showCertifications,
    required this.access,
    required this.acting,
    required this.hPad,
    required this.onRefresh,
    required this.onRefreshClasses,
    required this.onRefreshCertifications,
    required this.onRefreshHonors,
    required this.onSettings,
    required this.onQr,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return RefreshIndicator(
      color: SacAccent.of(context).color,
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── App bar row (Instagram style) ──────────────────
            Padding(
              padding: EdgeInsets.only(
                left: hPad / 2,
                right: hPad / 2,
                top: 8,
                bottom: 4,
              ),
              child: Row(
                children: [
                  SacPressable(
                    listenOnly: true,
                    child: IconButton(
                      enableFeedback: false,
                      icon: HugeIcon(
                        icon: HugeIcons.strokeRoundedQrCode,
                        color: c.text,
                        size: 24,
                      ),
                      onPressed: onQr,
                      tooltip: 'profile.view.qr_tooltip'.tr(),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HugeIcon(
                            icon: HugeIcons.strokeRoundedLockKey,
                            color: c.text,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'profile.view.user_profile'.tr(),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: c.text,
                                  ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SacPressable(
                    listenOnly: true,
                    child: IconButton(
                      enableFeedback: false,
                      icon: HugeIcon(
                        icon: HugeIcons.strokeRoundedSettings01,
                        color: c.text,
                        size: 24,
                      ),
                      onPressed: onSettings,
                      tooltip: 'profile.view.settings_tooltip'.tr(),
                    ),
                  ),
                ],
              ),
            ),

            // ── 1. Header Card ────────────────────────────────────
            StaggeredListItem(
              index: 0,
              initialDelay: const Duration(milliseconds: 40),
              child: _ProfileHeaderCard(
                name: profile.fullName,
                avatar: profile.avatar,
                clubRole: activeRoleName,
                gender: profile.gender,
                clubName: profile.clubName,
                clubType: resolvedClubType,
                currentClass: profile.currentClass,
                // Sin `PATCH /users/:id` (teléfono vinculado) no hay edición:
                // ni toque en la foto ni la insignia del lápiz.
                onEditProfile: access.canEditProfile
                    ? () {
                        Navigator.push(
                          context,
                          SacSharedAxisRoute(
                            builder: (context) => const EditProfileView(),
                          ),
                        );
                      }
                    : null,
              ),
            ),

            // ── 1b. Correo sin verificar: reenviar el enlace ──────
            // (`POST /auth/verify-email/send` pide `self:password`.)
            if (access.canEditProfile)
              EmailVerificationPrompt(horizontalPadding: hPad),

            // ── 2. Información médica (inline entry) ──────────────
            // Alergias, enfermedades, medicinas y contactos están negados al
            // teléfono vinculado.
            if (access.canSeeMedicalInfo)
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 0),
                child: Container(
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                    border: Border.all(color: c.border, width: 1),
                  ),
                  child: SettingTile(
                    icon: HugeIcons.strokeRoundedFirstAidKit,
                    title: 'profile.view.medical_info_title'.tr(),
                    subtitle: 'profile.view.medical_info_subtitle'.tr(),
                    iconColor: SacAccent.of(context).color,
                    titleColor: SacAccent.of(context).color,
                    onTap: () => Navigator.push(
                      context,
                      SacSharedAxisRoute(
                        builder: (_) => const MedicalInfoView(),
                      ),
                    ),
                  ),
                ),
              ),

            // ── 2b. Mi familia / Cambiar de perfil (oculto al actuar por un
            // menor: se gestiona desde el perfil propio del tutor) ──────────
            const FamilyProfileEntry(),

            // ── 2c. Adolescente con tutor: qué ve su tutor y qué no ────────
            SupervisionInfoSlot(horizontalPadding: hPad),

            // Fase 4: aviso de mayoría de edad próxima (adolescente supervisado).
            MajorityNoticeSlot(horizontalPadding: hPad),

            const SizedBox(height: 20),

            // Progress circles only make sense inside a club. Pastors,
            // coordinators and guardian-only adults have no club type.
            if (resolvedClubType != null)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: StaggeredColumn(
                  initialDelay: const Duration(milliseconds: 100),
                  staggerDelay: SacMotion.stagger,
                  children: [
                    // ── 4. Clases Progresivas ─────────────────────────
                    _SectionLabel(
                        label: 'profile.view.section_progressive_classes'.tr()),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                        border: Border.all(
                          color: c.border,
                          width: 1,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 16,
                      ),
                      child: ClassStatusCircles(clubType: resolvedClubType),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),

            // ── 5. Clases del Usuario ────────────────────────────
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _SectionLabel(label: 'profile.view.section_my_classes'.tr()),
                  ProfileClassesHeaderActions(onRefresh: onRefreshClasses),
                ],
              ),
            ),
            const SizedBox(height: 8),

            const ProfileClassesSection(),

            const SizedBox(height: 20),

            if (showCertifications) ...[
              // ── 5b. Certificaciones del Usuario ──────────────────
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _SectionLabel(
                        label: 'profile.view.section_my_certifications'.tr()),
                    ProfileCertificationsHeaderActions(
                      onRefresh: onRefreshCertifications,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const ProfileCertificationsSection(),
              const SizedBox(height: 20),
            ],

            // ── 6. Especialidades ─────────────────────────────────
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _SectionLabel(label: 'profile.view.section_honors'.tr()),
                  ProfileHonorsHeaderActions(onRefresh: onRefreshHonors),
                ],
              ),
            ),
            const SizedBox(height: 8),

            const ProfileHonorsSection(),

            const SizedBox(height: 20),

            // ── 7. Logros: el tutor no los alcanza al ver a un menor ────
            if (!acting) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: _SectionLabel(
                    label: 'profile.view.section_achievements'.tr()),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: const AchievementProfileSummary(),
              ),
            ],

            // ── 7b. Constancias de servicio: mías y por revisar (con la
            // capacidad) — ocultas al actuar por un menor. Trae su propio
            // espacio superior (20) ─────────────────────────────────────────
            ServiceCredentialsProfileEntry(horizontalPadding: hPad),

            // ── 8. Carga por certificado (trae su espacio superior) ─
            _CertificateImportEntry(horizontalPadding: hPad),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

/// Hidden for an account without a club: the import screen sends it back home.
class _CertificateImportEntry extends ConsumerWidget {
  const _CertificateImportEntry({required this.horizontalPadding});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canReachRouteProvider(RouteNames.certificateImportUpload))) {
      return const SizedBox.shrink();
    }
    final c = context.sac;

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 20, horizontalPadding, 0),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
          border: Border.all(color: c.border, width: 1),
        ),
        child: SettingTile(
          icon: HugeIcons.strokeRoundedFileUpload,
          title: 'profile.view.certificate_import_title'.tr(),
          subtitle: 'profile.view.certificate_import_subtitle'.tr(),
          iconColor: AppColors.secondary,
          onTap: () => context.push(RouteNames.certificateImportUpload),
        ),
      ),
    );
  }
}

/// Skeleton shown only on the very first load (no cached profile data).
/// Mirrors the layout of the real screen so the UI never jumps between states.
class _ProfileFirstLoadSkeleton extends StatelessWidget {
  final double hPad;

  const _ProfileFirstLoadSkeleton({required this.hPad});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final skeletonColor = c.surfaceVariant;

    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: hPad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // App bar placeholder
            const SizedBox(height: 52),

            // Header card skeleton
            Container(
              height: 160,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: skeletonColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              ),
            ),

            // Eligibility banner skeleton
            Container(
              height: 80,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: skeletonColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              ),
            ),

            // Section label + class status circles skeleton
            Container(
              height: 12,
              width: 100,
              margin: const EdgeInsets.only(bottom: 8),
              color: skeletonColor,
            ),
            Container(
              height: 72,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: skeletonColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusMD),
              ),
            ),

            // Classes section header skeleton
            Container(
              height: 20,
              width: 80,
              margin: const EdgeInsets.only(bottom: 8),
              color: skeletonColor,
            ),
            Container(
              height: 52,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: skeletonColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusXS),
              ),
            ),
            Row(
              children: List.generate(
                3,
                (i) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: i == 0 ? 0 : 5,
                      right: i == 2 ? 0 : 5,
                    ),
                    child: Container(
                      height: 90,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: skeletonColor,
                        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Honors section header skeleton
            Container(
              height: 20,
              width: 100,
              margin: const EdgeInsets.only(bottom: 8),
              color: skeletonColor,
            ),
            Container(
              height: 52,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: skeletonColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusXS),
              ),
            ),
            Row(
              children: List.generate(
                3,
                (i) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: i == 0 ? 0 : 5,
                      right: i == 2 ? 0 : 5,
                    ),
                    child: Container(
                      height: 90,
                      decoration: BoxDecoration(
                        color: skeletonColor,
                        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

/// Header card with a two-column layout:
/// LEFT  — name (large, bold) + meta rows (club, cargo, clase)
/// RIGHT — circular avatar with an edit badge; avatar and badge both open
///         the edit screen.
///
/// White card with a solid 6px primary top strip. No gradients.
class _ProfileHeaderCard extends StatelessWidget {
  final String name;
  final String? avatar;

  /// Raw club role name from the active grant (e.g. "director", "instructor").
  /// Null when the user has no active club assignment — row is hidden in that case.
  final String? clubRole;
  final String? gender;
  final String? clubName;
  final String? clubType;
  final String? currentClass;
  final VoidCallback? onEditProfile;

  const _ProfileHeaderCard({
    required this.name,
    required this.clubRole,
    this.gender,
    this.avatar,
    this.clubName,
    this.clubType,
    this.currentClass,
    this.onEditProfile,
  });

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.horizontalPadding(context);
    // Fixed avatar radius for the side-by-side layout — compact but readable.
    const double avatarRadius = 50.0;
    const double fallbackFontSize = 32.0;
    final translated = RoleUtils.translate(clubRole, gender: gender);
    final roleLabel = translated.isNotEmpty ? translated : null;

    final c = context.sac;

    return Container(
      color: c.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Top row: info (left) + avatar (right) ─────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // ── Left: name + meta rows ─────────────────
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Name
                          Text(
                            name,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: c.text,
                                ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),

                          const SizedBox(height: 10),

                          // Club
                          if (clubName != null) ...[
                            _MetaRow(
                              icon: HugeIcons.strokeRoundedUserGroup,
                              text: 'profile.view.club_label'
                                  .tr(namedArgs: {'name': clubName!}),
                            ),
                            const SizedBox(height: 6),
                          ],

                          // Tipo de club
                          if (clubType != null) ...[
                            _MetaRow(
                              icon: HugeIcons.strokeRoundedGridView,
                              text: 'profile.view.type_label'
                                  .tr(namedArgs: {'type': clubType!}),
                            ),
                            const SizedBox(height: 6),
                          ],

                          // Cargo / Role
                          if (roleLabel != null) ...[
                            _MetaRow(
                              icon: HugeIcons.strokeRoundedLabel,
                              text: 'profile.view.role_label'
                                  .tr(namedArgs: {'role': roleLabel}),
                            ),
                            const SizedBox(height: 6),
                          ],

                          // Clase
                          if (currentClass != null) ...[
                            _MetaRow(
                              icon: HugeIcons.strokeRoundedSchool,
                              text: 'profile.view.class_label'
                                  .tr(namedArgs: {'name': currentClass!}),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(width: 16),

                    // ── Right: avatar + edit badge (opens EditProfileView) ──
                    _EditableAvatar(
                      onEdit: onEditProfile,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: SacAccent.of(context).light,
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: SacAccent.of(context)
                                      .color
                                      .withValues(alpha: 0.15),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: SizedBox(
                                width: avatarRadius * 2,
                                height: avatarRadius * 2,
                                child: avatar != null
                                    ? SacProfileImage(
                                        imageUrl: avatar!,
                                        fit: BoxFit.cover,
                                        memCacheWidth: 176,
                                        memCacheHeight: 176,
                                        placeholder: (_, __) => _AvatarInitials(
                                          name: name,
                                          fontSize: fallbackFontSize,
                                        ),
                                        errorWidget: (_, __, ___) =>
                                            _AvatarInitials(
                                          name: name,
                                          fontSize: fallbackFontSize,
                                        ),
                                      )
                                    : _AvatarInitials(
                                        name: name,
                                        fontSize: fallbackFontSize,
                                      ),
                              ),
                            ),
                          ),
                          if (onEditProfile != null)
                            Positioned(
                              bottom: 2,
                              right: 2,
                              child: Container(
                                key:
                                    const ValueKey('profile-avatar-edit-badge'),
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: SacAccent.of(context).color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: c.background,
                                    width: 2,
                                  ),
                                ),
                                child: Center(
                                  child: HugeIcon(
                                    icon: HugeIcons.strokeRoundedEdit02,
                                    color: SacAccent.of(context).onColor,
                                    size: 14,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Envuelve el avatar como botón «Editar perfil» cuando hay edición; sin ella
/// (teléfono vinculado) es solo la foto, sin toque ni semántica de botón.
class _EditableAvatar extends StatelessWidget {
  final VoidCallback? onEdit;
  final Widget child;

  const _EditableAvatar({required this.onEdit, required this.child});

  @override
  Widget build(BuildContext context) {
    if (onEdit == null) return child;
    return Semantics(
      label: 'profile.view.edit_profile_label'.tr(),
      button: true,
      onTap: onEdit,
      excludeSemantics: true,
      child: SacPressable(onTap: onEdit, child: child),
    );
  }
}

/// Single meta row used inside the header left column.
/// Shows a small HugeIcon on the left and a text label on the right.
class _MetaRow extends StatelessWidget {
  final HugeIconData icon;
  final String text;

  const _MetaRow({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        HugeIcon(
          icon: icon,
          color: context.sac.textTertiary,
          size: 15,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              fontWeight: FontWeight.w500,
              color: context.sac.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Section label — uppercase small text in tertiary grey.
class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: TextStyle(
        fontSize: SacFontSize.labelSmall,
        fontWeight: FontWeight.w600,
        color: context.sac.textTertiary,
        letterSpacing: 0.8,
      ),
    );
  }
}

/// Placeholder de iniciales para cuando la imagen falla o no existe.
/// Mostrado tanto en estado de error como cuando la URL es nula.
class _AvatarInitials extends StatelessWidget {
  final String name;
  final double fontSize;

  const _AvatarInitials({required this.name, required this.fontSize});

  String _initials() {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : 'U';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.primaryContainer,
      alignment: Alignment.center,
      child: Text(
        _initials(),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }
}
