import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/features/auth/domain/utils/authorization_utils.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/profile/presentation/widgets/blood_type_selector.dart';
import '../providers/personal_info_providers.dart';
import 'emergency_contacts_view.dart';
import 'allergies_selection_view.dart';
import 'diseases_selection_view.dart';
import 'medicines_selection_view.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import '../utils/acting_copy.dart';
import 'package:sacdia_app/core/widgets/sac_date_picker.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

/// Vista del paso 2: Información Personal - Estilo "Scout Vibrante"
///
/// Sin Scaffold interno. Usa SacCard para secciones, chips para género,
/// date pickers limpios. Indicador de progreso de secciones completadas.
/// Title uses responsive font size for small phones.
class PersonalInfoStepView extends ConsumerStatefulWidget {
  const PersonalInfoStepView({
    super.key,
    required this.canReadSensitiveData,
    required this.canManageAdministrativeCompletion,
    required this.targetUserId,
  });

  final bool canReadSensitiveData;
  final bool canManageAdministrativeCompletion;
  final String targetUserId;

  @override
  ConsumerState<PersonalInfoStepView> createState() =>
      _PersonalInfoStepViewState();
}

class _PersonalInfoStepViewState extends ConsumerState<PersonalInfoStepView> {
  final _formKey = GlobalKey<FormState>();
  bool _personalInfoSeeded = false;

  void _seedPersonalInfo(PersonalInfoSnapshot snapshot) {
    if (_personalInfoSeeded) return;

    final current = ref.read(personalInfoFormProvider);
    if (current.hasAnyInput) {
      _personalInfoSeeded = true;
      return;
    }

    ref.read(personalInfoFormProvider.notifier).state =
        PersonalInfoFormState.fromSnapshot(snapshot);
    _personalInfoSeeded = true;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.canReadSensitiveData) {
      ref.listen<AsyncValue<PersonalInfoSnapshot?>>(
        personalInfoSnapshotProvider,
        (_, next) {
          final snapshot = next.value;
          if (snapshot != null) _seedPersonalInfo(snapshot);
        },
      );
      ref.watch(personalInfoSnapshotProvider);
    }

    final authUser = ref.watch(authNotifierProvider.select((v) => v.value));
    final formState = ref.watch(personalInfoFormProvider);
    final contactsAsync = ref.watch(emergencyContactsProvider);
    final selectedAllergies = ref.watch(selectedAllergiesProvider);
    final selectedDiseases = ref.watch(selectedDiseasesProvider);
    final selectedMedicines = ref.watch(selectedMedicinesProvider);
    final canComplete = ref.watch(canCompleteStep2Provider);
    final canReadEmergencyContacts = canReadSensitiveUserFamilyForUser(
      authUser,
      targetUserId: widget.targetUserId,
      family: SensitiveUserFamily.emergencyContacts,
    );
    final canReadHealth = canReadSensitiveUserFamilyForUser(
      authUser,
      targetUserId: widget.targetUserId,
      family: SensitiveUserFamily.health,
    );
    final userAllergiesAsync =
        canReadHealth ? ref.watch(userAllergiesProvider) : null;
    final userDiseasesAsync =
        canReadHealth ? ref.watch(userDiseasesProvider) : null;
    final userMedicinesAsync =
        canReadHealth ? ref.watch(userMedicinesProvider) : null;
    final healthNone = canReadHealth
        ? ref.watch(healthNoneStateProvider).value ?? const HealthNoneState()
        : const HealthNoneState();
    final allergiesCount =
        userAllergiesAsync?.value?.length ?? selectedAllergies.length;
    final diseasesCount =
        userDiseasesAsync?.value?.length ?? selectedDiseases.length;
    final medicinesCount =
        userMedicinesAsync?.value?.length ?? selectedMedicines.length;

    // Responsive title style — smaller on very small phones
    final titleStyle = Responsive.isSmallPhone(context)
        ? Theme.of(context).textTheme.headlineLarge
        : Theme.of(context).textTheme.displayMedium;

    final hPad = Responsive.horizontalPadding(context);
    // Tutor actuando por un menor: el texto pasa a tercera persona.
    final actingName = actingCopyName(ref);
    // Un adolescente supervisado no puede cambiar su fecha de nacimiento: solo
    // su tutor. Se muestra en solo lectura.
    final birthdayLocked = ref.watch(
      authNotifierProvider.select(
        (v) => v.value?.principal?.kind == PrincipalKind.supervisedUser,
      ),
    );

