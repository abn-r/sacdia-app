import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/config/route_access.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/widgets/sac_badge.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';

import '../../../monthly_reports/presentation/utils/monthly_report_period.dart';
import '../../../enrollment/presentation/widgets/enrollment_status_card.dart';
import '../../domain/entities/dashboard_pending.dart';
import '../providers/dashboard_pending_provider.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_notice.dart';

/// Ruta de la app que atiende cada tipo de pendiente.
String pendingRouteFor(PendingItemType type) => switch (type) {
      PendingItemType.membershipRequests => RouteNames.homeMemberRequests,
      PendingItemType.evidenceFolder => RouteNames.homeEvidences,
      PendingItemType.monthlyReport => RouteNames.homeReports,
      PendingItemType.investitureAuthorizations =>
        RouteNames.investitureAuthorize,
      PendingItemType.uninsuredMembers => RouteNames.homeInsurance,
      PendingItemType.freeInsurance => RouteNames.homeInsuranceReassign,
    };

/// Tarjeta «Pendientes» del inicio en modo gestión.
///
/// Lee [dashboardPendingProvider] y suma, al principio, la inscripción anual
/// del club cuando le toca a este usuario ([annualEnrollmentTaskProvider]).
/// Es auxiliar: mientras carga por primera vez, si el servidor falla y no hay
/// inscripción pendiente, o si no hay nada que atender, no pinta nada. Sin
/// conexión sí avisa ([PendingTasksOffline]). Cuando se muestra reserva [bottomSpacing] debajo.
///
/// Se vuelve a pedir cada vez que el inicio reaparece (al volver de la pantalla
/// donde se atendió algo o de otra pestaña): si no, seguiría contando lo que ya
/// se resolvió. [TickerMode] se apaga con el inicio tapado; una hoja no lo tapa.
class PendingTasksCard extends ConsumerStatefulWidget {
  const PendingTasksCard({super.key, this.bottomSpacing = 16});

  final double bottomSpacing;

  @override
  ConsumerState<PendingTasksCard> createState() => _PendingTasksCardState();
}

class _PendingTasksCardState extends ConsumerState<PendingTasksCard> {
  static const _empty = DashboardPending(total: 0, urgent: 0, items: []);

  bool? _wasVisible;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final reappeared = _wasVisible == false && visible;
    _wasVisible = visible;
    if (!reappeared) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(dashboardPendingProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomSpacing = widget.bottomSpacing;
    final access = ref.watch(routeAccessProvider);
    // Cada fila lleva a una pantalla de gestión. El teléfono vinculado no abre
    // ninguna: no se pide `GET /dashboard/pending` y, si abriera alguna, solo
    // quedan las filas con destino permitido.
    final canOpenAny =
        PendingItemType.values.any((t) => access.canOpen(pendingRouteFor(t)));
    final request = canOpenAny ? ref.watch(dashboardPendingProvider) : null;
    final fetched = request?.value;
    // Sin red la tarjeta no puede callar: parecería que no hay pendientes.
    final offline = fetched == null &&
        request != null &&
        !request.isLoading &&
        isConnectivityError(request.error);
    final pending = fetched == null
        ? _empty
        : _withOpenableItems(
            fetched,
            (item) => access.canOpen(pendingRouteFor(item.type)),
          );
    final enrollmentTask = ref.watch(annualEnrollmentTaskProvider);
    final localRows = [
      if (enrollmentTask != null)
        PendingLocalRow(
          icon: HugeIcons.strokeRoundedAlert02,
          label: tr(enrollmentTask.isRejected
              ? 'enrollment.status.task_rejected'
              : 'enrollment.status.title_pending'),
          subtitle: enrollmentTask.isRejected
              ? _rejectionSubtitle(enrollmentTask.rejectionReason)
              : tr(enrollmentTask.isResubmit
                  ? 'enrollment.status.subtitle_inactive_action'
                  : 'enrollment.status.subtitle_pending_action'),
          // Without the annual enrollment the club can't operate this year:
          // urgent, same as a rejected folder or report.
          severity: PendingSeverity.urgent,
          onTap: () => openAnnualEnrollmentForm(context, ref, enrollmentTask),
        ),
    ];
    if (offline && localRows.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(bottom: bottomSpacing),
        child: PendingTasksOffline(
          onRetry: () => ref.invalidate(dashboardPendingProvider),
        ),
      );
    }
    if (pending.isEmpty && localRows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: PendingTasksPanel(
          pending: pending,
          localRows: localRows,
          onItemTap: (item) {
            context.push(pendingRouteFor(item.type));
          }),
    );
  }
}

/// «Pendientes» sin conexión: lo dice y deja reintentar.
class PendingTasksOffline extends StatelessWidget {
  const PendingTasksOffline({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: SacNotice(
              text: 'dashboard.pending.offline'.tr(),
              icon: HugeIcons.strokeRoundedWifiDisconnected01,
            ),
          ),
          const SizedBox(width: 8),
          SacButton.text(text: 'common.retry'.tr(), onPressed: onRetry),
        ],
      );
}

