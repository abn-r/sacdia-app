import 'package:easy_localization/easy_localization.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/widgets/sac_network_image.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/classes/domain/entities/progressive_class.dart';
import 'package:sacdia_app/features/classes/domain/usecases/enroll_previous_class.dart';
import 'package:sacdia_app/features/classes/presentation/providers/classes_providers.dart';
import 'package:sacdia_app/features/classes/presentation/widgets/enroll_previous_class_skeleton.dart';
import 'package:sacdia_app/providers/catalogs_provider.dart';
import 'package:sacdia_app/shared/models/catalogs/ecclesiastical_year_model.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/features/classes/presentation/catalog/class_catalog.dart';

/// Sheet modal para inscribir al usuario en una clase que completó antes de
/// unirse a la aplicación.
///
/// Flujo:
/// 1. Carga el catálogo completo de clases (todas las categorías: Aventureros,
///    Conquistadores, Guías Mayores) sin filtrar por tipo de club activo.
/// 2. Carga el año eclesiástico actual para asociar la inscripción.
/// 3. El usuario selecciona una clase y confirma.
/// 4. Se invoca [EnrollPreviousClass]; al éxito se invalida [userClassesProvider]
///    y se cierra el sheet.
class EnrollPreviousClassSheet extends ConsumerStatefulWidget {
  const EnrollPreviousClassSheet({super.key});

  @override
  ConsumerState<EnrollPreviousClassSheet> createState() =>
      _EnrollPreviousClassSheetState();
}

