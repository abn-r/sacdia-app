import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/features/notifications/domain/notification_action.dart';

void main() {
  test('monthly report reminders open the Reportes screen', () {
    final action = notificationActionFor('monthly_reports:reminder');

    expect(action, isNotNull);
    expect(action!.route, RouteNames.homeReports);
    expect(action.labelKey, 'notifications.inbox.detail_open_reports');
  });

  test('the review of an honor opens the honors screen', () {
    for (final source in [
      'validation:honor_approved',
      'validation:honor_rejected',
    ]) {
      final action = notificationActionFor(source);
      expect(action?.route, RouteNames.homeHonors);
      expect(action?.labelKey, 'notifications.inbox.detail_open_honors');
    }
    // Aviso a quien revisa: no es de su propia especialidad.
    expect(notificationActionFor('validation:honor_submitted'), isNull);
  });

  test('notices about a minor open Mi familia for the guardian', () {
    final action = notificationActionFor('family:consent_returned');
    expect(action?.route, RouteNames.family);
    expect(action?.labelKey, 'notifications.inbox.detail_open_family');
    // Aviso al propio adolescente: Mi familia no es suya.
    expect(notificationActionFor('family:guardian_linked'), isNull);
  });

  test('the answer to a transfer opens «Cambiar de club»', () {
    for (final source in [
      'requests:transfer_approved',
      'requests:transfer_rejected',
    ]) {
      final action = notificationActionFor(source);
      expect(action?.route, RouteNames.transferRequests);
      expect(action?.labelKey, 'notifications.inbox.detail_open_transfer');
    }
    // Aviso al director: no es su propio traslado, abre Miembros.
    expect(notificationActionFor('requests:transfer_created'), isNull);
  });

  test('sources without a destination have no action', () {
    expect(notificationActionFor('admin:manual_send'), isNull);
    expect(notificationActionFor(null), isNull);
  });
}
