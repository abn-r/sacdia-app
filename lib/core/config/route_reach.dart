import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import 'coordinator_route_access.dart';
import 'route_access.dart';

/// Whether this account gets to [path] instead of being sent back home: the
/// linked phone and the accounts without a club only open their own routes.
/// A button that leads there is hidden when it is false.
final canReachRouteProvider =
    Provider.autoDispose.family<bool, String>((ref, path) {
  final user = ref.watch(authNotifierProvider.select((v) => v.value));
  return ref.watch(routeAccessProvider).canOpen(path) &&
      clubLessRouteRedirect(user, path) == null;
});
