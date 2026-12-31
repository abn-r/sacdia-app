import '../config/route_names.dart';

/// Destino de un push tocado en el teléfono vinculado de un menor (FP3-52).
///
/// En ese modo se IGNORA `dependent_user_id` (no hay perfiles que confirmar) y
/// solo se abren pantallas de los adultos que el teléfono puede usar:
/// - `/class/<id>` → el detalle de esa clase (la misma pantalla de los adultos);
/// - `/activity/<id>` → el detalle de esa actividad (la misma de los adultos);
/// - cualquier otro destino (rutas de cuentas, tipos con lógica propia, datos
///   inesperados) → la bandeja de avisos (`/notifications`), la misma de los
///   adultos.
String deviceRouteForPush(Map<String, dynamic> data) {
  final route = data['route'];
  if (route is String) {
    final klass = RegExp(r'^/class/(\d+)$').firstMatch(route);
    if (klass != null) {
      return RouteNames.classDetailPath(klass.group(1)!);
    }
    final activity = RegExp(r'^/activity/(\d+)$').firstMatch(route);
    if (activity != null) {
      return RouteNames.activityDetailPath(int.parse(activity.group(1)!));
    }
  }
  return RouteNames.notificationsInbox;
}
