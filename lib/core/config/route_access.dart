import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import 'device_route_policy.dart';

/// Qué puede abrir la sesión actual. Las pantallas de los adultos las usa
/// también el teléfono vinculado de un menor (una sola app); lo que cambia es
/// qué enlaces y acciones muestran. Se pregunta aquí, no con `isLinkedDevice`
/// suelto: la respuesta sale de la misma lista blanca que aplica el router
/// (`device_route_policy.dart`), así un enlace oculto y una ruta rebotada
/// nunca se desincronizan.
class RouteAccess {
  const RouteAccess({this.isLinkedDevice = false});

  final bool isLinkedDevice;

  /// ¿Puede esta sesión abrir [path] (con o sin query)? Solo el teléfono
  /// vinculado tiene límites; el resto lo decide el guard del router.
  bool canOpen(String path) => !isLinkedDevice || isAllowedForDevice(path);

  /// ¿Puede inscribirse en una clase? El teléfono no tiene `classes:write`.
  bool get canEnrollClass => !isLinkedDevice;

  @override
  bool operator ==(Object other) =>
      other is RouteAccess && other.isLinkedDevice == isLinkedDevice;

  @override
  int get hashCode => isLinkedDevice.hashCode;
}

final routeAccessProvider = Provider.autoDispose<RouteAccess>((ref) {
  final isLinkedDevice = ref.watch(
    authNotifierProvider.select((v) => v.value?.isLinkedDevice ?? false),
  );
  return RouteAccess(isLinkedDevice: isLinkedDevice);
});
