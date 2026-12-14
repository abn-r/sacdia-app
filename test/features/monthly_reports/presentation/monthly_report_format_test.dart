import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/monthly_reports/domain/entities/monthly_report.dart';
import 'package:sacdia_app/features/monthly_reports/presentation/utils/monthly_report_format.dart';

MonthlyReport _report(
        {required int month, required int year, DateTime? dueDate}) =>
    MonthlyReport(
      id: 'report-1',
      enrollmentId: 'enrollment-1',
      month: month,
      year: year,
      status: 'draft',
      dueDate: dueDate,
    );

void main() {
  group('monthlyReportDueDate', () {
    test('without due_date it is the cut day of the following month', () {
      final due = monthlyReportDueDate(_report(month: 11, year: 2026), 5);
      expect(due, DateTime(2026, 12, 5));
    });

    test('the cut day rolls the year after December', () {
      final due = monthlyReportDueDate(_report(month: 12, year: 2026), 5);
      expect(due, DateTime(2027, 1, 5));
    });

    test('with due_date in a regular month it keeps the server day', () {
      final due = monthlyReportDueDate(
        _report(month: 11, year: 2026, dueDate: DateTime(2026, 12, 5)),
        10,
      );
      expect(due, DateTime(2026, 12, 5));
    });

    test('closing month with E = 31 dec is due on E, not on the cut day', () {
      final due = monthlyReportDueDate(
        _report(month: 12, year: 2026, dueDate: DateTime(2026, 12, 31)),
        5,
      );
      expect(due, DateTime(2026, 12, 31));
    });

    test('closing month with E = 30 sep is due on E', () {
      final due = monthlyReportDueDate(
        _report(month: 9, year: 2026, dueDate: DateTime(2026, 9, 30)),
        5,
      );
      expect(due, DateTime(2026, 9, 30));
    });
  });
}
