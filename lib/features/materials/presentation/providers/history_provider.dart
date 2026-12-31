import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/authorization/access_subject.dart';
import '../../../../core/authorization/screen_catalog.dart';
import '../../../auth/domain/utils/authorization_utils.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/material_status.dart';
import '../../domain/entities/order.dart';
import '../../domain/usecases/get_order_history.dart';
import 'materials_providers.dart';

/// La tesorería de la sección paga también los pedidos que hizo otra persona
/// (lo decide el servidor).
final materialsPaysSectionProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(
    authNotifierProvider.select(
      (v) => hasCapability(v.value, 'materials.pay_section_orders'),
    ),
  ),
);

/// Puede hacer pedidos: abre el catálogo y el carrito.
final materialsCanOrderProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(
    authNotifierProvider.select(
      (v) => canViewScreen(subjectFromUser(v.value), 'app-materials-new'),
    ),
  ),
);

/// Usuario de la sesión: decide qué pedidos son suyos.
final materialsUserIdProvider = Provider.autoDispose<String?>(
  (ref) => ref.watch(authNotifierProvider.select((v) => v.value?.id)),
);

/// Pedidos que el usuario puede ver: los suyos y los de la sección de su
/// asignación activa cuando es de la directiva (lo decide el servidor).
///
/// Carga la primera página (100 registros, el máximo del servidor). autoDispose para limpiar al salir.
/// Usar [ref.invalidateSelf()] para hacer pull-to-refresh.
///
/// El listado no trae los comprobantes. Para las órdenes aprobadas (las únicas
/// donde el comprobante decide si falta pagar, si se revisa o si lo rechazaron)
/// se piden aparte, en paralelo; si alguna petición falla la orden queda sin
/// comprobantes y se trata como "falta pagar".
final historyProvider = FutureProvider.autoDispose<List<Order>>((ref) async {
  final useCase = ref.read(getOrderHistoryUseCaseProvider);
  final result = await useCase(
    const GetOrderHistoryParams(page: 1, pageSize: 100),
  );
  final orders = result.fold(
    (failure) => throw failure,
    (list) => list,
  );

  final repo = ref.read(materialsRepositoryProvider);
  return Future.wait(
    orders.map((order) async {
      if (order.status != MaterialStatus.aprobada ||
          order.receipts.isNotEmpty) {
        return order;
      }
      try {
        final result = await repo.listReceipts(order.routeKey);
        final withReceipts =
            result.fold((_) => order, (list) => order.copyWith(receipts: list));
        return withReceipts;
      } catch (_) {
        return order;
      }
    }),
  );
});
