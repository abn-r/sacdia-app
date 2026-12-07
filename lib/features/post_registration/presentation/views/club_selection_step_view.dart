import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import '../../data/models/country_model.dart';
import '../../data/models/union_model.dart';
import '../../data/models/local_field_model.dart';
import '../../data/models/club_model.dart';
import '../../data/models/club_section_model.dart';
import '../../data/models/class_model.dart';
import '../providers/club_selection_providers.dart';
import '../utils/progressive_class_logo_asset.dart';
import '../widgets/bottom_sheet_picker.dart';
import '../widgets/acting_consent_form_card.dart';
import '../widgets/club_type_selector.dart';
import '../widgets/guardian_only_exit.dart';
import '../widgets/membership_outcome_notice.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import '../utils/acting_copy.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

/// Vista del paso 3: Selección de club - Estilo "Scout Vibrante"
///
/// Pickers en cascada (bottom sheet modal) para ubicación, club y clase
/// progresiva. Sin Scaffold interno, usa SacCard para contenedores.
/// Title uses responsive font size for small phones.
class ClubSelectionStepView extends ConsumerStatefulWidget {
  final bool isClubTransfer;
  final String? preservedClassName;

  /// Club hidden from the club list. A transfer passes the member's current
  /// club: moving to it is never valid (same section or another club type).
  final int? excludedClubId;

  const ClubSelectionStepView({
    super.key,
    this.isClubTransfer = false,
    this.preservedClassName,
    this.excludedClubId,
  });

  @override
  ConsumerState<ClubSelectionStepView> createState() =>
      _ClubSelectionStepViewState();
}

class _ClubSelectionStepViewState extends ConsumerState<ClubSelectionStepView> {
  // ─── helpers ────────────────────────────────────────────────────────────────

  List<PickerItem> _toPickerItems<T>(
    List<T> items,
    int Function(T) getId,
    String Function(T) getName,
  ) =>
      items.map((e) => PickerItem(id: getId(e), name: getName(e))).toList();

  // ─── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final countriesAsync = ref.watch(countriesProvider);
    final unionsAsync = ref.watch(unionsProvider);
    final localFieldsAsync = ref.watch(localFieldsProvider);
    final clubsAsync = ref.watch(clubsProvider);
    final classesAsync = widget.isClubTransfer
        ? const AsyncValue.data(<ClassModel>[])
        : ref.watch(classesProvider);

    final selectedCountryId = ref.watch(selectedCountryProvider);
    final selectedUnionId = ref.watch(selectedUnionProvider);
    final selectedLocalFieldId = ref.watch(selectedLocalFieldProvider);
    final selectedClubId = ref.watch(selectedClubProvider);
    final selectedClassId =
        widget.isClubTransfer ? null : ref.watch(selectedClassProvider);

    final isSaving = ref.watch(isSavingStep3Provider);

    // Resolved display names for the fields
    final selectedCountryName = countriesAsync.value
        ?.where((c) => c.id == selectedCountryId)
        .map((c) => c.name)
        .firstOrNull;

    final selectedUnionName = unionsAsync.value
        ?.where((u) => u.id == selectedUnionId)
        .map((u) => u.name)
        .firstOrNull;

    final selectedLocalFieldName = localFieldsAsync.value
        ?.where((lf) => lf.id == selectedLocalFieldId)
        .map((lf) => lf.name)
        .firstOrNull;

    final selectedClubName = clubsAsync.value
        ?.where((c) => c.id == selectedClubId)
        .map((c) => c.name)
        .firstOrNull;

    final selectedClassName = classesAsync.value
        ?.where((c) => c.id == selectedClassId)
        .map((c) => c.name)
        .firstOrNull;
    final selectedClassLogoAsset = classesAsync.value
        ?.where((c) => c.id == selectedClassId)
        .map(progressiveClassLogoAsset)
        .firstOrNull;

