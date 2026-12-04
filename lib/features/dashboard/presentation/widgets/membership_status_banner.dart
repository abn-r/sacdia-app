import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import '../home_spacing.dart';

import '../../../../core/config/route_access.dart';
import '../../../../core/config/route_names.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/widgets/sac_button.dart';
import '../../../../core/widgets/sac_dialog.dart';
import '../../../auth/domain/entities/authorization_snapshot.dart';
import '../../../auth/domain/utils/authorization_utils.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../post_registration/presentation/providers/post_registration_providers.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

/// Banner that shows the membership status of the user's active club assignment.
///
/// - **pending**: orange/amber card with clock icon and expiry date.
/// - **rejected**: red card with rejection reason and reapply button.
/// - **expired**: grey card with reapply button.
/// - **active** or null: renders nothing.
class MembershipStatusBanner extends ConsumerWidget {
  const MembershipStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authNotifierProvider).value;
    final statusGrant = membershipGrantForDisplay(user?.authorization);

    // Nothing to show if there's no grant or grant is active.
    if (statusGrant == null || statusGrant.isActive) {
      return const SizedBox.shrink();
    }

    if (statusGrant.isInactive) {
      return const _GhostBanner();
    }

    // Solicitar de nuevo, subir certificados o cancelar pasa por el
    // post-registro y por endpoints que el teléfono vinculado no tiene: ahí el
    // banner solo informa.
    final canAct =
        ref.watch(routeAccessProvider).canOpen(RouteNames.postRegistration);

    if (statusGrant.isPending) {
      return _PendingBanner(grant: statusGrant, canAct: canAct);
    }

    if (statusGrant.isRejected) {
      return _RejectedBanner(grant: statusGrant, canAct: canAct);
    }

    if (statusGrant.isExpired) {
      return _ExpiredBanner(canAct: canAct);
    }

    return const SizedBox.shrink();
  }
}

// ── Ghost (inactive) ─────────────────────────────────────────────────────────

class _GhostBanner extends StatelessWidget {
  const _GhostBanner();

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return _BannerContainer(
      backgroundColor: SacAccent.of(context).light.withValues(alpha: 0.15),
      borderColor: SacAccent.of(context).color.withValues(alpha: 0.3),
      iconBackgroundColor: SacAccent.of(context).color.withValues(alpha: 0.12),
      icon: HugeIcons.strokeRoundedUserAdd01,
      iconColor: SacAccent.of(context).color,
      title: tr('membership.not_enrolled_this_year'),
      titleColor: c.text,
    );
  }
}

// ── Pending ──────────────────────────────────────────────────────────────────

class _PendingBanner extends ConsumerWidget {
  final AuthorizationGrant grant;
  final bool canAct;

  const _PendingBanner({required this.grant, required this.canAct});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expiresAt = grant.expiresAt;
    final cancelState = ref.watch(cancelPendingMembershipRequestProvider);
    final isCancelling = cancelState.isLoading;
    String? expiryLabel;
    if (expiresAt != null) {
      final localDate = expiresAt.toLocal();
      expiryLabel = tr(
        'dashboard.banner.pending_expires',
        namedArgs: {'date': DateFormat('d MMM yyyy').format(localDate)},
      );
    }

    final c = context.sac;

    return _BannerContainer(
      backgroundColor: c.warningContainer,
      borderColor: c.warning.withValues(alpha: 0.4),
      iconBackgroundColor: c.warning.withValues(alpha: 0.2),
      icon: HugeIcons.strokeRoundedClock01,
      iconColor: c.onWarningContainer,
      title: tr('dashboard.banner.pending_title'),
      titleColor: c.onWarningContainer,
      subtitle: expiryLabel,
      subtitleColor: c.onWarningContainer.withValues(alpha: 0.8),
      action: !canAct
          ? null
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SacButton(
                  text: tr('dashboard.banner.upload_certificates'),
                  variant: SacButtonVariant.primary,
                  size: SacButtonSize.small,
                  backgroundColor: c.warning,
                  textColor: c.onWarning,
                  onPressed: () =>
                      context.push(RouteNames.certificateImportUpload),
                ),
                SacButton(
                  text: tr('dashboard.banner.cancel_request'),
                  variant: SacButtonVariant.outline,
                  size: SacButtonSize.small,
                  isLoading: isCancelling,
                  isEnabled: !isCancelling,
                  onPressed: () => cancelPendingMembershipRequest(context, ref),
                ),
              ],
            ),
    );
  }
}

