import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sacdia_app/core/widgets/sac_notice.dart';
import 'package:sacdia_app/features/auth/domain/entities/club_membership_outcome.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';

/// Aviso del paso 3 cuando la última solicitud de ingreso terminó rechazada o
/// vencida (R5-04): dice a qué club, el motivo de la directiva si lo dio, y
/// que puede elegir un club para volver a solicitar. Sin solicitud así no
/// pinta nada.
class MembershipOutcomeNotice extends ConsumerWidget {
  const MembershipOutcomeNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outcome =
        ref.watch(authNotifierProvider).value?.lastClubMembershipOutcome;
    if (outcome == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SacNotice(
        tone: SacNoticeTone.warning,
        text: membershipOutcomeText(outcome),
      ),
    );
  }
}

/// Texto del aviso; separado para poder probarlo sin montar la vista.
String membershipOutcomeText(ClubMembershipOutcome outcome) {
  final club = _clubLabel(outcome);
  final base = switch (outcome.status) {
    ClubMembershipOutcomeStatus.rejected => club == null
        ? 'post_registration.club_selection.outcome.rejected_generic'.tr()
        : 'post_registration.club_selection.outcome.rejected'
            .tr(namedArgs: {'club': club}),
    ClubMembershipOutcomeStatus.expired => club == null
        ? 'post_registration.club_selection.outcome.expired_generic'.tr()
        : 'post_registration.club_selection.outcome.expired'
            .tr(namedArgs: {'club': club}),
  };
  final reason = outcome.reason;
  if (reason == null) return base;
  final reasonLine = 'post_registration.club_selection.outcome.reason'
      .tr(namedArgs: {'reason': reason});
  return '$base\n$reasonLine';
}

String? _clubLabel(ClubMembershipOutcome outcome) {
  final name = outcome.clubName;
  if (name == null) return null;
  final type = outcome.clubTypeName;
  return type == null ? name : '$name ($type)';
}
