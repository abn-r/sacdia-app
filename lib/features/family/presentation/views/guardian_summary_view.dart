import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/widgets/sac_button.dart';
import '../../../../core/widgets/sac_list_row.dart';
import '../../../../core/widgets/sac_loading.dart';
import '../../../../core/widgets/sac_progress_bar.dart';
import '../../../../core/widgets/sac_tone.dart';
import '../../../../core/widgets/sac_top_bar.dart';
import '../../../../core/widgets/sac_value_row.dart';
import '../../../../core/widgets/status_progress/status_progress.dart';
import '../../domain/entities/dependent_progress_summary.dart';
import '../family_error_messages.dart';
import '../providers/family_providers.dart';

/// Resumen que el tutor ve de un menor (FP3-26): progreso de clases,
/// especialidades y asistencia del año.
///
/// No hay salud, evidencias, notas, contacto ni mensajes: el modelo solo lee
/// esas llaves del servidor. Un tutor pendiente (409) o ajeno (404) ve el
/// mensaje por código, nunca el texto crudo.
class GuardianSummaryView extends ConsumerWidget {
  const GuardianSummaryView({super.key, required this.dependentId});

  final String dependentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sac;
    final summary = ref.watch(dependentProgressSummaryProvider(dependentId));

    return Scaffold(
      backgroundColor: c.background,
      appBar: SacTopBar(
        title: summary.maybeWhen(
          data: (s) => 'family.summary.title'
              .tr(namedArgs: {'name': (s.name ?? '—').trim()}),
          orElse: () => 'family.summary.subtitle'.tr(),
        ),
        backgroundColor: c.background,
        foregroundColor: c.text,
      ),
      body: summary.when(
        loading: () => const Center(child: SacLoading()),
        error: (error, _) => _SummaryError(
          error: error,
          onRetry: () =>
              ref.invalidate(dependentProgressSummaryProvider(dependentId)),
        ),
        data: (data) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(dependentProgressSummaryProvider(dependentId));
            await ref
                .read(dependentProgressSummaryProvider(dependentId).future)
                .then<void>((_) {}, onError: (_) {});
          },
          child: _SummaryBody(summary: data),
        ),
      ),
    );
  }
}

class _SummaryBody extends StatelessWidget {
  const _SummaryBody({required this.summary});

  final DependentProgressSummary summary;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('guardian_summary_list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 32),
      children: [
        const _PrivacyLine(),
        _ClassesGroup(classes: summary.classes),
        SacGroupedSection(
          key: const ValueKey('summary_honors_group'),
          label: 'family.summary.honors_title'.tr(),
          action: const SizedBox.shrink(),
          dividerIndent: 16,
          children: [
            SacValueRow(
              label: 'family.summary.honors_completed_label'.tr(),
              value: '${summary.honorsCompleted}',
            ),
            SacValueRow(
              label: 'family.summary.honors_in_progress_label'.tr(),
              value: '${summary.honorsInProgress}',
            ),
          ],
        ),
        _AttendanceGroup(attendance: summary.attendance),
      ],
    );
  }
}

