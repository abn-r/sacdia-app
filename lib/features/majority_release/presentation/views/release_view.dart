import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/in_app_browser.dart';
import '../../../../core/widgets/sac_legal_consent.dart';
import '../../../../core/widgets/sac_loading.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../legal/presentation/views/legal_acceptance_view.dart';
import '../providers/majority_release_providers.dart';
import '../widgets/release_account_actions.dart';
import '../widgets/release_email_step.dart';
import '../widgets/release_intro.dart';

/// `/release` y `/release/frozen`: la persona que acaba de cumplir la mayoría
/// de edad pasa por la MISMA compuerta legal que cualquier adulto
/// ([LegalAcceptanceView]); solo le añade lo que no tiene equivalente adulto:
/// la introducción (plazo o pausa), el correo si falta (`needsEmail`) y las
/// salidas de cuenta (exportar, borrar, cerrar sesión).
///
/// Tras aceptar (o guardar el correo) se relee `/auth/me`: el servidor decide si
/// completó y el router la saca de aquí; la app nunca lo deduce. Quien está
/// congelado ve esta misma pantalla con el aviso de pausa (aceptar descongela,
/// sin plazo). Jamás dice que la cuenta se borrará sola (R6).
class ReleaseView extends ConsumerWidget {
  /// Inyectable para pruebas. Por defecto abre el navegador integrado.
  final OpenLegalDocument onOpenDocument;

  const ReleaseView({super.key, this.onOpenDocument = openInAppDocument});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final release = ref.watch(releaseInfoProvider);
    final action = ref.watch(releaseControllerProvider);

    final needsEmail = release?.needsEmail ?? false;
    final needsAcceptance = release?.needsAcceptance ?? true;

    Widget? before;
    if (needsEmail || action.emailAdded) {
      before = ReleaseEmailStep(needsEmail: needsEmail);
    } else if (!needsAcceptance) {
      // Completó todo: el servidor aún no lo reflejó o el router va a sacarla.
      before = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: SacLoading()),
      );
    }

    return LegalAcceptanceView(
      onOpenDocument: onOpenDocument,
      header: ReleaseIntro(release: release),
      beforeConsent: before,
      showConsent: needsAcceptance,
      accountActions: (context, isSubmitting) => ReleaseAccountActions(
        enabled: !isSubmitting && !action.addingEmail,
      ),
      onAccepted: () => ref
          .read(authNotifierProvider.notifier)
          .refreshAuthorization(minInterval: Duration.zero)
          .ignore(),
    );
  }
}