/// [pending] solo con las filas que cumplen [isOpenable]. Intacto si todas.
DashboardPending _withOpenableItems(
  DashboardPending pending,
  bool Function(PendingItem item) isOpenable,
) {
  final kept = pending.items.where(isOpenable).toList();
  if (kept.length == pending.items.length) return pending;
  return DashboardPending(
    sectionId: pending.sectionId,
    generatedAt: pending.generatedAt,
    total: kept.fold<int>(0, (sum, item) => sum + item.count),
    urgent: kept.where((i) => i.severity == PendingSeverity.urgent).length,
    items: kept,
  );
}

/// Motivo del rechazo como subtítulo de la fila, o `null` si no hay.
String? _rejectionSubtitle(String? reason) {
  final trimmed = reason?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return tr('enrollment.status.rejection_reason',
      namedArgs: {'reason': trimmed});
}

/// Fila de «Pendientes» que no viene de `GET /dashboard/pending` sino de otro
/// estado de la app (p. ej. la inscripción anual). Se pinta igual que las
/// demás, antes que ellas, y cuenta en «N por atender».
class PendingLocalRow {
  const PendingLocalRow({
    required this.icon,
    required this.label,
    required this.severity,
    required this.onTap,
    this.subtitle,
  });

  final HugeIconData icon;
  final String label;
  final String? subtitle;
  final PendingSeverity severity;
  final VoidCallback onTap;
}

/// Contenido de la tarjeta, sin dependencia de providers.
///
/// Colapsada por defecto; el estado es local y no se persiste.
class PendingTasksPanel extends StatefulWidget {
  const PendingTasksPanel({
    super.key,
    required this.pending,
    required this.onItemTap,
    this.localRows = const [],
  });

  final DashboardPending pending;
  final ValueChanged<PendingItem> onItemTap;

  /// Filas propias de la app, antes de las del servidor.
  final List<PendingLocalRow> localRows;

  @override
  State<PendingTasksPanel> createState() => _PendingTasksPanelState();
}

