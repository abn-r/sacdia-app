import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/utils/club_monogram.dart';
import 'package:sacdia_app/core/animations/staggered_list_animation.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_badge.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/features/camporees/domain/entities/camporee_judge_assignment.dart';
import 'package:sacdia_app/features/camporees/domain/utils/camporee_score_format.dart';

import '../providers/camporees_providers.dart';
import 'package:sacdia_app/core/widgets/sac_empty_state.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';

/// Lista de asignaciones donde el usuario actual es juez principal.
///
/// Agrupa por evento: una card por prueba, filas tappable por club.
class JudgeAssignmentsView extends ConsumerWidget {
  const JudgeAssignmentsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assignmentsAsync = ref.watch(camporeeJudgeAssignmentsProvider);
    final c = context.sac;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
          title: 'camporees.judge.assignments_title'.tr(), frosted: true),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => SafeArea(
            top: false,
            child: RefreshIndicator(
              color: Theme.of(context).colorScheme.primary,
              onRefresh: () async {
                ref.invalidate(camporeeJudgeAssignmentsProvider);
              },
              child: assignmentsAsync.when(
                data: (assignments) {
                  final primaryAssignments = assignments
                      .where((assignment) => assignment.canCaptureOfficialScore)
                      .toList();

                  if (primaryAssignments.isEmpty) {
                    return SacEmptyState(
                      scrollable: true,
                      icon: HugeIcons.strokeRoundedCheckList,
                      title: 'camporees.judge.no_primary_assignments'.tr(),
                      body: 'camporees.judge.no_primary_assignments_hint'.tr(),
                      actionLabel: 'common.retry'.tr(),
                      actionIcon: HugeIcons.strokeRoundedRefresh,
                      actionVariant: SacButtonVariant.outline,
                      onAction: () {
                        ref.invalidate(camporeeJudgeAssignmentsProvider);
                      },
                    );
                  }

                  final groups =
                      _groupJudgeAssignmentsByEvent(primaryAssignments);

                  return ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: SacTopBar.paddingBelowBar(
                        context, const EdgeInsets.fromLTRB(16, 8, 16, 32)),
                    itemCount: groups.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _InboxSummary(
                            clubCount: _distinctClubCount(primaryAssignments),
                            eventCount: groups.length,
                          ),
                        );
                      }

                      final groupIndex = index - 1;
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: groupIndex == groups.length - 1 ? 0 : 14,
                        ),
                        child: StaggeredListItem(
                          index: groupIndex,
                          child: _EventAssignmentCard(
                            assignments: groups[groupIndex],
                          ),
                        ),
                      );
                    },
                  );
                },
                loading: () => const Center(child: SacLoading()),
                error: (error, _) => SacErrorState(
                  scrollable: true,
                  title: 'camporees.judge.assignments_error'.tr(),
                  message: userErrorMessage(error),
                  padding: SacTopBar.paddingBelowBar(
                    context,
                    const EdgeInsets.all(24),
                  ),
                  onRetry: () =>
                      ref.invalidate(camporeeJudgeAssignmentsProvider),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InboxSummary extends StatelessWidget {
  final int clubCount;
  final int eventCount;

  const _InboxSummary({
    required this.clubCount,
    required this.eventCount,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        SacBadge(
          label: 'camporees.judge.clubs_count'.plural(clubCount, name: 'count'),
          icon: HugeIcons.strokeRoundedUserGroup,
          variant: SacBadgeVariant.primary,
        ),
        SacBadge(
          label:
              'camporees.judge.events_count'.plural(eventCount, name: 'count'),
          icon: HugeIcons.strokeRoundedNoteEdit,
          variant: SacBadgeVariant.neutral,
        ),
      ],
    );
  }
}

class _EventAssignmentCard extends StatelessWidget {
  final List<CamporeeJudgeAssignment> assignments;

  const _EventAssignmentCard({required this.assignments});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final scheme = Theme.of(context).colorScheme;
    final eventTitle = _eventTitleOf(assignments.first);
    final opensAt = _pendingOpeningOf(assignments.first);
    final labelCounts = <String, int>{};
    for (final assignment in assignments) {
      final label = _clubLabelOf(assignment);
      labelCounts[label] = (labelCounts[label] ?? 0) + 1;
    }

