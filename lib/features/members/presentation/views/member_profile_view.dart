import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/core/widgets/sac_member_avatar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/utils/role_utils.dart';
import 'package:sacdia_app/core/widgets/sac_badge.dart';
import 'package:sacdia_app/core/errors/forbidden.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/auth/domain/utils/authorization_utils.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/investiture/domain/entities/investiture_status.dart';
import 'package:sacdia_app/features/profile/presentation/widgets/info_section.dart';

import '../../../majority_release/presentation/widgets/director_adult_claim_row.dart';
import '../../domain/entities/club_member.dart';
import '../providers/members_providers.dart';
import '../utils/member_profile_display.dart';

import '../../../classes/domain/entities/progressive_class.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

/// Vista de perfil de miembro (solo lectura).
///
/// Recibe un [ClubMember] con los datos básicos de la lista y carga en segundo
/// plano el detalle completo vía [memberDetailProvider]. Si el usuario tiene
/// permiso de salud, también muestra la sección médica.
class MemberProfileView extends ConsumerWidget {
  final ClubMember member;
  final String? title;

  const MemberProfileView({
    super.key,
    required this.member,
    this.title,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sac;
    final hPad = Responsive.horizontalPadding(context);

    final detailAsync = ref.watch(memberDetailProvider(member.userId));
    final authUser = ref.watch(
      authNotifierProvider.select((v) => v.value),
    );

    // `health:read` lo tiene cualquier cargo para su PROPIA salud: la de otra
    // persona pide `users:read_detail`, igual que en el servidor.
    final canViewMedical =
        hasAnyPermission(authUser, const {'users:read_detail'});

    // Fase 4: solo con la liberación activa y con `club_members:approve` (el
    // servidor lo vuelve a exigir).
    final canIssueAdultClaim = (authUser?.majorityReleaseEnabled ?? false) &&
        hasAnyPermission(authUser, const {'club_members:approve'});

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
          title: title ?? 'members.profile_view.title'.tr(),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedLockKey,
                    color: c.textTertiary,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'members.profile_view.read_only'.tr(),
                    style: TextStyle(
                      fontSize: SacFontSize.bodySmall,
                      color: c.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          frosted: true),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => SafeArea(
            top: false,
            child: detailAsync.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: SacLoading()),
              error: (error, _) => SacErrorState(
                title: 'members.profile_view.profile_load_error'.tr(),
                message: userErrorMessage(error),
                onRetry: () =>
                    ref.invalidate(memberDetailProvider(member.userId)),
              ),
              data: (fullDetail) => _ProfileScrollBody(
                detail: fullDetail,
                // `GET /users/:id` no dice si está inscrito: lo sabe la fila que
                // se abrió (lista del club = real; solicitud = no inscrito).
                isEnrolled: member.isEnrolled,
                // Tampoco trae los cargos de la sección: los sabe la misma fila.
                roleNames: member.roleNames.isNotEmpty
                    ? member.roleNames
                    : fullDetail.roleNames,
                hPad: hPad,
                canViewMedical: canViewMedical,
                // Fase 4: el director puede generar un código de acceso para una
                // persona liberada pendiente. La lista del club trae
                // `release_status`; el detalle puede no traerlo.
                showAdultClaim: canIssueAdultClaim &&
                    (fullDetail.isReleasePending || member.isReleasePending),
                claimSectionId:
                    fullDetail.clubSectionId ?? member.clubSectionId,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Scroll body ───────────────────────────────────────────────────────────────

class _ProfileScrollBody extends StatelessWidget {
  final ClubMember detail;
  final bool isEnrolled;
  final List<String> roleNames;
  final double hPad;
  final bool canViewMedical;
  final bool showAdultClaim;
  final int? claimSectionId;

  const _ProfileScrollBody({
    required this.detail,
    required this.isEnrolled,
    required this.roleNames,
    required this.hPad,
    required this.canViewMedical,
    this.showAdultClaim = false,
    this.claimSectionId,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: SacTopBar.paddingBelowBar(
          context, EdgeInsets.symmetric(horizontal: hPad)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          _MemberProfileHeader(
            member: detail,
            isEnrolled: isEnrolled,
            roleNames: roleNames,
          ),
          if (showAdultClaim && claimSectionId != null) ...[
            const SizedBox(height: 16),
            DirectorAdultClaimRow(
              clubSectionId: claimSectionId!,
              dependentUserId: detail.userId,
              dependentName:
                  detail.name.isNotEmpty ? detail.name : detail.fullName,
            ),
          ],
          const SizedBox(height: 24),
          _PersonalInfoSection(detail: detail),
          const SizedBox(height: 20),
          _ClubInfoSection(
            detail: detail,
            isEnrolled: isEnrolled,
            roleNames: roleNames,
          ),
          const SizedBox(height: 20),
          _ClassesSection(userId: detail.userId),
          const SizedBox(height: 20),
          _SpecialtiesSection(userId: detail.userId),
          if (canViewMedical) ...[
            const SizedBox(height: 20),
            _MedicalInfoSection(userId: detail.userId),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

// ── Personal info section ─────────────────────────────────────────────────────

class _PersonalInfoSection extends StatelessWidget {
  final ClubMember detail;

  const _PersonalInfoSection({required this.detail});

  @override
  Widget build(BuildContext context) {
    return InfoSection(
      title: 'members.profile_view.personal_info_title'.tr(),
      items: [
        InfoItem(
          icon: HugeIcons.strokeRoundedUser,
          label: 'members.profile_view.full_name_label'.tr(),
          value: detail.fullName,
        ),
        if (detail.email != null)
          InfoItem(
            icon: HugeIcons.strokeRoundedMail01,
            label: 'members.profile_view.email_label'.tr(),
            value: detail.email,
          ),
        if (detail.phone != null)
          InfoItem(
            icon: HugeIcons.strokeRoundedCall,
            label: 'members.profile_view.phone_label'.tr(),
            value: detail.phone,
          ),
        if (detail.birthDate != null)
          InfoItem(
            icon: HugeIcons.strokeRoundedBirthdayCake,
            label: 'members.profile_view.birth_date_label'.tr(),
            value: DateFormat('dd/MM/yyyy').format(detail.birthDate!),
          ),
        if (detail.gender != null)
          InfoItem(
            icon: HugeIcons.strokeRoundedUser,
            label: 'members.profile_view.gender_label'.tr(),
            value: formatMemberGenderDisplay(detail.gender!),
          ),
        if (detail.address != null && detail.address!.isNotEmpty)
          InfoItem(
            icon: HugeIcons.strokeRoundedLocation01,
            label: 'members.profile_view.address_label'.tr(),
            value: detail.address,
          ),
        if (detail.blood != null && detail.blood!.isNotEmpty)
          InfoItem(
            icon: HugeIcons.strokeRoundedBlood,
            label: 'members.profile_view.blood_type_label'.tr(),
            value: formatMemberBloodTypeDisplay(detail.blood) ?? detail.blood,
          ),
      ],
    );
  }
}

// ── Club info section ─────────────────────────────────────────────────────────

class _ClubInfoSection extends StatelessWidget {
  final ClubMember detail;
  final bool isEnrolled;
  final List<String> roleNames;

  const _ClubInfoSection({
    required this.detail,
    required this.isEnrolled,
    required this.roleNames,
  });

  @override
  Widget build(BuildContext context) {
    final baptismValue = formatMemberBaptismDisplay(
      baptized: detail.baptism,
      baptismDate: detail.baptismDate,
    );

    return InfoSection(
      title: 'members.profile_view.club_info_title'.tr(),
      items: [
        if (roleNames.isNotEmpty)
          InfoItem(
            icon: HugeIcons.strokeRoundedLabel,
            label: 'members.profile_view.club_role_label'.tr(),
            value: RoleUtils.translateList(roleNames, gender: detail.gender),
          ),
        if (detail.currentClass != null)
          InfoItem(
            icon: HugeIcons.strokeRoundedSchool,
            label: 'members.profile_view.progressive_class_label'.tr(),
            value: detail.currentClass,
          ),
        InfoItem(
          icon: HugeIcons.strokeRoundedTicketStar,
          label: 'members.profile_view.enrollment_status_label'.tr(),
          value: isEnrolled
              ? 'members.common.enrolled'.tr()
              : 'members.common.not_enrolled'.tr(),
        ),
        if (baptismValue != null)
          InfoItem(
            icon: HugeIcons.strokeRoundedWaterEnergy,
            label: 'members.profile_view.baptized_label'.tr(),
            value: baptismValue,
          ),
      ],
    );
  }
}

// ── Classes section ───────────────────────────────────────────────────────────

class _ClassesSection extends ConsumerWidget {
  final String userId;

  const _ClassesSection({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _MedicalCard(
      icon: HugeIcons.strokeRoundedSchool,
      title: 'members.profile_view.progressive_classes_title'.tr(),
      iconColor: AppColors.info,
      child: _ClassesSectionBody(userId: userId),
    );
  }
}

class _ClassesSectionBody extends ConsumerWidget {
  final String userId;

  const _ClassesSectionBody({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(memberClassesProvider(userId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: SacLoadingSmall(),
      ),
      error: (e, _) => SacErrorState.inline(
        message: 'members.profile_view.load_error'.tr(),
        onRetry: () => ref.invalidate(memberClassesProvider(userId)),
      ),
      data: (classes) {
        if (classes.isEmpty) {
          return _EmptyLabel('members.profile_view.no_classes'.tr());
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children:
              classes.map((c) => _ClassItem(progressiveClass: c)).toList(),
        );
      },
    );
  }
}

class _ClassItem extends StatelessWidget {
  final ProgressiveClass progressiveClass;

  const _ClassItem({required this.progressiveClass});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final classColor = AppColors.classColor(progressiveClass.name);
    final logoAsset = AppColors.classLogoAsset(progressiveClass.name);
    final progress = progressiveClass.overallProgress;
    final investitureStatus =
        memberProfileInvestitureStatus(progressiveClass.investitureStatus);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: classColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: logoAsset != null
                ? Padding(
                    padding: const EdgeInsets.all(6),
                    child: Image.asset(
                      logoAsset,
                      fit: BoxFit.contain,
                      cacheWidth: 108,
                      cacheHeight: 108,
                    ),
                  )
                : Center(
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedSchool,
                      color: classColor,
                      size: 18,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  progressiveClass.name,
                  style: TextStyle(
                    fontSize: SacFontSize.titleSmall,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                  ),
                ),
                if (progress != null)
                  Text(
                    tr('members.profile_view.progress',
                        namedArgs: {'progress': '$progress'}),
                    style: TextStyle(
                      fontSize: SacFontSize.bodySmall,
                      color: c.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (investitureStatus != null)
            _InvestitureBadge(status: investitureStatus),
        ],
      ),
    );
  }
}

class _InvestitureBadge extends StatelessWidget {
  final InvestitureStatus status;

  const _InvestitureBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case InvestitureStatus.investido:
        return SacBadge.success(label: status.label);
      case InvestitureStatus.submittedForValidation:
        return SacBadge.warning(label: status.label);
      case InvestitureStatus.rejected:
      case InvestitureStatus.expired:
        return SacBadge.error(label: status.label);
      case InvestitureStatus.inProgress:
      case InvestitureStatus.clubApproved:
      case InvestitureStatus.coordinatorApproved:
      case InvestitureStatus.fieldApproved:
      case InvestitureStatus.approved:
        return SacBadge.info(label: status.label);
    }
  }
}

// ── Specialties section ────────────────────────────────────────────────────────

class _SpecialtiesSection extends ConsumerWidget {
  final String userId;

  const _SpecialtiesSection({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _MedicalCard(
      icon: HugeIcons.strokeRoundedMedal01,
      title: 'members.profile_view.specialties_title'.tr(),
      iconColor: AppColors.accent,
      child: _SpecialtiesSectionBody(userId: userId),
    );
  }
}

class _SpecialtiesSectionBody extends ConsumerWidget {
  final String userId;

  const _SpecialtiesSectionBody({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(memberHonorsProvider(userId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: SacLoadingSmall(),
      ),
      error: (e, _) => SacErrorState.inline(
        message: 'members.profile_view.load_error'.tr(),
        onRetry: () => ref.invalidate(memberHonorsProvider(userId)),
      ),
      data: (honors) {
        if (honors.isEmpty) {
          return _EmptyLabel('members.profile_view.no_specialties'.tr());
        }

        final validated = honors.where((h) => h.isCompleted).toList();
        final inProgress = honors.where((h) => !h.isCompleted).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (validated.isNotEmpty) ...[
              _SpecialtiesSubheader(
                label: tr('members.profile_view.completed_count',
                    namedArgs: {'count': '${validated.length}'}),
                color: context.sac.onSuccessContainer,
              ),
              const SizedBox(height: 6),
              _ChipWrap(
                items: validated
                    .map((h) => h.honorName ?? 'members.common.specialty'.tr())
                    .toList(),
                tone: _ChipTone.success,
              ),
            ],
            if (validated.isNotEmpty && inProgress.isNotEmpty)
              const SizedBox(height: 10),
            if (inProgress.isNotEmpty) ...[
              _SpecialtiesSubheader(
                label: tr('members.profile_view.in_progress_count',
                    namedArgs: {'count': '${inProgress.length}'}),
                color: context.sac.onWarningContainer,
              ),
              const SizedBox(height: 6),
              _ChipWrap(
                items: inProgress
                    .map((h) => h.honorName ?? 'members.common.specialty'.tr())
                    .toList(),
                tone: _ChipTone.warning,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SpecialtiesSubheader extends StatelessWidget {
  final String label;
  final Color color;

  const _SpecialtiesSubheader({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: SacFontSize.labelSmall,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: 0.3,
      ),
    );
  }
}

// ── Medical info section (role-restricted) ────────────────────────────────────

class _MedicalInfoSection extends ConsumerWidget {
  final String userId;

  const _MedicalInfoSection({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sac;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Text(
                'members.profile_view.medical_info_title'.tr(),
                style: TextStyle(
                  fontSize: SacFontSize.labelSmall,
                  fontWeight: FontWeight.w600,
                  color: c.textTertiary,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: 6),
              SacBadge.error(label: 'members.profile_view.confidential'.tr()),
            ],
          ),
        ),
        _MedicalCard(
          icon: HugeIcons.strokeRoundedFirstAidKit,
          title: 'members.profile_view.allergies_title'.tr(),
          iconColor: AppColors.error,
          child: _AllergiesBody(userId: userId),
        ),
        const SizedBox(height: 10),
        _MedicalCard(
          icon: HugeIcons.strokeRoundedHealth,
          title: 'members.profile_view.diseases_title'.tr(),
          iconColor: AppColors.accent,
          child: _DiseasesBody(userId: userId),
        ),
        const SizedBox(height: 10),
        _MedicalCard(
          icon: HugeIcons.strokeRoundedMedicine01,
          title: 'members.profile_view.medicines_title'.tr(),
          iconColor: AppColors.secondary,
          child: _MedicinesBody(userId: userId),
        ),
        const SizedBox(height: 10),
        _MedicalCard(
          icon: HugeIcons.strokeRoundedContactBook,
          title: 'members.profile_view.emergency_contacts_title'.tr(),
          iconColor: SacAccent.of(context).color,
          child: _EmergencyContactsBody(userId: userId),
        ),
      ],
    );
  }
}

class _MedicalCard extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String title;
  final Color iconColor;
  final Widget child;

  const _MedicalCard({
    required this.icon,
    required this.title,
    required this.iconColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                  ),
                  child: Center(
                    child: HugeIcon(
                      icon: icon,
                      color: iconColor,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: SacFontSize.titleMedium,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: c.borderLight),
          Padding(
            padding: const EdgeInsets.all(14),
            child: child,
          ),
        ],
      ),
    );
  }
}

// ── Medical body widgets ──────────────────────────────────────────────────────

class _AllergiesBody extends ConsumerWidget {
  final String userId;

  const _AllergiesBody({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(memberAllergiesProvider(userId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: SacLoadingSmall(),
      ),
      error: (e, _) => _medicalLoadError(
        e,
        onRetry: () => ref.invalidate(memberAllergiesProvider(userId)),
      ),
      data: (allergies) => allergies.isEmpty
          ? _EmptyLabel('members.profile_view.no_allergies'.tr())
          : _ChipWrap(
              items: allergies.map((a) => a.name).toList(),
              tone: _ChipTone.error,
            ),
    );
  }
}

class _DiseasesBody extends ConsumerWidget {
  final String userId;

  const _DiseasesBody({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(memberDiseasesProvider(userId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: SacLoadingSmall(),
      ),
      error: (e, _) => _medicalLoadError(
        e,
        onRetry: () => ref.invalidate(memberDiseasesProvider(userId)),
      ),
      data: (diseases) => diseases.isEmpty
          ? _EmptyLabel('members.profile_view.no_diseases'.tr())
          : _ChipWrap(
              items: diseases.map((d) => d.name).toList(),
              tone: _ChipTone.warning,
            ),
    );
  }
}

class _MedicinesBody extends ConsumerWidget {
  final String userId;

  const _MedicinesBody({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(memberMedicinesProvider(userId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: SacLoadingSmall(),
      ),
      error: (e, _) => _medicalLoadError(
        e,
        onRetry: () => ref.invalidate(memberMedicinesProvider(userId)),
      ),
      data: (medicines) => medicines.isEmpty
          ? _EmptyLabel('members.profile_view.no_medicines'.tr())
          : _ChipWrap(
              items: medicines.map((m) => m.name).toList(),
              tone: _ChipTone.success,
            ),
    );
  }
}

class _EmergencyContactsBody extends ConsumerWidget {
  final String userId;

  const _EmergencyContactsBody({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sac;
    final async = ref.watch(memberEmergencyContactsProvider(userId));

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: SacLoadingSmall(),
      ),
      error: (e, _) => _medicalLoadError(
        e,
        onRetry: () => ref.invalidate(memberEmergencyContactsProvider(userId)),
      ),
      data: (contacts) {
        if (contacts.isEmpty) {
          return _EmptyLabel('members.profile_view.no_emergency_contacts'.tr());
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: contacts.map((contact) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: SacAccent.of(context).light,
                      shape: BoxShape.circle,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      child: SacInkWell(
                        customBorder: const CircleBorder(),
                        onTap: () =>
                            _openEmergencyContactDialer(context, contact.phone),
                        child: Tooltip(
                          message:
                              'members.profile_view.call_contact_tooltip'.tr(),
                          child: Center(
                            child: HugeIcon(
                              icon: HugeIcons.strokeRoundedCall,
                              color: SacAccent.of(context).dark,
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          contact.name,
                          style: TextStyle(
                            fontSize: SacFontSize.titleSmall,
                            fontWeight: FontWeight.w600,
                            color: c.text,
                          ),
                        ),
                        Text(
                          '${contact.relationshipTypeName ?? contact.relationshipTypeId} · ${contact.phone}',
                          style: TextStyle(
                            fontSize: SacFontSize.bodySmall,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> _openEmergencyContactDialer(
    BuildContext context,
    String phone,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = memberPhoneDialUri(phone);
    final launched = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!launched && context.mounted) {
      SacSnackBar.showMessenger(
          messenger, 'members.profile_view.call_contact_failed'.tr(),
          isError: true);
    }
  }
}

// ── Shared micro-widgets ──────────────────────────────────────────────────────

enum _ChipTone { success, warning, error }

class _ChipWrap extends StatelessWidget {
  final List<String> items;
  final _ChipTone tone;

  const _ChipWrap({required this.items, required this.tone});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final (Color chipColor, Color textColor) = switch (tone) {
      _ChipTone.success => (c.successContainer, c.onSuccessContainer),
      _ChipTone.warning => (c.warningContainer, c.onWarningContainer),
      _ChipTone.error => (c.errorContainer, c.onErrorContainer),
    };
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: items.map((name) {
        return Chip(
          label: Text(
            name,
            style: TextStyle(
              fontSize: SacFontSize.bodySmall,
              color: textColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          backgroundColor: chipColor,
          side: BorderSide(color: textColor.withValues(alpha: 0.3)),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 4),
        );
      }).toList(),
    );
  }
}

/// Error de una tarjeta médica. Un 403 en el perfil de un aspirante significa
/// «todavía sin acceso» (se abre al aprobar la solicitud), no un fallo: sin
/// «Reintentar». Cualquier otro error conserva el aviso con reintento.
Widget _medicalLoadError(Object error, {required VoidCallback onRetry}) {
  if (isForbiddenFailure(error)) {
    return _EmptyLabel(
        'members.profile_view.medical_available_on_approval'.tr());
  }
  return SacErrorState.inline(
    message: 'members.profile_view.load_error'.tr(),
    onRetry: onRetry,
  );
}

class _EmptyLabel extends StatelessWidget {
  final String text;

  const _EmptyLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: SacFontSize.titleSmall,
        color: context.sac.textTertiary,
        fontStyle: FontStyle.italic,
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _MemberProfileHeader extends StatelessWidget {
  final ClubMember member;
  final bool isEnrolled;
  final List<String> roleNames;

  const _MemberProfileHeader({
    required this.member,
    required this.isEnrolled,
    required this.roleNames,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SacMemberAvatar(
          imageUrl: member.avatar,
          name: member.fullName,
          size: 94,
          ring: true,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                member.fullName,
                style: TextStyle(
                  fontSize: SacFontSize.headlineSmall,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                  letterSpacing: -0.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final role in roleNames)
                    SacBadge(
                      label: RoleUtils.translate(role, gender: member.gender),
                      variant: SacBadgeVariant.primary,
                    ),
                  if (member.currentClass != null)
                    SacBadge(
                      label: member.currentClass!,
                      variant: SacBadgeVariant.secondary,
                    ),
                  SacBadge(
                    label: isEnrolled
                        ? 'members.common.enrolled'.tr()
                        : 'members.common.not_enrolled'.tr(),
                    variant: isEnrolled
                        ? SacBadgeVariant.secondary
                        : SacBadgeVariant.neutral,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