    // Responsive title style — smaller on very small phones
    final titleStyle = Responsive.isSmallPhone(context)
        ? Theme.of(context).textTheme.headlineLarge
        : Theme.of(context).textTheme.displayMedium;

    final hPad = Responsive.horizontalPadding(context);
    // Tutor actuando por un menor: el texto pasa a tercera persona.
    final actingName = actingCopyName(ref);

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.symmetric(horizontal: hPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),

          // Title
          Text(
            widget.isClubTransfer
                ? 'transfers.form.club_selection_title'.tr()
                : postRegistrationCopy('post_registration.club_selection.title',
                    actingName: actingName),
            style: titleStyle,
          ),
          const SizedBox(height: 8),
          Text(
            widget.isClubTransfer
                ? 'transfers.form.club_selection_subtitle'.tr()
                : postRegistrationCopy(
                    'post_registration.club_selection.subtitle',
                    actingName: actingName),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.sac.textSecondary,
                ),
          ),
          // R5-04: la solicitud anterior se rechazó o venció.
          if (!widget.isClubTransfer) const MembershipOutcomeNotice(),
          const SizedBox(height: 32),

          // ── Location section header ──────────────────────────────────────
          Row(
            children: [
              HugeIcon(
                  icon: HugeIcons.strokeRoundedLocation01,
                  size: 20,
                  color: SacAccent.of(context).color),
              const SizedBox(width: 8),
              Text(
                'post_registration.club_selection.location'.tr(),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── País ────────────────────────────────────────────────────────
          countriesAsync.when(
            data: (countries) {
              final items = _toPickerItems<CountryModel>(
                  countries, (c) => c.id, (c) => c.name);
              return PickerField(
                label: 'post_registration.club_selection.country'.tr(),
                hint: 'post_registration.club_selection.select_country'.tr(),
                icon: HugeIcons.strokeRoundedGlobe02,
                selectedName: selectedCountryName,
                enabled: !isSaving,
                onTap: () async {
                  final picked = await showPickerSheet(
                    context: context,
                    title:
                        'post_registration.club_selection.select_country'.tr(),
                    items: items,
                    selectedId: selectedCountryId,
                    searchHint:
                        'post_registration.club_selection.search_country'.tr(),
                    icon: HugeIcons.strokeRoundedGlobe02,
                  );
                  if (picked != null && picked != selectedCountryId) {
                    ref.read(selectedCountryProvider.notifier).state = picked;
                    ref.read(selectedUnionProvider.notifier).state = null;
                    ref.read(selectedLocalFieldProvider.notifier).state = null;
                    ref.read(selectedClubProvider.notifier).state = null;
                  }
                },
              );
            },
            loading: () => PickerField(
              label: 'post_registration.club_selection.country'.tr(),
              hint: 'post_registration.club_selection.loading_countries'.tr(),
              icon: HugeIcons.strokeRoundedGlobe02,
              isLoading: true,
            ),
            error: (error, _) => _buildErrorText(
                'post_registration.club_selection.error_loading_countries'
                    .tr(namedArgs: {'error': userErrorMessage(error)})),
          ),

          // ── Unión ────────────────────────────────────────────────────────
          // Cada slot se queda siempre en el árbol (deshabilitado hasta que
          // tiene su padre): insertarlo o quitarlo al cargar mueve los campos
          // bajo el dedo y desplaza el scroll.
          const SizedBox(height: 16),
          if (selectedCountryId == null)
            _buildPlaceholderField(
              label: 'post_registration.club_selection.union'.tr(),
              hint: 'post_registration.club_selection.select_union'.tr(),
              icon: HugeIcons.strokeRoundedHierarchyCircle01,
            )
          else
            unionsAsync.when(
              data: (unions) {
                if (unions.isEmpty) {
                  return _buildEmptyText(
                      'post_registration.club_selection.no_unions'.tr());
                }
                final items = _toPickerItems<UnionModel>(
                    unions, (u) => u.id, (u) => u.name);
                return PickerField(
                  label: 'post_registration.club_selection.union'.tr(),
                  hint: 'post_registration.club_selection.select_union'.tr(),
                  icon: HugeIcons.strokeRoundedHierarchyCircle01,
                  selectedName: selectedUnionName,
                  enabled: !isSaving,
                  onTap: () async {
                    final picked = await showPickerSheet(
                      context: context,
                      title:
                          'post_registration.club_selection.select_union'.tr(),
                      items: items,
                      selectedId: selectedUnionId,
                      searchHint:
                          'post_registration.club_selection.search_union'.tr(),
                      icon: HugeIcons.strokeRoundedHierarchyCircle01,
                    );
                    if (picked != null && picked != selectedUnionId) {
                      ref.read(selectedUnionProvider.notifier).state = picked;
                      ref.read(selectedLocalFieldProvider.notifier).state =
                          null;
                      ref.read(selectedClubProvider.notifier).state = null;
                    }
                  },
                );
              },
              loading: () => PickerField(
                label: 'post_registration.club_selection.union'.tr(),
                hint: 'post_registration.club_selection.loading_unions'.tr(),
                icon: HugeIcons.strokeRoundedHierarchyCircle01,
                isLoading: true,
              ),
              error: (error, _) => _buildErrorText(
                  'post_registration.club_selection.error_loading_unions'
                      .tr(namedArgs: {'error': userErrorMessage(error)})),
            ),

          // ── Campo Local ──────────────────────────────────────────────────
          const SizedBox(height: 16),
          if (selectedUnionId == null)
            _buildPlaceholderField(
              label: 'post_registration.club_selection.local_field'.tr(),
              hint: 'post_registration.club_selection.select_local_field'.tr(),
              icon: HugeIcons.strokeRoundedLocation01,
            )
          else
            localFieldsAsync.when(
              data: (localFields) {
                if (localFields.isEmpty) {
                  return _buildEmptyText(
                      'post_registration.club_selection.no_local_fields'.tr());
                }
                final items = _toPickerItems<LocalFieldModel>(
                    localFields, (lf) => lf.id, (lf) => lf.name);
                return PickerField(
                  label: 'post_registration.club_selection.local_field'.tr(),
                  hint: 'post_registration.club_selection.select_local_field'
                      .tr(),
                  icon: HugeIcons.strokeRoundedLocation01,
                  selectedName: selectedLocalFieldName,
                  enabled: !isSaving,
                  onTap: () async {
                    final picked = await showPickerSheet(
                      context: context,
                      title:
                          'post_registration.club_selection.select_local_field'
                              .tr(),
                      items: items,
                      selectedId: selectedLocalFieldId,
                      searchHint:
                          'post_registration.club_selection.search_local_field'
                              .tr(),
                      icon: HugeIcons.strokeRoundedLocation01,
                    );
                    if (picked != null && picked != selectedLocalFieldId) {
                      ref.read(selectedLocalFieldProvider.notifier).state =
                          picked;
                      ref.read(selectedClubProvider.notifier).state = null;
                    }
                  },
                );
              },
              loading: () => PickerField(
                label: 'post_registration.club_selection.local_field'.tr(),
                hint: 'post_registration.club_selection.loading_local_fields'
                    .tr(),
                icon: HugeIcons.strokeRoundedLocation01,
                isLoading: true,
              ),
              error: (error, _) => _buildErrorText(
                  'post_registration.club_selection.error_loading_local_fields'
                      .tr(namedArgs: {'error': userErrorMessage(error)})),
            ),

          // ── Club section ─────────────────────────────────────────────────
          const SizedBox(height: 24),
          Row(
            children: [
              HugeIcon(
                  icon: HugeIcons.strokeRoundedUserGroup,
                  size: 20,
                  color: SacAccent.of(context).color),
              const SizedBox(width: 8),
              Text(
                'post_registration.club_selection.your_club'.tr(),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (selectedLocalFieldId == null)
            _buildPlaceholderField(
              label: 'post_registration.club_selection.club'.tr(),
              hint: 'post_registration.club_selection.select_club'.tr(),
              icon: HugeIcons.strokeRoundedUserGroup,
            )
          else
            clubsAsync.when(
              data: (allClubs) {
                final clubs = widget.excludedClubId == null
                    ? allClubs
                    : allClubs
                        .where((c) => c.id != widget.excludedClubId)
                        .toList();
                if (clubs.isEmpty) {
                  return _buildEmptyText(
                      'post_registration.club_selection.no_clubs'.tr());
                }
                final items = _toPickerItems<ClubModel>(
                    clubs, (c) => c.id, (c) => c.name);
                return PickerField(
                  label: 'post_registration.club_selection.club'.tr(),
                  hint: 'post_registration.club_selection.select_club'.tr(),
                  icon: HugeIcons.strokeRoundedUserGroup,
                  selectedName: selectedClubName,
                  enabled: !isSaving,
                  onTap: () async {
                    final picked = await showPickerSheet(
                      context: context,
                      title:
                          'post_registration.club_selection.select_club'.tr(),
                      items: items,
                      selectedId: selectedClubId,
                      searchHint:
                          'post_registration.club_selection.search_club'.tr(),
                      icon: HugeIcons.strokeRoundedUserGroup,
                    );
                    if (picked != null && picked != selectedClubId) {
                      ref.read(selectedClubProvider.notifier).state = picked;
                    }
                  },
                );
              },
              loading: () => PickerField(
                label: 'post_registration.club_selection.club'.tr(),
                hint: 'post_registration.club_selection.loading_clubs'.tr(),
                icon: HugeIcons.strokeRoundedUserGroup,
                isLoading: true,
              ),
              error: (error, _) => _buildErrorText(
                  'post_registration.club_selection.error_loading_clubs'
                      .tr(namedArgs: {'error': userErrorMessage(error)})),
            ),

          // ── Tipo de Club ─────────────────────────────────────────────────
          const SizedBox(height: 24),
          // Row(
          //   children: [
          //     HugeIcon(
          //         icon: HugeIcons.strokeRoundedUserGroup,
          //         size: 20,
          //         color: SacAccent.of(context).color),
          //     const SizedBox(width: 8),
          //     Text(
          //       'post_registration.club_selection.club_type_section'.tr(),
          //       style: Theme.of(context).textTheme.titleMedium?.copyWith(
          //             fontWeight: FontWeight.w600,
          //           ),
          //     ),
          //   ],
          // ),
          //const SizedBox(height: 12),
          if (selectedClubId == null)
            _buildPlaceholderField(
              label: 'post_registration.club_type.label'.tr(),
              hint: 'post_registration.dropdown.select_label'.tr(namedArgs: {
                'label': 'post_registration.club_type.label'.tr().toLowerCase(),
              }),
              icon: HugeIcons.strokeRoundedUserGroup,
              showChevron: false,
            )
          else
            const ClubTypeSelector(),
          if (widget.isClubTransfer)
            _buildMissingTransferSectionMessage(
              clubSectionsAsync: ref.watch(clubSectionsProvider),
              selectedClubSectionId: ref.watch(selectedClubSectionProvider),
            ),

          // ── Clase progresiva ─────────────────────────────────────────────
          if (ref.watch(selectedClubSectionProvider) == null) ...[
            const SizedBox(height: 24),
            _buildPlaceholderField(
              label: 'post_registration.club_selection.progressive_class'.tr(),
              hint: widget.isClubTransfer
                  ? 'transfers.form.class_preserved_hint'.tr()
                  : 'post_registration.club_selection.select_class'.tr(),
              icon: HugeIcons.strokeRoundedSchool,
              showChevron: false,
            ),
          ] else if (widget.isClubTransfer) ...[
            const SizedBox(height: 24),
            PickerField(
              label: 'post_registration.club_selection.progressive_class'.tr(),
              hint: 'transfers.form.class_preserved_hint'.tr(),
              icon: HugeIcons.strokeRoundedSchool,
              selectedName: widget.preservedClassName ??
                  'transfers.form.class_preserved_value'.tr(),
              enabled: false,
              showChevron: false,
            ),
          ] else ...[
            const SizedBox(height: 24),
            // Row(
            //   children: [
            //     HugeIcon(
            //         icon: HugeIcons.strokeRoundedSchool,
            //         size: 20,
            //         color: SacAccent.of(context).color),
            //     const SizedBox(width: 8),
            //     Text(
            //       'post_registration.club_selection.your_class'.tr(),
            //       style: Theme.of(context).textTheme.titleMedium?.copyWith(
            //             fontWeight: FontWeight.w600,
            //           ),
            //     ),
            //   ],
            // ),
            // const SizedBox(height: 12),
            classesAsync.when(
              data: (classes) {
                if (classes.isEmpty) {
                  return _buildEmptyText(
                      'post_registration.club_selection.no_classes'.tr());
                }
                return PickerField(
                  label:
                      'post_registration.club_selection.progressive_class'.tr(),
                  hint: 'post_registration.club_selection.select_class'.tr(),
                  icon: HugeIcons.strokeRoundedSchool,
                  selectedLogoAsset: selectedClassLogoAsset,
                  selectedName: selectedClassName,
                  enabled: !isSaving,
                  showChevron: false,
                );
              },
              loading: () => PickerField(
                label:
                    'post_registration.club_selection.progressive_class'.tr(),
                hint: 'post_registration.club_selection.loading_classes'.tr(),
                icon: HugeIcons.strokeRoundedSchool,
                isLoading: true,
              ),
              error: (error, _) => _buildErrorText(
                  'post_registration.club_selection.error_loading_classes'
                      .tr(namedArgs: {'error': userErrorMessage(error)})),
            ),
          ],

          // ── Ficha de consentimiento firmada, actuando por el menor ───────
          if (!widget.isClubTransfer) const ActingConsentFormCard(),

          // ── Salida "Solo soy tutor de menores" (FP-60) ───────────────────
          if (!widget.isClubTransfer) const GuardianOnlyExit(),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  // ─── helper widgets ──────────────────────────────────────────────────────────

  /// Slot deshabilitado con la misma altura que el campo real, para que el
  /// layout no cambie cuando llegan los datos del nivel anterior.
  Widget _buildPlaceholderField({
    required String label,
    required String hint,
    required HugeIconData icon,
    bool showChevron = true,
  }) {
    return PickerField(
      label: label,
      hint: hint,
      icon: icon,
      enabled: false,
      showChevron: showChevron,
    );
  }

  Widget _buildErrorText(String message) {
    return SacCard(
      backgroundColor: context.sac.errorContainer,
      borderColor: context.sac.onErrorContainer.withValues(alpha: 0.3),
      padding: const EdgeInsets.all(12),
      child: Text(
        message,
        style: TextStyle(
            color: context.sac.onErrorContainer,
            fontSize: SacFontSize.bodyMedium),
      ),
    );
  }

  Widget _buildEmptyText(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        message,
        style: TextStyle(
          color: context.sac.textTertiary,
          fontSize: SacFontSize.titleSmall,
        ),
      ),
    );
  }

  Widget _buildMissingTransferSectionMessage({
    required AsyncValue<List<ClubSectionModel>> clubSectionsAsync,
    required int? selectedClubSectionId,
  }) {
    if (!widget.isClubTransfer || selectedClubSectionId != null) {
      return const SizedBox.shrink();
    }

    final sections = clubSectionsAsync.value;
    if (sections == null || sections.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _buildErrorText('transfers.form.no_matching_section'.tr()),
    );
  }
}
