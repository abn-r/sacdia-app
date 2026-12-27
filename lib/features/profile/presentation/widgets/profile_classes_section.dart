import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/config/route_access.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/route_reach.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/features/classes/domain/entities/progressive_class.dart';
import 'package:sacdia_app/features/classes/presentation/providers/classes_providers.dart';
import 'package:sacdia_app/features/classes/presentation/views/class_detail_with_progress_view.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/features/classes/presentation/views/classes_list_view.dart';
import 'package:sacdia_app/features/investiture_requests/presentation/widgets/investiture_rows.dart';
import 'profile_quiet_add_chip.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

/// Section of the profile view that shows the user's enrolled progressive
/// classes in a 3-column grid, visually consistent with [ProfileHonorsSection].
class ProfileClassesSection extends ConsumerWidget {
  const ProfileClassesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classesAsync = ref.watch(userClassesProvider);

    return AnimatedSwitcher(
      duration: SacMotion.standard,
      child: classesAsync.when(
        loading: () =>
            _ClassesSkeleton(key: const ValueKey('classes-skeleton')),
        error: (e, _) => Padding(
          key: const ValueKey('classes-error'),
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Text(
              'profile.classes_section.error_load'.tr(),
              style: TextStyle(
                  color: AppColors.error, fontSize: SacFontSize.titleSmall),
            ),
          ),
        ),
        data: (classes) {
          if (classes.isEmpty) {
            return Padding(
              key: const ValueKey('classes-data'),
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
              child: Column(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedSchool,
                    size: 48,
                    color: context.sac.textTertiary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'profile.classes_section.no_classes'.tr(),
                    style: TextStyle(
                      fontSize: SacFontSize.titleMedium,
                      color: context.sac.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (ref.watch(routeAccessProvider).canEnrollClass &&
                      ref.watch(
                          canReachRouteProvider(RouteNames.homeClasses))) ...[
                    const SizedBox(height: 16),
                    ProfileQuietAddChip(
                      semanticLabel:
                          'profile.classes_section.browse_classes'.tr(),
                      onTap: () {
                        Navigator.push(
                          context,
                          SacSharedAxisRoute(
                            builder: (_) => const ClassesListView(),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            );
          }

          return Column(
            key: const ValueKey('classes-data'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GridView.builder(
                // shrinkWrap OK: progressive classes per user are naturally
                // bounded (typically < 10 total classes). Lives inside a Column
                // that is itself inside the profile's outer scroll view —
                // intrinsic height is required.
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.78,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: classes.length,
                itemBuilder: (context, index) {
                  final progressiveClass = classes[index];
                  return _ClassGridItem(
                    progressiveClass: progressiveClass,
                  );
                },
              ),
              if (ref
                  .watch(routeAccessProvider)
                  .canOpen(RouteNames.ownInvestiture))
                const _OwnInvestitureEntry(),
            ],
          );
        },
      ),
    );
  }
}

/// Entrada a «Mi investidura» desde el perfil, debajo de las clases.
class _OwnInvestitureEntry extends StatelessWidget {
  const _OwnInvestitureEntry();

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final tint = investitureAccentTint(context);
    return InvestitureCard(
      key: const ValueKey('profile-own-investiture'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      children: [
        InvestitureRow(
          leading: InvestitureIconBadge(
            icon: HugeIcons.strokeRoundedMedal01,
            background: tint.background,
            foreground: tint.foreground,
          ),
          title: 'profile.classes_section.own_investiture'.tr(),
          detail: 'profile.classes_section.own_investiture_hint'.tr(),
          detailColor: c.textSecondary,
          trailing: const InvestitureChevron(),
          onTap: () => context.push(RouteNames.ownInvestiture),
        ),
      ],
    );
  }
}

class _ClassGridItem extends StatelessWidget {
  final ProgressiveClass progressiveClass;

  const _ClassGridItem({
    required this.progressiveClass,
  });

  @override
  Widget build(BuildContext context) {
    final classColor = AppColors.classColor(progressiveClass.name);
    final logoAsset = AppColors.classLogoAsset(progressiveClass.name);

    // Profile only needs summary progress. The enrollment list already includes
    // `overallProgress`, so avoid one detail request per class here. The full
    // `classWithProgressProvider` remains reserved for class detail screens.
    final progress = progressiveClass.overallProgress ?? 0;

    final isInvested = progressiveClass.investitureStatus == 'INVESTIDO';
    final isExpired = progressiveClass.isExpired;

    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                SacSharedAxisRoute(
                  builder: (_) => ClassDetailWithProgressView(
                    classId: progressiveClass.id,
                  ),
                ),
              );
            },
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: classColor.withAlpha(20),
                    borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                    border: Border.all(
                      color: isExpired
                          ? AppColors.error.withAlpha(120)
                          : isInvested
                              ? classColor
                              : classColor.withAlpha(50),
                      width: isInvested || isExpired ? 2 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.all(10),
                  child: logoAsset != null
                      ? Image.asset(
                          logoAsset,
                          fit: BoxFit.contain,
                          cacheWidth: 180,
                          cacheHeight: 180,
                          errorBuilder: (_, __, ___) => HugeIcon(
                            icon: HugeIcons.strokeRoundedSchool,
                            size: 30,
                            color: classColor,
                          ),
                        )
                      : HugeIcon(
                          icon: HugeIcons.strokeRoundedSchool,
                          size: 30,
                          color: classColor,
                        ),
                ),
                // Progress badge (top-right)
                if (isExpired)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                      ),
                      child: Text(
                        'classes.class_card.expired_badge'.tr(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: SacFontSize.nano,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                else if (progress > 0 && !isInvested)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: classColor,
                        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                      ),
                      child: Text(
                        '$progress%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: SacFontSize.micro,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                // Invested badge (top-right checkmark)
                if (isInvested)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: classColor,
                        shape: BoxShape.circle,
                      ),
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedTick02,
                        color: Colors.white,
                        size: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          progressiveClass.name,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: SacFontSize.labelSmall,
            fontWeight: FontWeight.w600,
            color: context.sac.text,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

// ── Skeleton placeholder for classes section ──────────────────────────────────

class _ClassesSkeleton extends StatelessWidget {
  const _ClassesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final skeletonColor = context.sac.surfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(
                3,
                (i) => Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                            left: i == 0 ? 0 : 5, right: i == 2 ? 0 : 5),
                        child: Container(
                          height: 90,
                          decoration: BoxDecoration(
                            color: skeletonColor,
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusXS),
                          ),
                        ),
                      ),
                    )),
          ),
        ],
      ),
    );
  }
}
