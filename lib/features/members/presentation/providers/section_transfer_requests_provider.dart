import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/extensions.dart';
import '../../../auth/domain/utils/authorization_utils.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../supervision/domain/entities/supervision_request.dart';
import '../../../supervision/presentation/providers/supervision_requests_providers.dart';
import 'members_providers.dart';

const _pendingTransfers =
    SupervisionRequestsQuery(status: SupervisionRequestStatus.pending);

/// People asking to move INTO the active section, for whoever decides them
/// there (`requests:review`). The server lists every section in the actor's
/// scope, origin included; the origin club only loses the member, it does not
/// decide. Empty without the permission, and nothing is requested then.
final sectionTransferRequestsProvider =
    Provider.autoDispose<List<SupervisionRequest>>((ref) {
  final user = ref.watch(authNotifierProvider).currentValue;
  if (!hasAnyPermission(user, const {'requests:review'})) return const [];
  final sectionId = ref.watch(clubContextProvider).currentValue?.sectionId;
  if (sectionId == null) return const [];
  final pending = ref.watch(supervisionRequestsProvider(_pendingTransfers));
  return [
    for (final request in pending.value ?? const <SupervisionRequest>[])
      if (request.toSectionId == sectionId) request,
  ];
});
