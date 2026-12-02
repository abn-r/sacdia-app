import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/utils/role_utils.dart';
import '../../../../core/widgets/sac_card.dart';
import '../../../../core/widgets/section_switcher_sheet.dart';
import '../../../auth/domain/entities/authorization_snapshot.dart';
import '../../../auth/domain/utils/authorization_utils.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../club/presentation/providers/club_providers.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;

/// Card que muestra el club/sección activo y permite cambiar de contexto.
///
/// Solo se renderiza cuando el usuario tiene al menos un assignment en su
/// AuthorizationSnapshot. Si tiene un único assignment, el tap abre el sheet
/// pero sin opción de cambio (solo informativo con el checkmark activo).
class ClubContextCard extends ConsumerWidget {
  const ClubContextCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(
      authNotifierProvider.select((v) => v.value),
    );
    final authorization = user?.authorization;

    // No renderizar si no hay assignments
    final assignments = authorization?.clubAssignments ?? const [];
    final visible = visibleClubAssignments(assignments);
    if (visible.isEmpty) return const SizedBox.shrink();

    final activeGrant = authorization?.activeGrant;
    final userGender = ref.watch(
      profileNotifierProvider.select((v) => v.value?.gender),
    );
    final activeRoleName = RoleUtils.translate(
      activeGrant?.roleName,
      gender: userGender,
    );

    // Try to get the club type name from the section data
    final sectionAsync = ref.watch(currentClubSectionProvider);
    final clubTypeName = sectionAsync.currentValue?.clubTypeName ??
        tr('home.club_context.default_club_type');

    final c = context.sac;

    // Determine accent color based on membership status.
    final Color accentColor;
    if (activeGrant != null && activeGrant.isPending) {
      accentColor = AppColors.accent;
    } else if (activeGrant != null && activeGrant.isRejected) {
      accentColor = AppColors.error;
    } else if (activeGrant != null && activeGrant.isExpired) {
      accentColor = c.textTertiary;
    } else {
      accentColor = SacAccent.of(context).color;
    }

    // Con una sola sección utilizable no hay nada que elegir: la tarjeta no
    // se comporta como botón (sin ripple ni toque que no hace nada).
    final hasMultiple = selectableClubAssignments(visible).length > 1;

    return SacCard(
      onTap: hasMultiple
          ? () {
              showSectionSwitcher(
                context: context,
                ref: ref,
                assignments: visible,
                activeAssignmentId: authorization?.activeAssignmentId,
                userGender: userGender,
              );
            }
          : null,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppTheme.radiusXS),
            ),
            child: Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedUserGroup,
                color: accentColor,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        clubTypeName,
                        style: TextStyle(
                          fontSize: SacFontSize.titleMedium,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (activeGrant != null && !activeGrant.isActive) ...[
                      const SizedBox(width: 8),
                      _MembershipStatusBadge(grant: activeGrant),
                    ],
                  ],
                ),
                if (activeRoleName.isNotEmpty)
                  Text(
                    activeRoleName,
                    style: TextStyle(
                      fontSize: SacFontSize.bodyMedium,
                      color: c.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (hasMultiple)
            HugeIcon(
              icon: HugeIcons.strokeRoundedArrowUpDown,
              color: c.textTertiary,
              size: 20,
            ),
        ],
      ),
    );
  }
}

/// Small colored badge indicating the membership status of an assignment.
class _MembershipStatusBadge extends StatelessWidget {
  final AuthorizationGrant grant;

  const _MembershipStatusBadge({required this.grant});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final (String label, Color bg, Color fg) = switch (grant.status) {
      'pending' => (
          tr('home.club_context.status_pending'),
          c.warningContainer,
          c.onWarningContainer
        ),
      'rejected' => (
          tr('home.club_context.status_rejected'),
          c.errorContainer,
          c.onErrorContainer
        ),
      'expired' => (
          tr('home.club_context.status_expired'),
          c.surfaceVariant,
          c.textSecondary
        ),
      _ => ('', Colors.transparent, Colors.transparent),
    };

    if (label.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.radiusLG),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: SacFontSize.caption,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
