import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart' as intl;
import 'package:sacdia_app/core/errors/forbidden.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/app_logger.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/widgets/sac_badge.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/core/widgets/sac_empty_state.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/widgets/sac_filter_chip.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_pdf_viewer.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/core/widgets/sac_stat_tile.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/features/coordinator/domain/entities/coordinator_report.dart';
import 'package:sacdia_app/features/coordinator/domain/entities/report_compliance.dart';
import 'package:sacdia_app/features/coordinator/presentation/providers/coordinator_reports_providers.dart';
import 'package:sacdia_app/features/coordinator/presentation/widgets/coordinator_bone.dart';

const Duration _kStagger = Duration(milliseconds: 60);

/// Read-only monthly report compliance of the coordinator's clubs.
///
/// Month chips, the month's compliance totals and one card per club with its
/// status (submitted / pending / overdue) and the PDFs the backend serves.
/// Quarterly and annual reports are not shown to coordinators. No finalize,
/// regenerate or submit actions: coordinators review, they do not run the
/// clubs' reports.
class CoordinatorReportsView extends ConsumerWidget {
  const CoordinatorReportsView({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(reportComplianceProvider);
    ref.invalidate(coordinatorReportListProvider);
    try {
      await ref.read(reportComplianceProvider(kWholeYearCompliance).future);
    } catch (_) {
      // The error state renders the failure.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sac;
    final accent = SacAccent.of(context);
    final yearAsync = ref.watch(reportComplianceProvider(kWholeYearCompliance));

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
        title: 'coordinator.reports.title'.tr(),
        frosted: true,
      ),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => SafeArea(
            top: false,
            child: yearAsync.when(
              skipLoadingOnReload: yearAsync.hasValue,
              loading: () => const _ReportsScroll(
                onRefresh: null,
                children: [_ReportsSkeleton()],
              ),
              error: (error, _) => isForbiddenFailure(error)
                  ? ForbiddenView(
                      padding: SacTopBar.paddingBelowBar(
                        context,
                        const EdgeInsets.all(32),
                      ),
                    )
                  : SacErrorState(
                      title: 'coordinator.reports.error_title'.tr(),
                      message: 'coordinator.reports.error_message'.tr(),
                      onRetry: () => ref.invalidate(reportComplianceProvider),
                      padding: SacTopBar.paddingBelowBar(
                        context,
                        const EdgeInsets.all(32),
                      ),
                    ),
              data: (year) {
                if (year.clubs.isEmpty) {
                  return RefreshIndicator(
                    color: accent.color,
                    edgeOffset: SacTopBar.frostedInset(context),
                    onRefresh: () => _refresh(ref),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: SacTopBar.frostedInset(context),
                            ),
                            child: SacEmptyState(
                              icon: HugeIcons.strokeRoundedChartBarLine,
                              title: 'coordinator.reports.empty_title'.tr(),
                              body: 'coordinator.reports.empty_body'.tr(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return _ReportsScroll(
                  onRefresh: () => _refresh(ref),
                  children: [_ReportsContent(year: year)],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportsScroll extends StatelessWidget {
  const _ReportsScroll({required this.onRefresh, required this.children});

  final Future<void> Function()? onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.horizontalPadding(context);
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: SacTopBar.paddingBelowBar(
            context,
            EdgeInsets.fromLTRB(hPad, 16, hPad, 32),
          ),
          sliver: SliverList(delegate: SliverChildListDelegate(children)),
        ),
      ],
    );
    if (onRefresh == null) return scroll;
    return RefreshIndicator(
      color: SacAccent.of(context).color,
      edgeOffset: SacTopBar.frostedInset(context),
      onRefresh: onRefresh!,
      child: scroll,
    );
  }
}

// ── Labels ──────────────────────────────────────────────────────────────────

/// "oct 2026" (UI locale).
String reportPeriodLabel(BuildContext context, ReportPeriodKey period) {
  final locale = Localizations.maybeLocaleOf(context)?.toLanguageTag();
  return intl.DateFormat.yMMM(locale)
      .format(DateTime(period.year, period.index));
}

// ── Content ─────────────────────────────────────────────────────────────────

class _ReportsContent extends ConsumerWidget {
  const _ReportsContent({required this.year});

  /// Whole-year compliance: periods for the chips and the defaults.
  final ReportCompliance year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picked = ref.watch(coordinatorReportPeriodProvider);
    final periods = year.startedPeriods;
    final fallback = year.defaultPeriod;
    final ReportPeriodKey? period = picked ??
        (fallback == null
            ? null
            : (year: fallback.year, index: fallback.index));

    final complianceAsync =
        ref.watch(reportComplianceProvider(complianceQueryFor(period)));
    final listQuery = (year: period?.year, period: period?.index);
    final reportsAsync = ref.watch(coordinatorReportListProvider(listQuery));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (periods.isNotEmpty) ...[
          _PeriodChips(periods: periods, selected: period),
          const SizedBox(height: 16),
        ],
        complianceAsync.when(
          skipLoadingOnReload: complianceAsync.hasValue,
          loading: () => const _PeriodSkeleton(),
          error: (error, _) => isForbiddenFailure(error)
              ? const ForbiddenView()
              : SacErrorState(
                  title: 'coordinator.reports.error_title'.tr(),
                  message: 'coordinator.reports.error_message'.tr(),
                  onRetry: () => ref.invalidate(reportComplianceProvider),
                ),
          data: (compliance) => _PeriodBody(
            compliance: compliance,
            dueAt: _dueAtFor(year, period),
            // `index` is 1-12, so this is the first day of the next month.
            periodClosed: period != null &&
                !year.asOf
                    .isBefore(DateTime.utc(period.year, period.index + 1)),
            reportsAsync: reportsAsync,
            onRetryReports: () =>
                ref.invalidate(coordinatorReportListProvider(listQuery)),
          ),
        ),
      ],
    );
  }

  static DateTime? _dueAtFor(ReportCompliance year, ReportPeriodKey? period) {
    if (period == null) return null;
    for (final p in year.monthlyPeriods) {
      if (p.year == period.year && p.index == period.index) return p.dueAt;
    }
    return null;
  }
}

class _PeriodChips extends ConsumerWidget {
  const _PeriodChips({
    required this.periods,
    required this.selected,
  });

  final List<ReportCompliancePeriod> periods;
  final ReportPeriodKey? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: SacFilterChip.barHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: periods.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final p = periods[index];
          final key = (year: p.year, index: p.index);
          return SacFilterChip(
            variant: SacFilterChipVariant.quiet,
            label: reportPeriodLabel(context, key),
            selected: key == selected,
            count: p.counts.overdue > 0 ? p.counts.overdue : null,
            onTap: () =>
                ref.read(coordinatorReportPeriodProvider.notifier).state = key,
          );
        },
      ),
    );
  }
}