class _EnrollPreviousClassSheetState
    extends ConsumerState<EnrollPreviousClassSheet> {
  ProgressiveClass? _selectedClass;
  bool _isSubmitting = false;
  String? _submitError;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(
      authNotifierProvider.select((v) => v.value),
    );
    final c = context.sac;

    // Si el usuario no está autenticado, mostrar mensaje informativo.
    if (user == null) {
      return _buildNoClubMessage(context, c);
    }

    // Carga TODAS las clases del catálogo sin filtrar por tipo de club,
    // ya que el usuario puede haber completado clases de cualquier categoría.
    final classesAsync = ref.watch(allClassesProvider);
    final yearAsync = ref.watch(currentEcclesiasticalYearProvider);

    // Show the shimmer skeleton while either provider is still loading.
    // Both load in parallel and the skeleton covers the entire content area
    // below the header, so there is no half-loaded intermediate state.
    final isLoading = classesAsync.isLoading || yearAsync.isLoading;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context, c),
            const SizedBox(height: 20),
            if (isLoading)
              const EnrollPreviousClassSkeleton()
            else ...[
              _buildYearInfo(context, c, yearAsync),
              const SizedBox(height: 16),
              _buildClassList(context, c, classesAsync, yearAsync),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, SacColors c) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: SacAccent.of(context).color.withAlpha(20),
            borderRadius: BorderRadius.circular(AppTheme.radiusXS),
          ),
          child: HugeIcon(
            icon: HugeIcons.strokeRoundedSchool,
            color: SacAccent.of(context).color,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'classes.enroll_sheet.title'.tr(),
                style: TextStyle(
                  fontSize: SacFontSize.headlineSmall,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
              Text(
                'classes.enroll_sheet.subtitle'.tr(),
                style: TextStyle(
                  fontSize: SacFontSize.bodyMedium,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
        SacPressable(
          listenOnly: true,
          child: IconButton(
            enableFeedback: false,
            onPressed: () => Navigator.pop(context),
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedCancel01,
              size: 22,
              color: c.textTertiary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildYearInfo(
    BuildContext context,
    SacColors c,
    AsyncValue<EcclesiasticalYearModel?> yearAsync,
  ) {
    return yearAsync.when(
      // Unreachable: loading state is handled at the build level via
      // EnrollPreviousClassSkeleton before _buildYearInfo is ever called.
      loading: () => const SizedBox.shrink(),
      error: (_, __) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.error.withAlpha(15),
          borderRadius: BorderRadius.circular(AppTheme.radiusXS),
          border: Border.all(color: AppColors.error.withAlpha(60)),
        ),
        child: Row(
          children: [
            HugeIcon(
                icon: HugeIcons.strokeRoundedAlert02,
                size: 16,
                color: AppColors.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'classes.enroll_sheet.year_unknown'.tr(),
                style: TextStyle(
                    fontSize: SacFontSize.bodyMedium, color: AppColors.error),
              ),
            ),
          ],
        ),
      ),
      data: (year) {
        if (year == null) {
          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warning.withAlpha(15),
              borderRadius: BorderRadius.circular(AppTheme.radiusXS),
              border: Border.all(color: AppColors.warning.withAlpha(60)),
            ),
            child: Row(
              children: [
                HugeIcon(
                    icon: HugeIcons.strokeRoundedInformationCircle,
                    size: 16,
                    color: AppColors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'classes.enroll_sheet.year_unknown'.tr(),
                    style: TextStyle(
                        fontSize: SacFontSize.bodyMedium,
                        color: c.textSecondary),
                  ),
                ),
              ],
            ),
          );
        }

        final startYear = year.startDate.year;
        final endYear = year.endDate.year;
        final yearLabel =
            startYear == endYear ? '$startYear' : '$startYear–$endYear';

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.secondary.withAlpha(20),
            borderRadius: BorderRadius.circular(AppTheme.radiusXS),
            border: Border.all(color: AppColors.secondary.withAlpha(60)),
          ),
          child: Row(
            children: [
              HugeIcon(
                  icon: HugeIcons.strokeRoundedCalendar01,
                  size: 15,
                  color: AppColors.secondary),
              const SizedBox(width: 8),
              Text(
                '${'classes.enroll_sheet.year_label'.tr()} ',
                style: TextStyle(
                    fontSize: SacFontSize.bodyMedium, color: c.textSecondary),
              ),
              Text(
                yearLabel,
                style: TextStyle(
                  fontSize: SacFontSize.bodyMedium,
                  fontWeight: FontWeight.w700,
                  color: AppColors.secondaryDark,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildClassList(
    BuildContext context,
    SacColors c,
    AsyncValue<List<ProgressiveClass>> classesAsync,
    AsyncValue<EcclesiasticalYearModel?> yearAsync,
  ) {
    return classesAsync.when(
      // Unreachable: loading state is handled at the build level via
      // EnrollPreviousClassSkeleton before _buildClassList is ever called.
      loading: () => const SizedBox.shrink(),
      error: (error, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedAlert02,
              size: 40,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              'classes.enroll_sheet.load_error'.tr(),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              userErrorMessage(error),
              style: TextStyle(
                  fontSize: SacFontSize.bodyMedium, color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SacButton.outline(
              text: 'common.retry'.tr(),
              icon: HugeIcons.strokeRoundedRefresh,
              onPressed: () => ref.invalidate(allClassesProvider),
            ),
          ],
        ),
      ),
      data: (catalog) {
        final classes = classesOfClubFirst(
          catalog,
          ref
              .watch(authNotifierProvider)
              .value
              ?.authorization
              ?.activeGrant
              ?.clubTypeId,
        );
        if (classes.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'classes.enroll_sheet.empty'.tr(),
                style: TextStyle(
                    fontSize: SacFontSize.titleSmall, color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final year = yearAsync.value;
        final canSubmit = _selectedClass != null &&
            year != null &&
            year.ecclesiasticalYearId > 0 &&
            !_isSubmitting;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'classes.enroll_sheet.pick'.tr(),
              style: TextStyle(
                fontSize: SacFontSize.bodyMedium,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.35,
              ),
              child: ListView.separated(
                // shrinkWrap removed: ConstrainedBox(maxHeight) provides a
                // bounded height constraint — ListView can scroll normally.
                itemCount: classes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final cls = classes[index];
                  final isSelected = _selectedClass?.id == cls.id;
                  final classColor = AppColors.classColor(cls.name);
                  final logoAsset = AppColors.classLogoAsset(cls.name);

                  return SacInkWell(
                    onTap: _isSubmitting
                        ? null
                        : () => setState(() => _selectedClass = cls),
                    borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? SacAccent.of(context).color.withAlpha(18)
                            : c.surface,
                        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                        border: Border.all(
                          color: isSelected
                              ? SacAccent.of(context).color
                              : c.border,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          HugeIcon(
                            icon: isSelected
                                ? HugeIcons.strokeRoundedCheckmarkCircle02
                                : HugeIcons.strokeRoundedCircle,
                            color: isSelected
                                ? SacAccent.of(context).color
                                : c.textTertiary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          // Class logo
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: classColor.withValues(alpha: 0.12),
                              borderRadius:
                                  BorderRadius.circular(AppTheme.radiusXS),
                            ),
                            child: cls.imageUrl != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                        AppTheme.radiusXS),
                                    child: SacNetworkImage(
                                      imageUrl: cls.imageUrl!,
                                      memCacheWidth:
                                          108, // 36 * 3 (max device pixel ratio)
                                      memCacheHeight: 108, // 36 * 3
                                      fit: BoxFit.cover,
                                      errorWidget: (_, __, ___) => logoAsset !=
                                              null
                                          ? Padding(
                                              padding: const EdgeInsets.all(5),
                                              child: Image.asset(
                                                logoAsset,
                                                fit: BoxFit.contain,
                                                cacheWidth: 108,
                                                cacheHeight: 108,
                                              ),
                                            )
                                          : Center(
                                              child: HugeIcon(
                                                icon: HugeIcons
                                                    .strokeRoundedSchool,
                                                color: classColor,
                                                size: 18,
                                              ),
                                            ),
                                    ),
                                  )
                                : logoAsset != null
                                    ? Padding(
                                        padding: const EdgeInsets.all(5),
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
                            child: Text(
                              cls.name,
                              style: TextStyle(
                                fontSize: SacFontSize.titleMedium,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                color: isSelected
                                    ? SacAccent.of(context).color
                                    : c.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_submitError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.error.withAlpha(15),
                  borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                  border: Border.all(color: AppColors.error.withAlpha(60)),
                ),
                child: Row(
                  children: [
                    HugeIcon(
                        icon: HugeIcons.strokeRoundedAlert02,
                        size: 16,
                        color: AppColors.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitError!,
                        style: TextStyle(
                            fontSize: SacFontSize.bodyMedium,
                            color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            SacButton.primary(
              text: 'classes.enroll_sheet.submit'.tr(),
              icon: HugeIcons.strokeRoundedSchool,
              isLoading: _isSubmitting,
              isEnabled: canSubmit,
              onPressed: canSubmit ? () => _submit(context, year) : null,
            ),
          ],
        );
      },
    );
  }

  Widget _buildNoClubMessage(BuildContext context, SacColors c) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedSchool,
              size: 48,
              color: c.textTertiary,
            ),
            const SizedBox(height: 16),
            Text(
              'classes.enroll_sheet.sign_in'.tr(),
              style: TextStyle(
                fontSize: SacFontSize.titleMedium,
                color: c.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SacButton.outline(
              text: 'common.close'.tr(),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(
      BuildContext context, EcclesiasticalYearModel year) async {
    if (_selectedClass == null) return;

    final userId = ref.read(authNotifierProvider).value?.id;
    if (userId == null) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final useCase = ref.read(enrollPreviousClassUseCaseProvider);
    final result = await useCase(
      EnrollPreviousClassParams(
        userId: userId,
        classId: _selectedClass!.id,
        ecclesiasticalYearId: year.ecclesiasticalYearId,
      ),
    );

    if (!mounted) return;

    result.fold(
      (failure) {
        final is409 = failure.code == 409 ||
            failure.message.toLowerCase().contains('conflict') ||
            failure.message.toLowerCase().contains('ya est');

        setState(() {
          _isSubmitting = false;
          _submitError = is409
              ? 'classes.enroll_sheet.already_enrolled'.tr()
              : failure.message;
        });
      },
      (_) {
        ref.invalidate(userClassesProvider);
        Navigator.pop(context);
        SacSnackBar.show(
            context,
            'classes.enroll_sheet.success'
                .tr(namedArgs: {'name': _selectedClass!.name}),
            isSuccess: true);
      },
    );
  }
}