class _PendingTasksPanelState extends State<PendingTasksPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final pending = widget.pending;
    final reduceMotion = SacMotion.reduceMotionOf(context);
    final rows = <Widget>[
      for (final local in widget.localRows) _LocalPendingRow(row: local),
      for (final item in pending.items)
        _PendingRow(item: item, onTap: () => widget.onItemTap(item)),
    ];
    final toAttend = 'dashboard.pending.to_attend'
        .plural(pending.total + widget.localRows.length);
    final urgentCount = pending.urgent +
        widget.localRows
            .where((row) => row.severity == PendingSeverity.urgent)
            .length;
    final urgentLabel = urgentCount > 0
        ? 'dashboard.pending.urgent_count'.plural(urgentCount)
        : null;

    return SacCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: _expanded,
            child: SacPressable(
              semanticLabel: [
                tr('dashboard.pending.title'),
                toAttend,
                if (urgentLabel != null) urgentLabel,
              ].join(', '),
              onTap: () => setState(() => _expanded = !_expanded),
              child: ExcludeSemantics(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        _IconWell(
                          icon: HugeIcons.strokeRoundedTaskDone01,
                          background: c.warningContainer,
                          foreground: c.onWarningContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('dashboard.pending.title'),
                                style: TextStyle(
                                  fontSize: SacFontSize.titleMedium,
                                  fontWeight: FontWeight.w600,
                                  color: c.text,
                                ),
                              ),
                              Text(
                                toAttend,
                                style: TextStyle(
                                  fontSize: SacFontSize.bodySmall,
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (urgentLabel != null) ...[
                          const SizedBox(width: 8),
                          SacBadge.error(label: urgentLabel),
                        ],
                        const SizedBox(width: 8),
                        AnimatedRotation(
                          turns: _expanded ? 0.5 : 0,
                          duration:
                              reduceMotion ? Duration.zero : SacMotion.standard,
                          curve: SacMotion.easeOut,
                          child: HugeIcon(
                            icon: HugeIcons.strokeRoundedArrowDown01,
                            size: 22,
                            color: c.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: reduceMotion ? SacMotion.reducedSize : SacMotion.standard,
            curve: SacMotion.easeOut,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            thickness: 1,
                            indent: 48,
                            color: c.borderLight,
                          ),
                        rows[i],
                      ],
                      const SizedBox(height: 4),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _IconWell extends StatelessWidget {
  const _IconWell({
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final HugeIconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.radiusXS + 2),
      ),
      child: HugeIcon(icon: icon, size: 20, color: foreground),
    );
  }
}

class _PendingRow extends StatelessWidget {
  const _PendingRow({required this.item, required this.onTap});

  final PendingItem item;
  final VoidCallback onTap;

  HugeIconData get _icon => switch (item.type) {
        PendingItemType.membershipRequests => HugeIcons.strokeRoundedUserAdd01,
        PendingItemType.evidenceFolder => HugeIcons.strokeRoundedFolder01,
        PendingItemType.monthlyReport => HugeIcons.strokeRoundedFile01,
        PendingItemType.investitureAuthorizations =>
          HugeIcons.strokeRoundedMedal01,
        PendingItemType.uninsuredMembers => HugeIcons.strokeRoundedShield01,
        PendingItemType.freeInsurance =>
          HugeIcons.strokeRoundedArrowDataTransferHorizontal,
      };

  String get _label => tr('dashboard.pending.${switch (item.type) {
        PendingItemType.membershipRequests => 'membership_requests',
        PendingItemType.evidenceFolder => 'evidence_folder',
        PendingItemType.monthlyReport => 'monthly_report',
        PendingItemType.investitureAuthorizations =>
          'investiture_authorizations',
        PendingItemType.uninsuredMembers => 'uninsured_members',
        PendingItemType.freeInsurance => 'free_insurance',
      }}');

  String? get _subtitle {
    if (item.type == PendingItemType.uninsuredMembers) {
      final due = item.dueDate;
      final people = 'dashboard.pending.uninsured_people'.plural(item.count);
      if (due == null) return people;
      final date = DateFormat.MMMd(Intl.getCurrentLocale()).format(due);
      return tr(
        'dashboard.pending.uninsured_due',
        namedArgs: {'people': people, 'date': date},
      );
    }
    if (item.type == PendingItemType.freeInsurance) {
      return 'dashboard.pending.free_insurance_count'.plural(item.count);
    }
    if (item.type == PendingItemType.monthlyReport) return _reportSubtitle;
    if (item.type != PendingItemType.evidenceFolder) return null;
    final parts = [
      if ((item.rejectedCount ?? 0) > 0)
        'dashboard.pending.rejected_count'.plural(item.rejectedCount!),
      if ((item.notSubmittedCount ?? 0) > 0)
        'dashboard.pending.not_submitted_count'.plural(item.notSubmittedCount!),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// «Noviembre · Venció hace 21 días»: which report and how late it is.
  String? get _reportSubtitle {
    final month = item.periodMonth;
    final days = item.daysLeft;
    final parts = [
      if (month != null)
        toBeginningOfSentenceCase(
          DateFormat('LLLL', Intl.getCurrentLocale())
              .format(DateTime(item.periodYear ?? 2000, month)),
        ),
      if (days != null) monthlyReportDueLabel(days),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// Insurance and report rows say it all in the subtitle: a badge would
  /// repeat it (and cut the title short).
  bool get _hasBadge =>
      item.type != PendingItemType.uninsuredMembers &&
      item.type != PendingItemType.freeInsurance &&
      item.type != PendingItemType.monthlyReport;

  @override
  Widget build(BuildContext context) {
    final badgeText = _hasBadge ? '${item.count}' : null;
    final badge = badgeText == null
        ? null
        : switch (item.severity) {
            PendingSeverity.urgent => SacBadge.error(label: badgeText),
            PendingSeverity.warning => SacBadge.warning(label: badgeText),
            PendingSeverity.info => SacBadge.info(label: badgeText),
          };
    return _PendingRowLayout(
      icon: _icon,
      label: _label,
      subtitle: _subtitle,
      severity: item.severity,
      badge: badge,
      badgeText: badgeText,
      onTap: onTap,
    );
  }
}

class _LocalPendingRow extends StatelessWidget {
  const _LocalPendingRow({required this.row});

  final PendingLocalRow row;

  @override
  Widget build(BuildContext context) {
    return _PendingRowLayout(
      icon: row.icon,
      label: row.label,
      subtitle: row.subtitle,
      severity: row.severity,
      onTap: row.onTap,
    );
  }
}

/// Una fila de «Pendientes»: ícono por gravedad, título, subtítulo opcional,
/// insignia opcional y flecha.
class _PendingRowLayout extends StatelessWidget {
  const _PendingRowLayout({
    required this.icon,
    required this.label,
    required this.severity,
    required this.onTap,
    this.subtitle,
    this.badge,
    this.badgeText,
  });

  final HugeIconData icon;
  final String label;
  final String? subtitle;
  final PendingSeverity severity;
  final Widget? badge;
  final String? badgeText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final (background, foreground) = switch (severity) {
      PendingSeverity.urgent => (c.errorContainer, c.onErrorContainer),
      PendingSeverity.warning => (c.warningContainer, c.onWarningContainer),
      PendingSeverity.info => (c.infoContainer, c.onInfoContainer),
    };

    return Semantics(
      button: true,
      label: [
        label,
        if (subtitle != null) subtitle!,
        if (badgeText != null) badgeText!,
      ].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                _IconWell(
                  icon: icon,
                  background: background,
                  foreground: foreground,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: SacFontSize.titleSmall,
                          fontWeight: FontWeight.w500,
                          color: c.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: SacFontSize.bodySmall,
                            color: c.textSecondary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  badge!,
                ],
                const SizedBox(width: 4),
                HugeIcon(
                  icon: HugeIcons.strokeRoundedArrowRight01,
                  size: 20,
                  color: c.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