class _PeriodBody extends StatelessWidget {
  const _PeriodBody({
    required this.compliance,
    required this.dueAt,
    required this.periodClosed,
    required this.reportsAsync,
    required this.onRetryReports,
  });

  final ReportCompliance compliance;
  final DateTime? dueAt;
  final bool periodClosed;
  final AsyncValue<List<CoordinatorReport>> reportsAsync;
  final VoidCallback onRetryReports;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final textTheme = Theme.of(context).textTheme;
    final counts = compliance.monthly;
    final clubs = compliance.clubs;
    final reportsByClub = groupReportsByClub(
      clubs,
      reportsAsync.value ?? const [],
    );
    final locale = Localizations.maybeLocaleOf(context)?.toLanguageTag();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ComplianceStatTiles(counts: counts),
        if (dueAt != null) ...[
          const SizedBox(height: 8),
          Text(
            'coordinator.reports.due_on'.tr(
              namedArgs: {
                'date': intl.DateFormat.yMMMd(locale).format(dueAt!.toLocal()),
              },
            ),
            style: textTheme.bodySmall?.copyWith(color: c.textSecondary),
          ),
        ],
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            'coordinator.reports.clubs_title'.tr(),
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (reportsAsync.hasError && !reportsAsync.isLoading) ...[
          _PdfListError(onRetry: onRetryReports),
          const SizedBox(height: 10),
        ],
        if (clubs.isEmpty)
          SacEmptyState(
            icon: HugeIcons.strokeRoundedChartBarLine,
            title: 'coordinator.reports.period_empty_title'.tr(),
            body: 'coordinator.reports.period_empty_body'.tr(),
          )
        else
          for (var i = 0; i < clubs.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            ClubReportCard(
              club: clubs[i],
              reports: reportsByClub[clubs[i].clubId] ?? const [],
              reportsLoading: reportsAsync.isLoading,
              periodClosed: periodClosed,
              delay: _kStagger * (i < 8 ? i : 8),
            ),
          ],
      ],
    );
  }
}

