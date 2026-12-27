import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/config/coordinator_route_access.dart';
import '../../../../core/config/route_access.dart';
import '../../../../core/config/route_names.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/widgets/sac_card.dart';
import '../../../auth/presentation/providers/acting_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/camporees_providers.dart';

/// «Evaluar camporee» on the homes without a club, where there is no quick
/// access grid. Same condition as that grid: at least one assignment that may
/// capture the official score. Draws nothing while loading or on failure, and
/// asks nothing when this account cannot open the judge screen.
class CamporeeJudgeEntryCard extends ConsumerWidget {
  const CamporeeJudgeEntryCard({super.key, this.padding = EdgeInsets.zero});

  /// Applied only when the card is drawn, so a hidden one leaves no gap.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const route = RouteNames.camporeeJudgeAssignments;
    final user = ref.watch(authNotifierProvider.select((v) => v.value));
    final canOpen = user != null &&
        ref.watch(actingDependentProvider) == null &&
        ref.watch(routeAccessProvider).canOpen(route) &&
        clubLessRouteRedirect(user, route) == null;
    if (!canOpen) return const SizedBox.shrink();

    final isJudge = ref.watch(camporeeJudgeAssignmentsProvider).maybeWhen(
          data: (assignments) =>
              assignments.any((a) => a.canCaptureOfficialScore),
          orElse: () => false,
        );
    if (!isJudge) return const SizedBox.shrink();

    final c = context.sac;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Semantics(
        container: true,
        child: SacCard(
          animate: true,
          onTap: () async {
            await context.push(route);
            if (context.mounted) {
              ref.invalidate(camporeeJudgeAssignmentsProvider);
            }
          },
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.warning.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedNoteEdit,
                  size: 22,
                  color: c.onWarningContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'dashboard.quick_access.camporee_judge'.tr(),
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'dashboard.quick_access.camporee_judge_subtitle'.tr(),
                      style:
                          textTheme.bodySmall?.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              HugeIcon(
                icon: HugeIcons.strokeRoundedArrowRight01,
                size: 18,
                color: c.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