/// What the summary leaves out, said once under the bar where it is read.
class _PrivacyLine extends StatelessWidget {
  const _PrivacyLine();

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedShield01,
              size: 16,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'family.summary.privacy_note'.tr(),
              key: const ValueKey('summary_privacy_note'),
              style: TextStyle(
                fontSize: SacFontSize.bodyMedium,
                height: 1.4,
                color: c.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClassesGroup extends StatelessWidget {
  const _ClassesGroup({required this.classes});

  final List<ClassProgressSummary> classes;

  @override
  Widget build(BuildContext context) {
    final empty = classes.isEmpty;
    return SacGroupedSection(
      key: const ValueKey('summary_classes_group'),
      label: 'family.summary.classes_title'.tr(),
      count: classes.length,
      action: empty ? const SizedBox.shrink() : null,
      children: [
        if (empty)
          SacListRow(
            key: const ValueKey('summary_no_classes'),
            leading: const SacListRowIcon(
              HugeIcons.strokeRoundedBook02,
              tone: SacTone.muted,
            ),
            title: 'family.summary.no_classes'.tr(),
          )
        else
          for (final item in classes) _ClassRow(item: item),
      ],
    );
  }
}

class _ClassRow extends StatelessWidget {
  const _ClassRow({required this.item});

  final ClassProgressSummary item;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context);
    return SacListRow(
      key: ValueKey('summary_class_${item.classId}'),
      leading: _ClassLogo(name: item.name),
      title: item.name,
      subtitleWidget: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'family.summary.sections_progress'.tr(namedArgs: {
              'done': '${item.sectionsCompleted}',
              'total': '${item.sectionsTotal}',
            }),
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              height: 1.3,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 7),
          SacProgressBar(
            progress: (item.progressPercent / 100).clamp(0.0, 1.0),
            height: 5,
          ),
        ],
      ),
      trailing: Text(
        '${item.progressPercent} %',
        style: TextStyle(
          fontSize: SacFontSize.titleMedium,
          fontWeight: FontWeight.w700,
          color: accent.color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// The class logo at its own proportions (one side bounded, `BoxFit.contain`);
/// a book tile when the class has none.
class _ClassLogo extends StatelessWidget {
  const _ClassLogo({required this.name});

  final String name;

  static const double _size = 40;

  @override
  Widget build(BuildContext context) {
    final asset = AppColors.classLogoAsset(name);
    const fallback = SacListRowIcon(HugeIcons.strokeRoundedBook02);
    if (asset == null) return fallback;
    return SizedBox(
      width: _size,
      height: _size,
      child: Image.asset(
        asset,
        fit: BoxFit.contain,
        cacheWidth: (_size * 3).round(),
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

class _AttendanceGroup extends StatelessWidget {
  const _AttendanceGroup({required this.attendance});

  final AttendanceSummary attendance;

  @override
  Widget build(BuildContext context) {
    final label = 'family.summary.attendance_title'.tr();
    if (attendance.activitiesTotal <= 0) {
      return SacGroupedSection(
        key: const ValueKey('summary_attendance_group'),
        label: label,
        action: const SizedBox.shrink(),
        children: [
          SacListRow(
            key: const ValueKey('summary_no_activities'),
            leading: const SacListRowIcon(
              HugeIcons.strokeRoundedCalendar03,
              tone: SacTone.muted,
            ),
            title: 'family.summary.no_activities'.tr(),
          ),
        ],
      );
    }
    final locale = context.locale.toString();
    final from = attendance.from;
    final to = attendance.to;
    return SacGroupedSection(
      key: const ValueKey('summary_attendance_group'),
      label: label,
      action: const SizedBox.shrink(),
      dividerIndent: 16,
      children: [
        SacValueRow(
          label: 'family.summary.attendance_activities_label'.tr(),
          value: 'family.summary.attendance_value'.tr(namedArgs: {
            'attended': '${attendance.activitiesAttended}',
            'total': '${attendance.activitiesTotal}',
            'percent': '${attendance.percent}',
          }),
        ),
        if (from != null && to != null)
          SacValueRow(
            label: 'family.summary.attendance_period_label'.tr(),
            value: 'family.summary.attendance_period'.tr(namedArgs: {
              'from': DateFormat.yMMMd(locale).format(from),
              'to': DateFormat.yMMMd(locale).format(to),
            }),
          ),
      ],
    );
  }
}

class _SummaryError extends StatelessWidget {
  const _SummaryError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    // 404 (ajeno o sin tutoría) y 409 (consentimiento sin verificar) no se
    // arreglan reintentando.
    final code = error is Failure ? (error as Failure).errorCode : null;
    final retryable = code != 'GUARDIANSHIP_NOT_FOUND' &&
        code != 'GUARDIANSHIP_CONSENT_NOT_VERIFIED';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              familyErrorMessage(error),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.sac.textSecondary,
                  ),
            ),
            const SizedBox(height: 16),
            if (retryable)
              SacButton.outline(text: 'common.retry'.tr(), onPressed: onRetry)
            else
              SacButton.outline(
                text: 'common.back'.tr(),
                onPressed: () => context.pop(),
              ),
          ],
        ),
      ),
    );
  }
}