/// Submitted / pending / overdue tiles. Shared with the hub summary.
class ComplianceStatTiles extends StatelessWidget {
  const ComplianceStatTiles({super.key, required this.counts, this.onTap});

  final ReportCounts counts;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SacStatTile(
              icon: HugeIcons.strokeRoundedCheckmarkCircle02,
              value: counts.submitted,
              label: 'coordinator.reports.stat.submitted'.tr(),
              tone: counts.submitted > 0
                  ? SacStatTone.success
                  : SacStatTone.neutral,
              onTap: onTap,
              animate: true,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SacStatTile(
              icon: HugeIcons.strokeRoundedClock01,
              value: counts.pending,
              label: 'coordinator.reports.stat.pending'.tr(),
              tone: counts.pending > 0
                  ? SacStatTone.warning
                  : SacStatTone.neutral,
              onTap: onTap,
              animate: true,
              animationDelay: _kStagger,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SacStatTile(
              icon: HugeIcons.strokeRoundedAlert02,
              value: counts.overdue,
              label: 'coordinator.reports.stat.overdue'.tr(),
              tone:
                  counts.overdue > 0 ? SacStatTone.error : SacStatTone.neutral,
              onTap: onTap,
              animate: true,
              animationDelay: _kStagger * 2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Status pill of a club / period. Icon + text, so meaning is not color-only.
class ReportStatusBadge extends StatelessWidget {
  const ReportStatusBadge({
    super.key,
    required this.status,
    this.periodClosed = false,
  });

  final ReportComplianceStatus status;

  /// The month already ended: a club with nothing expected did not owe a
  /// report (it was not enrolled), it is not still in progress.
  final bool periodClosed;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      ReportComplianceStatus.submitted => SacBadge.success(
          icon: HugeIcons.strokeRoundedCheckmarkCircle02,
          label: 'coordinator.reports.status.submitted'.tr(),
        ),
      ReportComplianceStatus.pending => SacBadge.warning(
          icon: HugeIcons.strokeRoundedClock01,
          label: 'coordinator.reports.status.pending'.tr(),
        ),
      ReportComplianceStatus.overdue => SacBadge.error(
          icon: HugeIcons.strokeRoundedAlert02,
          label: 'coordinator.reports.status.overdue'.tr(),
        ),
      ReportComplianceStatus.notDue => SacBadge(
          variant: SacBadgeVariant.neutral,
          icon: HugeIcons.strokeRoundedCalendar03,
          label: (periodClosed
                  ? 'coordinator.reports.status.not_expected'
                  : 'coordinator.reports.status.not_due')
              .tr(),
        ),
    };
  }
}

class ClubReportCard extends StatelessWidget {
  const ClubReportCard({
    super.key,
    required this.club,
    required this.reports,
    required this.reportsLoading,
    this.periodClosed = false,
    this.delay = Duration.zero,
  });

  final ClubReportCompliance club;
  final List<CoordinatorReport> reports;
  final bool reportsLoading;
  final bool periodClosed;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final textTheme = Theme.of(context).textTheme;
    final counts = club.monthly;
    final pdfs = reports.where((r) => r.hasPdf).toList();
    final showProgress = counts.expected > 1;

    return SacCard(
      animate: true,
      animationDelay: delay,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      club.clubName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                    if (club.localFieldName != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        club.localFieldName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ],
                    if (showProgress) ...[
                      const SizedBox(height: 2),
                      Text(
                        'coordinator.reports.progress'.tr(
                          namedArgs: {
                            'submitted': '${counts.submitted}',
                            'expected': '${counts.expected}',
                          },
                        ),
                        style: textTheme.bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ReportStatusBadge(
                status: counts.status,
                periodClosed: periodClosed,
              ),
            ],
          ),
          if (pdfs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(height: 1, thickness: 1, color: c.border),
            for (final report in pdfs)
              _PdfRow(report: report, clubName: club.clubName),
          ] else if (!reportsLoading && counts.expected > 0) ...[
            const SizedBox(height: 8),
            Text(
              'coordinator.reports.no_pdf'.tr(),
              style: textTheme.bodySmall?.copyWith(color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

class _PdfRow extends ConsumerStatefulWidget {
  const _PdfRow({required this.report, required this.clubName});

  final CoordinatorReport report;
  final String clubName;

  @override
  ConsumerState<_PdfRow> createState() => _PdfRowState();
}

class _PdfRowState extends ConsumerState<_PdfRow> {
  static const _tag = 'CoordinatorReportsView';
  bool _opening = false;

  String get _label {
    final type = widget.report.clubTypeName?.trim();
    if (type != null && type.isNotEmpty) {
      return 'coordinator.reports.view_pdf_type'.tr(namedArgs: {'type': type});
    }
    return 'coordinator.reports.view_pdf'.tr();
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final path =
          await ref.read(coordinatorReportPdfProvider(widget.report.id).future);
      if (!mounted) return;
      SacPdfViewer.show(context, pdfSource: path, title: widget.clubName);
    } catch (e) {
      AppLogger.w('Error al abrir PDF de informe', tag: _tag, error: e);
      if (!mounted) return;
      SacSnackBar.show(
        context,
        isForbiddenFailure(e)
            ? 'coordinator.reports.errors.forbidden'.tr()
            : 'coordinator.reports.pdf_error'.tr(),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final textTheme = Theme.of(context).textTheme;
    const HugeIconData icon = HugeIcons.strokeRoundedPdf02;

    return SacInkWell(
      onTap: _opening ? null : _open,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              HugeIcon(icon: icon, size: 20, color: c.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _label,
                  style: textTheme.bodyMedium?.copyWith(color: c.text),
                ),
              ),
              if (_opening)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: const SacLoadingSmall(),
                )
              else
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

class _PdfListError extends StatelessWidget {
  const _PdfListError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return SacCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          HugeIcon(
            icon: HugeIcons.strokeRoundedAlert02,
            size: 20,
            color: c.error,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'coordinator.reports.list_error'.tr(),
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: c.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          SacButton.ghost(
            text: 'common.retry'.tr(),
            onPressed: onRetry,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ],
      ),
    );
  }
}

// ── Skeletons ───────────────────────────────────────────────────────────────

class _ReportsSkeleton extends StatelessWidget {
  const _ReportsSkeleton();

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CoordinatorBone(width: 84, height: 28),
              SizedBox(width: 8),
              CoordinatorBone(width: 96, height: 28),
              SizedBox(width: 8),
              CoordinatorBone(width: 72, height: 28),
            ],
          ),
          SizedBox(height: 16),
          _PeriodSkeleton(),
        ],
      ),
    );
  }
}

class _PeriodSkeleton extends StatelessWidget {
  const _PeriodSkeleton();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: SacStatTile.skeleton()),
                SizedBox(width: 10),
                Expanded(child: SacStatTile.skeleton()),
                SizedBox(width: 10),
                Expanded(child: SacStatTile.skeleton()),
              ],
            ),
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            const SacCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CoordinatorBone(width: 160, height: 14),
                        SizedBox(height: 6),
                        CoordinatorBone(width: 110, height: 12),
                      ],
                    ),
                  ),
                  CoordinatorBone(width: 72, height: 22),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
