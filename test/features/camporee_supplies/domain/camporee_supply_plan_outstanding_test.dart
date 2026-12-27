import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/camporee_supplies/domain/entities/camporee_supply_plan.dart';

CamporeeSupplyPayment _payment(String kind, int total, String status) =>
    CamporeeSupplyPayment(
      paymentId: '$kind-$total',
      kind: kind,
      folioReference: 'INS',
      totalCentavos: total,
      status: status,
    );

CamporeeSupplyPlan _plan(List<CamporeeSupplyPayment> payments) =>
    CamporeeSupplyPlan(
      planId: 'plan',
      status: 'SUBMITTED',
      committedTotalCentavos: 0,
      netCentavos: 0,
      cutoff: '21:00',
      timezone: 'America/Mexico_City',
      lines: const [],
      payments: payments,
    );

void main() {
  test('un folio pagado ya no se debe', () {
    expect(_plan([_payment('PRINCIPAL', 2500, 'PAID')]).outstandingCentavos, 0);
  });

  test('solo cuenta lo que sigue abierto', () {
    final plan = _plan([
      _payment('PRINCIPAL', 2500, 'PAID'),
      _payment('CHARGE', 1000, 'ISSUED'),
      _payment('CHARGE', 700, 'CANCELLED'),
    ]);
    expect(plan.outstandingCentavos, 1000);
  });

  test('un reembolso abierto es dinero a favor de la sección', () {
    final plan = _plan([
      _payment('PRINCIPAL', 2500, 'PAID'),
      _payment('REFUND', 500, 'ISSUED'),
    ]);
    expect(plan.outstandingCentavos, -500);
  });
}
