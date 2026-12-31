import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

import '../../domain/entities/monthly_report.dart';

/// Fecha corta ("6 nov") con el idioma de la app.
String monthlyReportShortDate(BuildContext context, DateTime date) {
  final locale = Localizations.localeOf(context).toString();
  return DateFormat.MMMd(locale).format(date.toLocal());
}

/// Día en que el sistema genera el informe de [month]/[year]: [dueDay] del mes
/// siguiente.
DateTime monthlyReportGenerationDate(int month, int year, int dueDay) =>
    DateTime(year, month + 1, dueDay);

/// Día en que se entrega el informe. Usa el `due_date` del servidor: en el
/// mes de cierre del año es el último día del año, no el día de corte del mes
/// siguiente. Sin `due_date` cae al cálculo por [dueDay].
DateTime monthlyReportDueDate(MonthlyReport report, int dueDay) =>
    report.dueDate ??
    monthlyReportGenerationDate(report.month, report.year, dueDay);

/// El día del corte ya pasó (el propio día todavía cuenta como a tiempo).
bool monthlyReportIsOverdue(
  MonthlyReport report,
  int dueDay, {
  DateTime? now,
}) {
  final today = now ?? DateTime.now();
  final due = monthlyReportDueDate(report, dueDay);
  return DateTime(today.year, today.month, today.day)
      .isAfter(DateTime(due.year, due.month, due.day));
}

/// Nombre de una sección manual ("Actividad misionera").
String monthlyReportSectionTitle(MonthlyReportManualSection section) =>
    tr('monthly_reports.sections.${section.name}');

/// "Faltan 2 secciones".
String monthlyReportPendingSections(int count) =>
    'monthly_reports.pending_sections'.plural(count);