// ── Rejected ─────────────────────────────────────────────────────────────────

class _RejectedBanner extends StatelessWidget {
  final AuthorizationGrant grant;
  final bool canAct;

  const _RejectedBanner({required this.grant, required this.canAct});

  @override
  Widget build(BuildContext context) {
    final reason = grant.rejectionReason;

    final c = context.sac;

    return _BannerContainer(
      backgroundColor: c.errorContainer,
      borderColor: c.error.withValues(alpha: 0.4),
      iconBackgroundColor: c.error.withValues(alpha: 0.2),
      icon: HugeIcons.strokeRoundedCancel01,
      iconColor: c.onErrorContainer,
      title: tr('dashboard.banner.rejected_title'),
      titleColor: c.onErrorContainer,
      subtitle: reason != null && reason.isNotEmpty ? reason : null,
      subtitleColor: c.onErrorContainer.withValues(alpha: 0.8),
      action: !canAct
          ? null
          : SacButton(
              text: tr('dashboard.banner.reapply'),
              variant: SacButtonVariant.primary,
              size: SacButtonSize.small,
              backgroundColor: c.error,
              textColor: c.onError,
              onPressed: () => _navigateToReapply(context),
            ),
    );
  }
}

// ── Expired ──────────────────────────────────────────────────────────────────

class _ExpiredBanner extends StatelessWidget {
  const _ExpiredBanner({required this.canAct});

  final bool canAct;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return _BannerContainer(
      backgroundColor: c.surfaceVariant,
      borderColor: c.border,
      iconBackgroundColor: c.textTertiary.withValues(alpha: 0.15),
      icon: HugeIcons.strokeRoundedClock01,
      iconColor: c.textTertiary,
      title: tr('dashboard.banner.expired_title'),
      titleColor: c.textSecondary,
      action: !canAct
          ? null
          : SacButton(
              text: tr('dashboard.banner.reapply'),
              variant: SacButtonVariant.outline,
              size: SacButtonSize.small,
              onPressed: () => _navigateToReapply(context),
            ),
    );
  }
}

// ── Shared banner container ──────────────────────────────────────────────────

class _BannerContainer extends StatelessWidget {
  final Color backgroundColor;
  final Color borderColor;
  final Color iconBackgroundColor;
  final List<List<dynamic>> icon;
  final Color iconColor;
  final String title;
  final Color titleColor;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? action;

  const _BannerContainer({
    required this.backgroundColor,
    required this.borderColor,
    required this.iconBackgroundColor,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.titleColor,
    this.subtitle,
    this.subtitleColor,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    // Keeps the home's gap below each card.
    return Padding(
      padding: const EdgeInsets.only(bottom: HomeSpacing.card),
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
          border: Border.all(color: borderColor),
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBackgroundColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusXS),
              ),
              child: Center(
                child: HugeIcon(
                  icon: icon,
                  color: iconColor,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: SacFontSize.titleSmall,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: SacFontSize.bodySmall,
                        color:
                            subtitleColor ?? titleColor.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                  if (action != null) ...[
                    const SizedBox(height: 10),
                    action!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Navigation helper ────────────────────────────────────────────────────────

void _navigateToReapply(BuildContext context) {
  context.go(RouteNames.postRegistration);
}

/// Pide confirmación, cancela la solicitud de membresía pendiente del usuario
/// en sesión y lo lleva de vuelta a la selección de club del post-registro.
///
/// La usan el banner pendiente y la pantalla «Solicitud enviada» del inicio.
Future<void> cancelPendingMembershipRequest(
  BuildContext context,
  WidgetRef ref,
) async {
  final confirmed = await SacDialog.show(
    context,
    title: tr('dashboard.banner.cancel_request_title'),
    content: tr('dashboard.banner.cancel_request_body'),
    confirmLabel: tr('dashboard.banner.cancel_request_confirm'),
    confirmIsDestructive: true,
  );

  if (confirmed != true || !context.mounted) return;

  final userId = ref.read(authNotifierProvider).value?.id;
  if (userId == null) {
    SacSnackBar.show(context, tr('errors.user_not_authenticated'));
    return;
  }

  final error = await ref
      .read(cancelPendingMembershipRequestProvider.notifier)
      .cancel(userId: userId);

  if (!context.mounted) return;

  if (error != null) {
    SacSnackBar.show(context, error);
    return;
  }

  SacSnackBar.show(context, tr('dashboard.banner.cancel_request_success'));
  context.go(RouteNames.postRegistration);
}