    return Form(
      key: _formKey,
      child: ListView(
        padding: EdgeInsets.symmetric(horizontal: hPad),
        children: [
          const SizedBox(height: 8),

          // Title
          Text(
            postRegistrationCopy('post_registration.personal_info.title',
                actingName: actingName),
            style: titleStyle,
          ),
          const SizedBox(height: 8),
          Text(
            postRegistrationCopy('post_registration.personal_info.subtitle',
                actingName: actingName),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.sac.textSecondary,
                ),
          ),
          const SizedBox(height: 24),

          if (!widget.canReadSensitiveData &&
              widget.canManageAdministrativeCompletion) ...[
            SacCard(
              backgroundColor: context.sac.warningContainer,
              borderColor:
                  context.sac.onWarningContainer.withValues(alpha: 0.3),
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedInformationCircle,
                    size: 18,
                    color: context.sac.onWarningContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('post_registration.personal_info.admin_restricted_notice'),
                      style: TextStyle(
                        fontSize: SacFontSize.bodyMedium,
                        color: context.sac.onWarningContainer,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Progress indicator
          /*SacProgressBar(
            progress: _completedSections / 3,
            label: '$_completedSections de 3',
            height: 6,
          ),
          const SizedBox(height: 24), */

          if (widget.canReadSensitiveData) ...[
            // === Section 1: Basic Data ===
            _SectionHeader(
              icon: HugeIcons.strokeRoundedUser,
              title: tr(
                  'post_registration.personal_info.basic_data.section_title'),
              isCompleted:
                  formState.gender != null && formState.birthdate != null,
            ),
            const SizedBox(height: 12),
            Text(
              tr('post_registration.personal_info.gender.label'),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: context.sac.textSecondary,
                  ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _GenderChip(
                  label: tr('post_registration.personal_info.gender.male'),
                  icon: HugeIcons.strokeRoundedUser,
                  isSelected: formState.gender == 'M',
                  onTap: () {
                    ref.read(personalInfoFormProvider.notifier).state =
                        formState.copyWith(gender: 'M');
                  },
                ),
                const SizedBox(width: 12),
                _GenderChip(
                  label: tr('post_registration.personal_info.gender.female'),
                  icon: HugeIcons.strokeRoundedUser,
                  isSelected: formState.gender == 'F',
                  onTap: () {
                    ref.read(personalInfoFormProvider.notifier).state =
                        formState.copyWith(gender: 'F');
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            _DatePickerCard(
              label: tr('post_registration.personal_info.birth.label'),
              icon: HugeIcons.strokeRoundedBirthdayCake,
              date: formState.birthdate,
              onTap: birthdayLocked ? null : () => _selectBirthdate(context),
              locked: birthdayLocked,
            ),
            if (birthdayLocked) ...[
              const SizedBox(height: 6),
              Text(
                'post_registration.personal_info.birth.read_only_hint'.tr(),
                key: const ValueKey('birthday_read_only_hint'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.sac.textSecondary,
                    ),
              ),
            ],
            const SizedBox(height: 16),
            SacCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SacPressable(
                listenOnly: true,
                child: Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      enableFeedback: false,
                      title: Text(
                        postRegistrationCopy(
                            'post_registration.personal_info.baptism.toggle_label',
                            actingName: actingName),
                        style: const TextStyle(
                          fontSize: SacFontSize.titleMedium,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      value: formState.baptized,
                      activeTrackColor: SacAccent.of(context).light,
                      thumbColor:
                          WidgetStatePropertyAll(SacAccent.of(context).color),
                      contentPadding: EdgeInsets.zero,
                      onChanged: (value) {
                        ref.read(personalInfoFormProvider.notifier).state =
                            formState.copyWith(
                          baptized: value,
                          baptismDate: value ? formState.baptismDate : null,
                        );
                      },
                    )),
              ),
            ),
            if (formState.baptized) ...[
              const SizedBox(height: 12),
              _DatePickerCard(
                label: tr('post_registration.personal_info.baptism.label'),
                icon: HugeIcons.strokeRoundedBlood,
                date: formState.baptismDate,
                onTap: () => _selectBaptismDate(context),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              tr('post_registration.personal_info.blood.label'),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: context.sac.textSecondary,
                  ),
            ),
            const SizedBox(height: 8),
            _BloodTypeCard(
              bloodType: formState.bloodType,
              onTap: () => _selectBloodType(context),
            ),
            const SizedBox(height: 28),
          ],

          if (canReadEmergencyContacts) ...[
            // === Section 2: Emergency Contacts ===
            _SectionHeader(
              icon: HugeIcons.strokeRoundedCall02,
              title: tr(
                  'post_registration.personal_info.emergency_contacts.section_title'),
              isCompleted: contactsAsync.hasValue &&
                  (contactsAsync.value?.isNotEmpty ?? false),
            ),
            const SizedBox(height: 8),
            Text(
              tr('post_registration.personal_info.emergency_contacts.hint'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.sac.textTertiary,
                  ),
            ),
            const SizedBox(height: 12),
            contactsAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: SacLoadingSmall(),
                ),
              ),
              error: (error, _) => _ErrorCard(message: userErrorMessage(error)),
              data: (contacts) => SacCard(
                onTap: () => _navigateToEmergencyContacts(),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: contacts.isEmpty
                            ? context.sac.surfaceVariant
                            : SacAccent.of(context).light,
                        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                      ),
                      child: Center(
                        child: HugeIcon(
                          icon: HugeIcons.strokeRoundedContactBook,
                          size: 20,
                          color: contacts.isEmpty
                              ? context.sac.textTertiary
                              : SacAccent.of(context).color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            contacts.isEmpty
                                ? tr(
                                    'post_registration.personal_info.emergency_contacts.empty')
                                : 'post_registration.personal_info.emergency_contacts.count'
                                    .plural(contacts.length, name: 'count'),
                            style: const TextStyle(
                              fontSize: SacFontSize.titleMedium,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (contacts.isEmpty)
                            Text(
                              tr('post_registration.personal_info.emergency_contacts.required_hint'),
                              style: TextStyle(
                                fontSize: SacFontSize.bodySmall,
                                color: context.sac.onWarningContainer,
                              ),
                            ),
                        ],
                      ),
                    ),
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedArrowRight01,
                      color: context.sac.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          if (canReadHealth) ...[
            // === Section 3: Medical Info ===
            _SectionHeader(
              icon: HugeIcons.strokeRoundedFirstAidKit,
              title: tr('post_registration.personal_info.health.section_title'),
              subtitle: tr('post_registration.personal_info.health.optional'),
              isCompleted: allergiesCount > 0 ||
                  diseasesCount > 0 ||
                  medicinesCount > 0 ||
                  healthNone.any,
            ),
            const SizedBox(height: 12),
            SacCard(
              onTap: () => _navigateToAllergiesSelection(),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: allergiesCount > 0 || healthNone.allergies
                          ? context.sac.errorContainer
                          : context.sac.surfaceVariant,
                      borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                    ),
                    child: Center(
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedBandage,
                        size: 20,
                        color: allergiesCount > 0 || healthNone.allergies
                            ? context.sac.onErrorContainer
                            : context.sac.textTertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      allergiesCount > 0
                          ? 'post_registration.personal_info.health.allergies_count'
                              .plural(allergiesCount, name: 'count')
                          : healthNone.allergies
                              ? tr(
                                  'post_registration.health.allergies.no_allergies_toggle_label')
                              : tr(
                                  'post_registration.personal_info.health.allergies_empty'),
                      style: const TextStyle(
                        fontSize: SacFontSize.titleMedium,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight01,
                    color: context.sac.textTertiary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SacCard(
              onTap: () => _navigateToDiseasesSelection(),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: diseasesCount > 0 || healthNone.diseases
                          ? context.sac.warningContainer
                          : context.sac.surfaceVariant,
                      borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                    ),
                    child: Center(
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedStethoscope,
                        size: 20,
                        color: diseasesCount > 0 || healthNone.diseases
                            ? context.sac.onWarningContainer
                            : context.sac.textTertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      diseasesCount > 0
                          ? 'post_registration.personal_info.health.diseases_count'
                              .plural(diseasesCount, name: 'count')
                          : healthNone.diseases
                              ? tr(
                                  'post_registration.health.diseases.no_diseases_toggle_label')
                              : tr(
                                  'post_registration.personal_info.health.diseases_empty'),
                      style: const TextStyle(
                        fontSize: SacFontSize.titleMedium,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight01,
                    color: context.sac.textTertiary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SacCard(
              onTap: () => _navigateToMedicinesSelection(),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: medicinesCount > 0 || healthNone.medicines
                          ? context.sac.successContainer
                          : context.sac.surfaceVariant,
                      borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                    ),
                    child: Center(
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedMedicine01,
                        size: 20,
                        color: medicinesCount > 0 || healthNone.medicines
                            ? context.sac.onSuccessContainer
                            : context.sac.textTertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      medicinesCount > 0
                          ? 'post_registration.personal_info.health.medicines_count'
                              .plural(medicinesCount, name: 'count')
                          : healthNone.medicines
                              ? tr(
                                  'post_registration.health.medicines.no_medicines_toggle_label')
                              : tr(
                                  'post_registration.personal_info.health.medicines_empty'),
                      style: const TextStyle(
                        fontSize: SacFontSize.titleMedium,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight01,
                    color: context.sac.textTertiary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Warning if incomplete
          if (widget.canReadSensitiveData && !canComplete)
            SacCard(
              backgroundColor: context.sac.warningContainer,
              borderColor:
                  context.sac.onWarningContainer.withValues(alpha: 0.3),
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  HugeIcon(
                      icon: HugeIcons.strokeRoundedAlertCircle,
                      size: 18,
                      color: context.sac.onWarningContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('post_registration.personal_info.validation.complete_required'),
                      style: TextStyle(
                        fontSize: SacFontSize.bodyMedium,
                        color: context.sac.onWarningContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _selectBirthdate(BuildContext context) async {
    final now = DateTime.now();
    final minDate = DateTime(now.year - 99, now.month, now.day);
    final maxDate = DateTime(now.year - 3, now.month, now.day);
    final current = ref.read(personalInfoFormProvider).birthdate;
    final initialDate = current ?? maxDate;

    final picked = await showSacDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: minDate,
      lastDate: maxDate,
      initialDatePickerMode:
          current == null ? DatePickerMode.year : DatePickerMode.day,
      helpText: tr('post_registration.personal_info.birth.date_picker_help'),
      cancelText: tr('post_registration.personal_info.date.cancel'),
      confirmText: tr('post_registration.personal_info.date.confirm'),
    );
    if (picked != null) {
      ref.read(personalInfoFormProvider.notifier).state =
          ref.read(personalInfoFormProvider).copyWith(birthdate: picked);
    }
  }

  Future<void> _selectBloodType(BuildContext context) async {
    final current = ref.read(personalInfoFormProvider).bloodType;
    final picked = await showBloodTypeSelector(context, current: current);
    if (picked == null) return;
    ref.read(personalInfoFormProvider.notifier).state =
        ref.read(personalInfoFormProvider).copyWith(bloodType: picked);
  }

  Future<void> _selectBaptismDate(BuildContext context) async {
    final birthdate = ref.read(personalInfoFormProvider).birthdate;
    final now = DateTime.now();
    final current = ref.read(personalInfoFormProvider).baptismDate;
    final initialDate = current ?? now;

    final picked = await showSacDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: birthdate ?? DateTime(1900),
      lastDate: now,
      initialDatePickerMode:
          current == null ? DatePickerMode.year : DatePickerMode.day,
      helpText: tr('post_registration.personal_info.baptism.date_picker_help'),
      cancelText: tr('post_registration.personal_info.date.cancel'),
      confirmText: tr('post_registration.personal_info.date.confirm'),
    );
    if (picked != null) {
      ref.read(personalInfoFormProvider.notifier).state =
          ref.read(personalInfoFormProvider).copyWith(baptismDate: picked);
    }
  }

  Future<void> _navigateToEmergencyContacts() async {
    await Navigator.of(context).push(
      SacSharedAxisRoute(
        builder: (context) => const EmergencyContactsView(),
      ),
    );
  }

  Future<void> _navigateToAllergiesSelection() async {
    await Navigator.of(context).push(
      SacSharedAxisRoute(
        builder: (context) => const AllergiesSelectionView(),
      ),
    );
  }

  Future<void> _navigateToDiseasesSelection() async {
    await Navigator.of(context).push(
      SacSharedAxisRoute(
        builder: (context) => const DiseasesSelectionView(),
      ),
    );
  }

  Future<void> _navigateToMedicinesSelection() async {
    await Navigator.of(context).push(
      SacSharedAxisRoute(
        builder: (context) => const MedicinesSelectionView(),
      ),
    );
  }
}

/// Header de sección con ícono, título y badge de completado.
class _SectionHeader extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String? subtitle;
  final bool isCompleted;

  const _SectionHeader({
    required this.icon,
    required this.title,
    this.subtitle,
    this.isCompleted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        buildIcon(icon, size: 20, color: SacAccent.of(context).color),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        if (subtitle != null) ...[
          const SizedBox(width: 6),
          Text(
            '($subtitle)',
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              color: context.sac.textTertiary,
            ),
          ),
        ],
        const Spacer(),
        if (isCompleted)
          Container(
            width: 22,
            height: 22,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.secondary,
            ),
            child: Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedTick02,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }
}

/// Chip selector de género.
class _GenderChip extends StatelessWidget {
  final String label;
  final dynamic icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _GenderChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color:
                isSelected ? SacAccent.of(context).light : context.sac.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusSM),
            border: Border.all(
              color:
                  isSelected ? SacAccent.of(context).color : context.sac.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              buildIcon(
                icon,
                size: 20,
                color: isSelected
                    ? SacAccent.of(context).color
                    : context.sac.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: SacFontSize.titleSmall,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected
                      ? SacAccent.of(context).color
                      : context.sac.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Card para seleccionar fecha.
class _DatePickerCard extends StatelessWidget {
  final String label;
  final dynamic icon;
  final DateTime? date;
  final VoidCallback? onTap;

  /// Solo lectura: no se abre el selector y el candado sustituye al calendario.
  final bool locked;

  const _DatePickerCard({
    required this.label,
    required this.icon,
    required this.date,
    required this.onTap,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    return SacCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: date != null
                  ? SacAccent.of(context).light
                  : context.sac.surfaceVariant,
              borderRadius: BorderRadius.circular(AppTheme.radiusXS),
            ),
            child: buildIcon(
              icon,
              size: 20,
              color: date != null
                  ? SacAccent.of(context).color
                  : context.sac.textTertiary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: SacFontSize.bodySmall,
                    color: context.sac.textTertiary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  date != null
                      ? DateFormat.yMMMMd(
                          Localizations.localeOf(context).toString(),
                        ).format(date!)
                      : tr('post_registration.personal_info.birth.select_date'),
                  style: TextStyle(
                    fontSize: SacFontSize.titleMedium,
                    fontWeight: FontWeight.w500,
                    color: date != null
                        ? context.sac.text
                        : context.sac.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          HugeIcon(
            icon: locked
                ? HugeIcons.strokeRoundedSquareLock02
                : HugeIcons.strokeRoundedCalendar01,
            size: 18,
            color: context.sac.textTertiary,
          ),
        ],
      ),
    );
  }
}

/// Card para mostrar y seleccionar tipo de sangre.
class _BloodTypeCard extends StatelessWidget {
  final BloodType? bloodType;
  final VoidCallback onTap;

  const _BloodTypeCard({required this.bloodType, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final selected = bloodType != null;
    return SacCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: selected
                  ? context.sac.errorContainer
                  : context.sac.surfaceVariant,
              borderRadius: BorderRadius.circular(AppTheme.radiusXS),
            ),
            child: Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedBlood,
                size: 20,
                color: selected
                    ? context.sac.onErrorContainer
                    : context.sac.textTertiary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              selected
                  ? bloodType!.display
                  : tr('post_registration.personal_info.blood.empty'),
              style: TextStyle(
                fontSize: SacFontSize.titleMedium,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? context.sac.text : context.sac.textTertiary,
                letterSpacing: selected ? 0.4 : 0,
              ),
            ),
          ),
          HugeIcon(
            icon: HugeIcons.strokeRoundedArrowRight01,
            color: context.sac.textTertiary,
          ),
        ],
      ),
    );
  }
}

/// Card de error simple.
class _ErrorCard extends StatelessWidget {
  final String message;
  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return SacCard(
      backgroundColor: c.errorContainer,
      borderColor: c.onErrorContainer.withValues(alpha: 0.3),
      padding: const EdgeInsets.all(12),
      child: Text(
        message,
        style: TextStyle(
            color: c.onErrorContainer, fontSize: SacFontSize.bodyMedium),
      ),
    );
  }
}
