import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/notifications/insurance_reminder_push_route.dart';
import 'package:sacdia_app/features/auth/domain/entities/principal_info.dart';
import 'package:sacdia_app/features/auth/domain/entities/user_entity.dart';

const _adult =
    UserEntity(id: 'u-1', email: 'a@b.c', postRegisterComplete: true);

const _teen = UserEntity(
  id: 'u-2',
  email: 't@b.c',
  principal: PrincipalInfo(
    kind: PrincipalKind.supervisedUser,
    supervision: SupervisionInfo(status: SupervisionStatus.active),
  ),
);

void main() {
  group('insurance_deadline_reminder routing', () {
    test('reconoce el type del push y el source de la bandeja', () {
      expect(
        isInsuranceDeadlineReminderPushType('insurance_deadline_reminder'),
        isTrue,
      );
      expect(
        isInsuranceDeadlineReminderPushType(' insurance_deadline_reminder '),
        isTrue,
      );
      expect(
        isInsuranceDeadlineReminderPushType('insurance_deadline_summary'),
        isFalse,
      );
      expect(isInsuranceDeadlineReminderPushType('finances_reminder'), isFalse);
      expect(isInsuranceDeadlineReminderPushType(null), isFalse);
    });

    test('el source acepta los cuatro momentos, sin importar caja ni espacios',
        () {
      for (final moment in ['d30', 'd7', 'd0', 'after']) {
        expect(
          isInsuranceDeadlineReminderSource(
            '$insuranceDeadlineReminderSourcePrefix:$moment',
          ),
          isTrue,
          reason: moment,
        );
      }
      expect(
        isInsuranceDeadlineReminderSource(' Insurance:Deadline_Reminder:D30 '),
        isTrue,
      );
    });

    test('el source rechaza momentos desconocidos y otras fuentes', () {
      expect(
        isInsuranceDeadlineReminderSource('insurance:deadline_reminder'),
        isFalse,
      );
      expect(
        isInsuranceDeadlineReminderSource('insurance:deadline_reminder:d15'),
        isFalse,
      );
      expect(
        isInsuranceDeadlineReminderSource('insurance:deadline_summary'),
        isFalse,
      );
      expect(isInsuranceDeadlineReminderSource('finances:reminder'), isFalse);
      expect(isInsuranceDeadlineReminderSource(null), isFalse);
    });

    test('un adulto fuera de perfil de menor llega a Seguros', () {
      expect(
        insuranceReminderRouteFor(_adult, acting: false),
        RouteNames.homeInsurance,
      );
    });

    test('actuando por un menor no hay destino', () {
      expect(insuranceReminderRouteFor(_adult, acting: true), isNull);
    });

    test('sin sesión o con cuenta limitada no hay destino', () {
      expect(insuranceReminderRouteFor(null, acting: false), isNull);
      expect(insuranceReminderRouteFor(_teen, acting: false), isNull);
    });
  });
}
