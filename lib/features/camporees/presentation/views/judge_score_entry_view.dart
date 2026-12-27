import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/animations/staggered_list_animation.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_notice.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/core/widgets/sac_progress_bar.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/camporees/domain/entities/camporee_official_score.dart';
import 'package:sacdia_app/features/camporees/domain/entities/camporee_rubric.dart';
import 'package:sacdia_app/features/camporees/domain/entities/camporee_score_submission.dart';
import 'package:sacdia_app/features/camporees/domain/utils/camporee_score_format.dart';

import '../providers/camporees_providers.dart';
import 'package:sacdia_app/core/widgets/sac_empty_state.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';

/// Captura de puntaje por rúbrica para juez principal.
class JudgeScoreEntryView extends ConsumerStatefulWidget {
  final int eventId;
  final int clubSectionId;
  final String? eventTitle;
  final String? clubLabel;

  const JudgeScoreEntryView({
    super.key,
    required this.eventId,
    required this.clubSectionId,
    this.eventTitle,
    this.clubLabel,
  });

  @override
  ConsumerState<JudgeScoreEntryView> createState() =>
      _JudgeScoreEntryViewState();
}

class _JudgeScoreEntryViewState extends ConsumerState<JudgeScoreEntryView> {
  final _notesController = TextEditingController();
  final Map<int, TextEditingController> _pointControllers = {};

  CamporeeJudgeScoreParams get _params => CamporeeJudgeScoreParams(
        eventId: widget.eventId,
        clubSectionId: widget.clubSectionId,
      );

