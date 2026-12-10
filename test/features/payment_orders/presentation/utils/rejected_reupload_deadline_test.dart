import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/payment_orders/domain/entities/payment_order.dart';
import 'package:sacdia_app/features/payment_orders/presentation/utils/order_state_presentation.dart';

PaymentOrder _order(PaymentOrderStatus status, DateTime expiresAt) =>
    PaymentOrder(
      orderId: 'o',
      purpose: PaymentOrderPurpose.insurance,
      folioReference: 'ORD1',
      currency: 'MXN',
      unitCostCentavos: 35000,
      totalCentavos: 35000,
      status: status,
      expiresAt: expiresAt,
      createdAt: DateTime(2026, 12, 1),
      lines: const [],
    );

void main() {
  final now = DateTime(2026, 12, 10);

  test('rejected with a future expiresAt: that is the deadline', () {
    final date = DateTime(2026, 12, 20);
    expect(
      rejectedReuploadDeadline(
        _order(PaymentOrderStatus.proofRejected, date),
        now: now,
      ),
      date,
    );
  });

  test('rejected with a past expiresAt (older backend): no deadline', () {
    expect(
      rejectedReuploadDeadline(
        _order(PaymentOrderStatus.proofRejected, DateTime(2026, 12, 1)),
        now: now,
      ),
      isNull,
    );
  });

  test('other statuses never get a re-upload deadline', () {
    expect(
      rejectedReuploadDeadline(
        _order(PaymentOrderStatus.issued, DateTime(2026, 12, 20)),
        now: now,
      ),
      isNull,
    );
  });
}
