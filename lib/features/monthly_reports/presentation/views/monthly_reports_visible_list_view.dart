import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/authorization/generated/permission_keys.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_empty_state.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/status_progress/sac_grouped_section.dart';
import 'package:sacdia_app/features/auth/domain/utils/authorization_utils.dart'
    show hasAnyPermission;
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/dashboard/domain/entities/dashboard_pending.dart';
import 'package:sacdia_app/features/dashboard/presentation/providers/dashboard_pending_provider.dart';
import 'package:sacdia_app/features/enrollment/domain/entities/enrollment.dart';
import 'package:sacdia_app/features/enrollment/presentation/providers/enrollment_providers.dart';
import 'package:sacdia_app/features/members/presentation/providers/members_providers.dart';

import '../../domain/entities/monthly_report.dart';
import '../providers/monthly_reports_providers.dart';
import '../utils/monthly_report_period.dart';
import '../widgets/monthly_report_history.dart';
import '../widgets/monthly_report_motion.dart';
import 'monthly_report_detail_view.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;

/// Inicio de Reportes: arriba «Por atender» con el borrador del mes en curso,
/// debajo el historial agrupado por año.
class MonthlyReportsVisibleListView extends ConsumerWidget {
  const MonthlyReportsVisibleListView({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(currentEnrollmentProvider);
    ref.invalidate(visibleMonthlyReportsProvider);
    ref.invalidate(monthlyReportsByEnrollmentProvider);
    ref.invalidate(dashboardPendingProvider);
    try {
      await ref.read(monthlyReportsHistoryProvider.future);
    } catch (_) {
      // El error queda en el provider y la vista lo muestra.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportsAsync = ref.watch(monthlyReportsHistoryProvider);
    final hasClubContext = ref.watch(clubContextProvider).currentValue != null;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: context.sac.background,
      appBar: SacTopBar(
        title: 'monthly_reports.visible.title'.tr(),
        onBack: () => context.go(RouteNames.homeDashboard),
        frosted: true,
      ),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => reportsAsync.when(
            loading: () => const MonthlyReportSkeletonList(),
            error: (e, _) => SacErrorState(
              title: 'common.error_state.title'.tr(),
              message: userErrorMessage(e),
              onRetry: () => _refresh(ref),
            ),
            data: (reports) => RefreshIndicator(
              color: SacAccent.of(context).color,
              onRefresh: () => _refresh(ref),
              child: _HomeBody(
                reports: reports,
                hasClubContext: hasClubContext,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeBody extends ConsumerWidget {
  final List<VisibleMonthlyReport> reports;
  final bool hasClubContext;

  const _HomeBody({required this.reports, required this.hasClubContext});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = MonthlyReportPeriod.forPreparation();
    VisibleMonthlyReport? current;
    for (final report in reports) {
      if (report.month == target.month && report.year == target.year) {
        current = report;
      }
    }
    final draft =
        current?.reportStatus == MonthlyReportStatus.draft ? current : null;
    // Sin informe del mes: quien tiene club puede empezarlo. Una lista
    // multi-club (coordinación) no tiene un club propio que preparar.
    // Solo quien puede llenarlo: el tesorero lo lee, no lo empieza.
    final canFill = hasAnyPermission(
      ref.watch(authNotifierProvider).value,
      const {Permissions.reportsSubmit},
    );
    final canStart = current == null && hasClubContext && canFill;
    // El mes que ya venció y sigue sin entregar: Inicio lo reclama con esta
    // misma respuesta, así que aquí tiene que poder llenarse.
    final overdue = hasClubContext && canFill
        ? _overdueEntry(
            ref.watch(dashboardPendingProvider).currentValue,
            target,
          )
        : null;
    final attention = [
      if (overdue != null) overdue,
      if (draft != null || canStart)
        _AttentionEntry(
          draft: draft,
          month: target.month,
          year: target.year,
        ),
    ];
    final inAttention = {for (final entry in attention) entry.draft?.id};
    final history =
        reports.where((report) => !inAttention.contains(report.id)).toList();

    final children = <Widget>[
      if (attention.isNotEmpty)
        MonthlyReportEntrance(child: _AttentionSection(entries: attention)),
      if (history.isNotEmpty)
        MonthlyReportEntrance(
          index: 1,
          child: MonthlyReportYearGroups(
            reports: history,
            showClub: !hasClubContext,
            onOpen: (report) => Navigator.push(
              context,
              SacSharedAxisRoute(
                builder: (_) => MonthlyReportDetailView(reportId: report.id),
              ),
            ),
          ),
        )
      else if (attention.isEmpty)
        MonthlyReportEntrance(
          index: 1,
          child: Padding(
            padding: const EdgeInsets.only(top: 48),
            child: SacEmptyState(
              icon: HugeIcons.strokeRoundedFile01,
              title: 'monthly_reports.visible.empty_title'.tr(),
              body: 'monthly_reports.visible.empty_subtitle'.tr(),
            ),
          ),
        ),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: SacTopBar.paddingBelowBar(
          context, const EdgeInsets.only(top: 0, bottom: 32)),
      children: children,
    );
  }

  /// `null` si no hay informe pendiente, si es el del mes en curso (ya tiene su
  /// fila) o si el informe del mes no se puede llenar (ya no es borrador).
  _AttentionEntry? _overdueEntry(
    DashboardPending? pending,
    MonthlyReportPeriod target,
  ) {
    for (final item in pending?.items ?? const <PendingItem>[]) {
      final month = item.periodMonth;
      final year = item.periodYear;
      if (item.type != PendingItemType.monthlyReport) continue;
      if (month == null || year == null) continue;
      if (month == target.month && year == target.year) continue;
      VisibleMonthlyReport? report;
      for (final candidate in reports) {
        if (candidate.month == month && candidate.year == year) {
          report = candidate;
        }
      }
      if (report != null && report.reportStatus != MonthlyReportStatus.draft) {
        continue;
      }
      return _AttentionEntry(
        draft: report,
        month: month,
        year: year,
        daysLeft: item.daysLeft,
      );
    }
    return null;
  }
}

/// Un informe por llenar. `draft == null`: todavía no existe.
class _AttentionEntry {
  final VisibleMonthlyReport? draft;
  final int month;
  final int year;

  /// Solo el del mes anterior: días hasta el corte (negativo si ya venció).
  final int? daysLeft;

  const _AttentionEntry({
    required this.draft,
    required this.month,
    required this.year,
    this.daysLeft,
  });
}

/// «Por atender»: el borrador del mes en curso y, encima, el del mes anterior
/// si sigue sin entregar. Si el informe todavía no existe, la fila lo crea al
/// tocarla.
class _AttentionSection extends ConsumerWidget {
  final List<_AttentionEntry> entries;

  const _AttentionSection({required this.entries});

  void _open(BuildContext context, String reportId) {
    Navigator.push(
      context,
      SacSharedAxisRoute(
        builder: (_) => MonthlyReportDetailView(reportId: reportId),
      ),
    );
  }

  Future<void> _start(
    BuildContext context,
    WidgetRef ref,
    _AttentionEntry entry,
  ) async {
    Enrollment? enrollment;
    try {
      enrollment = await ref.read(currentEnrollmentProvider.future);
    } on Failure catch (failure) {
      if (!context.mounted) return;
      SacSnackBar.show(context, userErrorMessage(failure),
          isError: true, behavior: SnackBarBehavior.fixed);
      return;
    }
    if (!context.mounted) return;
    final enrollmentId = enrollment?.endpointId;
    if (enrollmentId == null || enrollmentId == '0') {
      SacSnackBar.show(context, 'monthly_reports.visible.no_enrollment'.tr(),
          behavior: SnackBarBehavior.fixed);
      return;
    }

    final report =
        await ref.read(monthlyReportMutationProvider.notifier).getOrCreateDraft(
              MonthlyReportDraftParams(
                enrollmentId: enrollmentId,
                month: entry.month,
                year: entry.year,
              ),
            );
    if (!context.mounted) return;
    if (report == null) {
      final state = ref.read(monthlyReportMutationProvider);
      SacSnackBar.show(context,
          state.errorMessage ?? 'monthly_reports.visible.prepare_error'.tr(),
          behavior: SnackBarBehavior.fixed);
      return;
    }
    _open(context, report.id);
  }

  String _subtitle(_AttentionEntry entry) {
    final draft = entry.draft;
    final pending = draft?.pendingSections;
    final daysLeft = entry.daysLeft;
    final String state;
    if (draft == null) {
      state = 'monthly_reports.attention.not_started'.tr();
    } else if (pending != null && pending > 0) {
      state = 'monthly_reports.attention.draft_pending'.plural(pending);
    } else {
      state = 'monthly_reports.attention.draft'.tr();
    }
    if (daysLeft == null) return state;
    return '${monthlyReportDueLabel(daysLeft)} · $state';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(monthlyReportMutationProvider).isLoading;

    return SacGroupedSection(
      label: 'monthly_reports.attention.title'.tr(),
      count: entries.length,
      children: [
        for (final entry in entries)
          MonthlyReportAttentionRow(
            key: Key(
              entry.daysLeft == null
                  ? 'monthly-report-attention-row'
                  : 'monthly-report-overdue-row',
            ),
            title: '${monthlyReportMonthName(entry.month)} ${entry.year}',
            subtitle: _subtitle(entry),
            busy: busy,
            onTap: busy
                ? null
                : () => entry.draft != null
                    ? _open(context, entry.draft!.id)
                    : _start(context, ref, entry),
          ),
      ],
    );
  }
}
