import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/sac_sheet.dart';
import '../widgets/change_password_sheet.dart';

/// Opens the change-password bottom sheet ([ChangePasswordSheet]).
///
/// On success the notifier signs out on purpose (the server revoked every
/// session) and the login shows «Tu contraseña cambió. Inicia sesión de
/// nuevo.», so no success snackbar is shown here.
///
/// Lo usan Seguridad (Ajustes) y la pantalla del adolescente sin tutor
/// verificado (que puede cambiar su contraseña: `self:password`). The sheet
/// reads its own `ref`; [ref] is kept so existing callers do not change.
Future<void> runChangePasswordFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  await showSacSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const ChangePasswordSheet(),
  );
}