    return SacCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _TintedMark(
                  background: scheme.primaryContainer,
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedNoteEdit,
                    size: 18,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        eventTitle,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: c.text,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  height: 1.15,
                                ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'camporees.judge.clubs_count'.plural(
                          assignments.length,
                          name: 'count',
                        ),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: SacFontSize.bodyMedium,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.1,
                        ),
                      ),
                      if (opensAt != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          'camporees.judge.opens_at'.tr(
                            namedArgs: {
                              'date': formatCamporeeScoreDateTime(opensAt),
                            },
                          ),
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: SacFontSize.bodyMedium,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: c.divider),
          for (var i = 0; i < assignments.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: c.divider,
                indent: 64,
                endIndent: 16,
              ),
            _ClubScoreRow(
              assignment: assignments[i],
              eventTitle: eventTitle,
              subtitle: _clubSubtitleOf(
                assignments[i],
                needsDisambiguation:
                    (labelCounts[_clubLabelOf(assignments[i])] ?? 0) > 1,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ClubScoreRow extends StatelessWidget {
  final CamporeeJudgeAssignment assignment;
  final String eventTitle;
  final String? subtitle;

  const _ClubScoreRow({
    required this.assignment,
    required this.eventTitle,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final scheme = Theme.of(context).colorScheme;
    final clubLabel = _clubLabelOf(assignment);
    // Ya evaluada: la pantalla solo muestra el puntaje oficial.
    final action = assignment.hasOfficialScore
        ? 'official_row'
        : _pendingOpeningOf(assignment) == null
            ? 'score_row'
            : 'rubric_row';

    return SacPressable(
      semanticLabel: 'camporees.judge.${action}_semantics'.tr(
        namedArgs: {
          'club': clubLabel,
          'event': eventTitle,
        },
      ),
      onTap: () {
        context.push(
          RouteNames.camporeeJudgeScoreEntryPath(
            assignment.eventId,
            assignment.clubSectionId,
            eventTitle: eventTitle,
            clubLabel: clubLabel,
          ),
        );
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          child: Row(
            children: [
              _TintedMark(
                background: c.surfaceVariant,
                child: clubLabel.length <= 3
                    ? HugeIcon(
                        icon: HugeIcons.strokeRoundedUserGroup,
                        size: 16,
                        color: c.textSecondary,
                      )
                    : Text(
                        clubMonogram(clubLabel),
                        style: TextStyle(
                          color: c.text,
                          fontSize: SacFontSize.bodyMedium,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          height: 1,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      clubLabel,
                      style: TextStyle(
                        color: c.text,
                        fontSize: SacFontSize.titleMedium,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: SacFontSize.bodyMedium,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'camporees.judge.${action}_action'.tr(),
                style: TextStyle(
                  color: scheme.primary,
                  fontSize: SacFontSize.bodyMedium,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 2),
              HugeIcon(
                icon: HugeIcons.strokeRoundedArrowRight01,
                size: 16,
                color: scheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TintedMark extends StatelessWidget {
  final Color background;
  final Widget child;

  const _TintedMark({
    required this.background,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
      ),
      child: child,
    );
  }
}

/// Una sección que se evalúa en dos eventos es un solo club.
int _distinctClubCount(Iterable<CamporeeJudgeAssignment> assignments) =>
    assignments.map((assignment) => assignment.clubSectionId).toSet().length;

List<List<CamporeeJudgeAssignment>> _groupJudgeAssignmentsByEvent(
  Iterable<CamporeeJudgeAssignment> assignments,
) {
  final groups = <int, List<CamporeeJudgeAssignment>>{};
  final order = <int>[];
  for (final assignment in assignments) {
    final existing = groups[assignment.eventId];
    if (existing == null) {
      order.add(assignment.eventId);
      groups[assignment.eventId] = [assignment];
    } else {
      existing.add(assignment);
    }
  }
  return [for (final id in order) groups[id]!];
}

String _eventTitleOf(CamporeeJudgeAssignment assignment) {
  final title = assignment.eventTitle?.trim();
  if (title != null && title.isNotEmpty) return title;
  return 'camporees.judge.event_fallback'.tr(
    namedArgs: {'eventId': '${assignment.eventId}'},
  );
}

/// Hora de apertura mientras no llegue; `null` si ya se puede calificar.
DateTime? _pendingOpeningOf(CamporeeJudgeAssignment assignment) {
  final opensAt = assignment.scoringOpensAt;
  return opensAt != null && opensAt.isAfter(DateTime.now()) ? opensAt : null;
}

String _clubLabelOf(CamporeeJudgeAssignment assignment) {
  if (assignment.displayClubLabel.isNotEmpty) {
    return assignment.displayClubLabel;
  }
  return 'camporees.judge.section_label'.tr(
    namedArgs: {'sectionId': '${assignment.clubSectionId}'},
  );
}

String? _clubSubtitleOf(
  CamporeeJudgeAssignment assignment, {
  required bool needsDisambiguation,
}) {
  final club = assignment.clubName?.trim();
  final section = assignment.sectionName?.trim();
  if (section != null &&
      section.isNotEmpty &&
      section.toLowerCase() != club?.toLowerCase()) {
    return section;
  }
  if (needsDisambiguation) {
    return 'camporees.judge.section_label'.tr(
      namedArgs: {'sectionId': '${assignment.clubSectionId}'},
    );
  }
  return null;
}