  @override
  void dispose() {
    _notesController.dispose();
    for (final controller in _pointControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncControllers(List<CamporeeRubric> rubrics) {
    final activeIds = rubrics.map((rubric) => rubric.rubricId).toSet();
    final staleIds =
        _pointControllers.keys.where((id) => !activeIds.contains(id)).toList();
    for (final id in staleIds) {
      _pointControllers.remove(id)?.dispose();
    }
    for (final rubric in rubrics) {
      _pointControllers.putIfAbsent(
        rubric.rubricId,
        () => TextEditingController(text: '0'),
      );
    }
  }

  double _pointsFor(int rubricId) {
    final raw = _pointControllers[rubricId]?.text.replaceAll(',', '.') ?? '0';
    return double.tryParse(raw) ?? 0;
  }

  void _writePoints(int rubricId, double value) {
    final text = formatCamporeeScoreNumber(value);
    final controller = _pointControllers[rubricId];
    if (controller == null) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
  }

  void _adjustPoints(CamporeeRubric rubric, double delta) {
    final next =
        (_pointsFor(rubric.rubricId) + delta).clamp(0, rubric.maxPoints);
    _writePoints(rubric.rubricId, next.toDouble());
  }

  double _total(List<CamporeeRubric> rubrics) {
    return rubrics.fold<double>(
      0,
      (total, rubric) => total + _pointsFor(rubric.rubricId),
    );
  }

  Future<void> _submit(List<CamporeeRubric> rubrics) async {
    final items = <CamporeeScoreSubmissionItem>[];
    for (final rubric in rubrics) {
      final awarded = _pointsFor(rubric.rubricId);
      if (awarded < 0 || awarded > rubric.maxPoints) {
        await _showScoreError('camporees.judge.score_invalid'.tr());
        return;
      }
      items.add(CamporeeScoreSubmissionItem(
        rubricId: rubric.rubricId,
        awardedPoints: awarded,
      ));
    }

    final confirmed = await SacDialog.show(
      context,
      title: 'camporees.judge.confirm_title'.tr(),
      content: 'camporees.judge.confirm_body'.tr(
        namedArgs: {
          'total': formatCamporeeScoreNumber(_total(rubrics)),
          'maxTotal': formatCamporeeScoreNumber(
            rubrics.fold<double>(0, (sum, r) => sum + r.maxPoints),
          ),
        },
      ),
      confirmLabel: 'camporees.judge.confirm_action'.tr(),
    );
    if (confirmed != true || !mounted) return;

    HapticFeedback.mediumImpact();
    final ok = await ref
        .read(camporeeScoreSubmissionProvider(_params).notifier)
        .submit(
          items: items,
          notes: _notesController.text.trim(),
        );

    if (!mounted) return;
    if (ok) {
      SacSnackBar.show(context, 'camporees.judge.score_saved'.tr());
      return;
    }
    final message =
        ref.read(camporeeScoreSubmissionProvider(_params)).errorMessage;
    await _showScoreError(
      message ?? 'camporees.judge.score_save_failed'.tr(),
    );
  }

  Future<void> _showScoreError(String message) {
    final title = 'camporees.judge.score_save_failed'.tr();
    return SacDialog.present<void>(
      context,
      builder: (dialogContext) {
        final colors = dialogContext.sac;
        return SacDialog(
          title: title,
          content: message == title ? null : message,
          icon: HugeIcons.strokeRoundedAlert02,
          iconColor: colors.error,
          iconBackgroundColor: colors.error.withValues(alpha: 0.12),
          actions: [
            SacDialogAction(
              label: 'common.close'.tr(),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final officialAsync = ref.watch(camporeeOfficialScoreProvider(_params));
    final rubricsAsync =
        ref.watch(camporeeEventRubricsProvider(widget.eventId));
    final submitState = ref.watch(camporeeScoreSubmissionProvider(_params));
    // Enviado: el botón no vuelve mientras llega el puntaje oficial.
    final isSubmitting = submitState.isLoading || submitState.success;
    final c = context.sac;
    final title = widget.eventTitle?.trim().isNotEmpty == true
        ? widget.eventTitle!
        : 'camporees.judge.event_fallback'.tr(
            namedArgs: {'eventId': '${widget.eventId}'},
          );
    final clubLabel = widget.clubLabel?.trim().isNotEmpty == true
        ? widget.clubLabel!
        : 'camporees.judge.section_label'.tr(
            namedArgs: {'sectionId': '${widget.clubSectionId}'},
          );

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
        title: (officialAsync.value != null
                ? 'camporees.judge.official_title'
                : 'camporees.judge.score_title')
            .tr(),
        frosted: true,
      ),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => SafeArea(
            top: false,
            child: officialAsync.when(
              loading: () => const Center(child: SacLoading()),
              error: (error, _) => SacErrorState(
                scrollable: true,
                title: 'camporees.judge.official_score_error'.tr(),
                message: userErrorMessage(error),
                padding: SacTopBar.paddingBelowBar(
                  context,
                  const EdgeInsets.all(24),
                ),
                onRetry: () =>
                    ref.invalidate(camporeeOfficialScoreProvider(_params)),
              ),
              data: (official) {
                if (official != null) {
                  return _OfficialScoreView(
                    score: official,
                    title: title,
                    clubLabel: clubLabel,
                  );
                }
                return rubricsAsync.when(
                  data: (sheet) {
                    final rubrics = sheet.rubrics;
                    _syncControllers(rubrics);
                    if (rubrics.isEmpty) {
                      return SacEmptyState(
                        scrollable: true,
                        icon: HugeIcons.strokeRoundedCheckList,
                        title: 'camporees.judge.no_rubrics'.tr(),
                        actionLabel: 'common.retry'.tr(),
                        actionIcon: HugeIcons.strokeRoundedRefresh,
                        actionVariant: SacButtonVariant.outline,
                        onAction: () => ref.invalidate(
                            camporeeEventRubricsProvider(widget.eventId)),
                      );
                    }

                    final opensAt = sheet.scoringOpensAt;
                    final isOpen =
                        opensAt == null || !opensAt.isAfter(DateTime.now());
                    final rawTotal = _total(rubrics);
                    final officialTotal = sheet.officialTotal(rawTotal);
                    final maxTotal = rubrics.fold<double>(
                      0,
                      (sum, rubric) => sum + rubric.maxPoints,
                    );

                    return Column(
                      children: [
                        Expanded(
                          child: ListView(
                            padding: SacTopBar.paddingBelowBar(context,
                                const EdgeInsets.fromLTRB(16, 8, 16, 16)),
                            children: [
                              _ScoreIdentityCard(
                                title: title,
                                clubLabel: clubLabel,
                              ),
                              const SizedBox(height: 14),
                              if (!isOpen) ...[
                                SacNotice(
                                  text: 'camporees.judge.opens_at_notice'.tr(
                                    namedArgs: {
                                      'date':
                                          formatCamporeeScoreDateTime(opensAt),
                                    },
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              for (var i = 0; i < rubrics.length; i++) ...[
                                StaggeredListItem(
                                  index: i,
                                  child: _RubricScoreCard(
                                    rubric: rubrics[i],
                                    controller:
                                        _pointControllers[rubrics[i].rubricId]!,
                                    awarded: _pointsFor(rubrics[i].rubricId),
                                    enabled: isOpen,
                                    onChanged: (_) => setState(() {}),
                                    onStep: (delta) =>
                                        _adjustPoints(rubrics[i], delta),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (isOpen)
                                SacTextField(
                                  controller: _notesController,
                                  label: 'camporees.judge.notes_label'.tr(),
                                  maxLines: 4,
                                ),
                            ],
                          ),
                        ),
                        if (isOpen)
                          _ScoreSubmitBar(
                            total: formatCamporeeScoreNumber(officialTotal),
                            maxTotal: formatCamporeeScoreNumber(maxTotal),
                            minPoints: sheet.minPoints > 0
                                ? formatCamporeeScoreNumber(sheet.minPoints)
                                : null,
                            isLoading: isSubmitting,
                            onSubmit:
                                isSubmitting ? null : () => _submit(rubrics),
                          ),
                      ],
                    );
                  },
                  loading: () => const Center(child: SacLoading()),
                  error: (error, _) => SacErrorState(
                    scrollable: true,
                    title: 'camporees.judge.rubrics_error'.tr(),
                    message: userErrorMessage(error),
                    padding: SacTopBar.paddingBelowBar(
                      context,
                      const EdgeInsets.all(24),
                    ),
                    onRetry: () => ref.invalidate(
                        camporeeEventRubricsProvider(widget.eventId)),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreIdentityCard extends StatelessWidget {
  final String title;
  final String clubLabel;

  const _ScoreIdentityCard({
    required this.title,
    required this.clubLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final scheme = Theme.of(context).colorScheme;

    return SacCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppTheme.radiusSM),
            ),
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
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: c.text,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        height: 1.15,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  clubLabel,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: SacFontSize.bodyMedium,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RubricScoreCard extends StatelessWidget {
  final CamporeeRubric rubric;
  final TextEditingController controller;
  final double awarded;

  /// `false` antes de que empiece el evento: el criterio solo se lee.
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<double> onStep;

  const _RubricScoreCard({
    required this.rubric,
    required this.controller,
    required this.awarded,
    required this.enabled,
    required this.onChanged,
    required this.onStep,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final scheme = Theme.of(context).colorScheme;
    final step = _stepFor(rubric.maxPoints);
    final overMax = awarded > rubric.maxPoints;
    final atMin = awarded <= 0;
    final atMax = awarded >= rubric.maxPoints;
    final progress = rubric.maxPoints <= 0
        ? 0.0
        : (awarded / rubric.maxPoints).clamp(0.0, 1.0);

    return SacCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rubric.title,
            style: TextStyle(
              color: c.text,
              fontSize: SacFontSize.titleMedium,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              height: 1.2,
            ),
          ),
          if (rubric.description != null &&
              rubric.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              rubric.description!,
              style: TextStyle(
                color: c.textSecondary,
                height: 1.35,
                fontSize: SacFontSize.bodyMedium,
              ),
            ),
          ],
          if (enabled) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                _ScoreStepButton(
                  icon: HugeIcons.strokeRoundedMinusSign,
                  enabled: !atMin,
                  semanticLabel: 'camporees.judge.score_step_minus'.tr(
                    namedArgs: {'title': rubric.title},
                  ),
                  onTap: () => onStep(-step),
                ),
                Expanded(
                  child: Semantics(
                    textField: true,
                    label: 'camporees.judge.score_field_semantics'.tr(
                      namedArgs: {
                        'title': rubric.title,
                        'max': formatCamporeeScoreNumber(rubric.maxPoints),
                      },
                    ),
                    child: TextField(
                      controller: controller,
                      textAlign: TextAlign.center,
                      // Typing replaces the value instead of leaving "095".
                      onTap: () => controller.selection = TextSelection(
                        baseOffset: 0,
                        extentOffset: controller.text.length,
                      ),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9\.,]')),
                      ],
                      style: TextStyle(
                        color: overMax ? c.error : c.text,
                        fontSize: SacFontSize.displayLarge,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.8,
                        height: 1.1,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 4),
                      ),
                      onChanged: onChanged,
                    ),
                  ),
                ),
                _ScoreStepButton(
                  icon: HugeIcons.strokeRoundedAdd01,
                  enabled: !atMax,
                  semanticLabel: 'camporees.judge.score_step_plus'.tr(
                    namedArgs: {'title': rubric.title},
                  ),
                  onTap: () => onStep(step),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SacProgressBar(
              progress: progress,
              height: 6,
              color: overMax ? c.error : scheme.primary,
              fillDuration: SacMotion.press,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'camporees.judge.max_points_hint'.tr(
              namedArgs: {'max': formatCamporeeScoreNumber(rubric.maxPoints)},
            ),
            style: TextStyle(
              color: overMax ? c.error : c.textSecondary,
              fontSize: SacFontSize.bodySmall,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreStepButton extends StatelessWidget {
  final HugeIconData icon;
  final bool enabled;
  final String semanticLabel;
  final VoidCallback onTap;

  const _ScoreStepButton({
    required this.icon,
    required this.enabled,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = context.sac;
    final foreground = enabled ? scheme.onPrimaryContainer : c.textTertiary;
    final background = enabled ? scheme.primaryContainer : c.borderLight;

    return SacPressable(
      enabled: enabled,
      semanticLabel: semanticLabel,
      onTap: enabled ? onTap : null,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppTheme.radiusSM),
        ),
        child: HugeIcon(icon: icon, size: 20, color: foreground),
      ),
    );
  }
}

class _ScoreSubmitBar extends StatelessWidget {
  final String total;
  final String maxTotal;
  final String? minPoints;
  final bool isLoading;
  final VoidCallback? onSubmit;

  const _ScoreSubmitBar({
    required this.total,
    required this.maxTotal,
    required this.minPoints,
    required this.isLoading,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.borderLight)),
        boxShadow: [
          BoxShadow(
            color: c.shadow,
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '${'camporees.judge.total_caption'.tr()}:',
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: SacFontSize.bodyMedium,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'camporees.judge.total_value'.tr(
                    namedArgs: {'total': total, 'maxTotal': maxTotal},
                  ),
                  style: TextStyle(
                    color: c.text,
                    fontSize: SacFontSize.headlineMedium,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                if (minPoints != null) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'camporees.judge.min_points_hint'.tr(
                        namedArgs: {'min': minPoints!},
                      ),
                      textAlign: TextAlign.end,
                      maxLines: 2,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: SacFontSize.bodyMedium,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (onSubmit != null || isLoading) ...[
              const SizedBox(height: 12),
              SacButton.primary(
                text: 'camporees.judge.submit_score'.tr(),
                icon: HugeIcons.strokeRoundedSent,
                isLoading: isLoading,
                isEnabled: onSubmit != null,
                onPressed: onSubmit,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OfficialScoreView extends StatelessWidget {
  final CamporeeOfficialScore score;
  final String title;
  final String clubLabel;

  const _OfficialScoreView({
    required this.score,
    required this.title,
    required this.clubLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final evaluator = score.evaluatorName.trim().isEmpty
        ? 'camporees.judge.evaluator_unknown'.tr()
        : score.evaluatorName.trim();
    final submittedAt = score.submittedAt?.toLocal();
    final minimum = score.minimumAdjustment > 0
        ? formatCamporeeScoreNumber(score.totalAwarded)
        : null;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: SacTopBar.paddingBelowBar(
              context,
              const EdgeInsets.fromLTRB(16, 8, 16, 16),
            ),
            children: [
              _ScoreIdentityCard(title: title, clubLabel: clubLabel),
              const SizedBox(height: 14),
              SacCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'camporees.judge.evaluated_by'.tr(),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: SacFontSize.bodySmall,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      evaluator,
                      style: TextStyle(
                        color: c.text,
                        fontSize: SacFontSize.headlineSmall,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (submittedAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        formatCamporeeScoreDateTime(submittedAt),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: SacFontSize.bodyMedium,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (score.isNoShow) ...[
                const SizedBox(height: 12),
                Text(
                  'camporees.judge.no_show_result'.tr(),
                  style: TextStyle(
                    color: c.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              for (final item in score.items) ...[
                const SizedBox(height: 12),
                SacCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          color: c.text,
                          fontSize: SacFontSize.titleMedium,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'camporees.judge.total_value'.tr(
                          namedArgs: {
                            'total':
                                formatCamporeeScoreNumber(item.awardedPoints),
                            'maxTotal':
                                formatCamporeeScoreNumber(item.maxPoints),
                          },
                        ),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SacProgressBar(
                        progress: item.maxPoints <= 0
                            ? 0
                            : (item.awardedPoints / item.maxPoints)
                                .clamp(0.0, 1.0),
                      ),
                    ],
                  ),
                ),
              ],
              if (score.notes != null && score.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                SacCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'camporees.judge.notes_label'.tr(),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: SacFontSize.bodySmall,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        score.notes!,
                        style: TextStyle(color: c.text, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        _ScoreSubmitBar(
          total: formatCamporeeScoreNumber(score.totalAwarded),
          maxTotal: formatCamporeeScoreNumber(score.totalMax),
          minPoints: minimum,
          isLoading: false,
          onSubmit: null,
        ),
      ],
    );
  }
}

double _stepFor(double maxPoints) {
  return maxPoints == maxPoints.truncateToDouble() ? 1 : 0.5;
}
