import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/auth/club_role_names.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/errors/failures.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/role_utils.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_profile_image.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/auth/domain/utils/authorization_utils.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';

import '../../domain/entities/assignable_role.dart';
import '../../domain/entities/club_member.dart';
import '../../domain/entities/join_request.dart';
import '../../domain/entities/role_candidate.dart';
import '../providers/members_providers.dart';
import '../utils/consent_access.dart';
import 'consent_verification_view.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

/// Vista de asignación de rol de club a un miembro.
/// Accesible solo para Director y Subdirector.
class RoleAssignmentView extends ConsumerStatefulWidget {
  final ClubMember member;
  final ClubContext clubContext;

  /// Solicitud de ingreso pendiente del miembro cuando es un menor con el
  /// consentimiento sin verificar. Si el backend rechaza el cargo por
  /// `MR_CONSENT_NOT_VERIFIED`, desde aquí se ofrece abrir la verificación.
  final JoinRequest? pendingConsentRequest;

  const RoleAssignmentView({
    super.key,
    required this.member,
    required this.clubContext,
    this.pendingConsentRequest,
  });

  @override
  ConsumerState<RoleAssignmentView> createState() => _RoleAssignmentViewState();
}

class _RoleAssignmentViewState extends ConsumerState<RoleAssignmentView> {
  /// Orden de visualización. También es el respaldo si falla el endpoint de
  /// roles asignables (el servidor igual valida al guardar).
  static const _displayOrder = [
    ClubRoleNames.director,
    ClubRoleNames.deputyDirector,
    ClubRoleNames.secretary,
    ClubRoleNames.treasurer,
    ClubRoleNames.secretaryTreasurer,
    ClubRoleNames.counselor,
    ClubRoleNames.member,
  ];

  /// Roles del endpoint en orden de visualización; los desconocidos al final.
  static List<AssignableRole> _sortRoles(List<AssignableRole> roles) {
    int rank(AssignableRole r) {
      final i = _displayOrder.indexOf(r.roleName);
      return i < 0 ? _displayOrder.length : i;
    }

    final sorted = List<AssignableRole>.of(roles);
    // sort de Dart no es estable: desempata por nombre.
    sorted.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : a.roleName.compareTo(b.roleName);
    });
    return sorted;
  }

  String? _blockedReason(AssignableRole role) {
    if (role.allowed) return null;
    switch (role.violationCode) {
      case clubRoleMemberRequiresGuideMajorSectionCode:
        return 'members.role_assignment.blocked_member_in_guide_major_section'
            .tr();
      case RoleCandidateBlockedReason.birthdayRequired:
        return 'members.role_assignment.blocked_birthday_required'.tr();
      case clubRoleGuideMajorRequiredCode:
      default:
        return 'members.role_assignment.blocked_guide_major_required'.tr();
    }
  }

  String? _selectedRole;
  bool _isLoading = false;

  /// Board roles held right now; shrinks as they are taken away here.
  late List<ClubRoleHeld> _held = widget.member.clubRoles;
  String? _removingId;

  /// The role the person already has: nothing to save when it is the choice.
  bool get _alreadyHasSelected => widget.member.clubRoles.isEmpty
      ? _selectedRole == widget.member.clubRole
      : _held.any((role) => role.roleName == _selectedRole);

  @override
  void initState() {
    super.initState();
    // Pre-seleccionar el rol actual si tiene
    _selectedRole = widget.member.clubRole;
  }

  Future<void> _save() async {
    if (_selectedRole == null) return;
    if (_alreadyHasSelected) {
      Navigator.pop(context, false);
      return;
    }

    setState(() => _isLoading = true);

    final failure = await ref.read(membersNotifierProvider.notifier).assignRole(
          context: widget.clubContext,
          userId: widget.member.userId,
          role: _selectedRole!,
        );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (failure == null) {
      SacSnackBar.show(
          context,
          tr('members.role_assignment.assigned_role', namedArgs: {
            'role':
                RoleUtils.translate(_selectedRole, gender: widget.member.gender)
          }),
          isSuccess: true);
      Navigator.pop(context, true);
    } else if (failure.errorCode == 'MR_CONSENT_NOT_VERIFIED') {
      _showConsentBlocked(failure);
    } else {
      SacSnackBar.show(context, _assignErrorMessage(failure), isError: true);
    }
  }

  /// Same rule as the server: nobody takes away their own role, and the
  /// director's role is not changed from the section.
  bool _canRemove(ClubRoleHeld role) {
    final user = ref.read(authNotifierProvider).value;
    return user != null &&
        user.id != widget.member.userId &&
        role.roleName != ClubRoleNames.director &&
        hasAnyPermission(user, const {'club_roles:revoke'});
  }

  Future<void> _remove(ClubRoleHeld role) async {
    final roleLabel =
        RoleUtils.translate(role.roleName, gender: widget.member.gender);
    final confirmed = await SacDialog.show(
      context,
      title: 'members.role_assignment.remove_title'
          .tr(namedArgs: {'role': roleLabel}),
      content: 'members.role_assignment.remove_message'
          .tr(namedArgs: {'name': widget.member.fullName}),
      confirmLabel: 'members.role_assignment.remove_confirm'.tr(),
      cancelLabel: 'common.cancel'.tr(),
      confirmIsDestructive: true,
    );
    if (confirmed != true || !mounted) return;

    setState(() => _removingId = role.assignmentId);
    final failure = await ref
        .read(membersNotifierProvider.notifier)
        .removeRole(role.assignmentId);
    if (!mounted) return;
    setState(() {
      _removingId = null;
      if (failure == null) {
        _held = _held.where((r) => r != role).toList();
        if (_selectedRole == role.roleName) _selectedRole = null;
      }
    });
    if (failure == null) {
      SacSnackBar.show(
        context,
        'members.role_assignment.removed_role'
            .tr(namedArgs: {'role': roleLabel}),
        isSuccess: true,
      );
    } else {
      SacSnackBar.show(
        context,
        _failureMessage(failure, 'members.role_assignment.remove_error'),
        isError: true,
      );
    }
  }

  /// El menor no tiene el consentimiento del tutor verificado (409). Se muestra
  /// el mensaje traducido y, si hay una solicitud pendiente, se ofrece abrir la
  /// verificación (nunca se verifica ni se asigna desde aquí).
  void _showConsentBlocked(Failure failure) {
    final request = widget.pendingConsentRequest;
    // Texto propio: el de errors.mr_consent_not_verified habla de «aprobar»
    // una solicitud, que aquí no aplica.
    SacSnackBar.show(
      context,
      'members.role_assignment.consent_not_verified'.tr(),
      isError: true,
      duration: request == null ? null : const Duration(seconds: 10),
      action: request == null
          ? null
          : SnackBarAction(
              label: 'members.consent.verify_action'.tr(),
              textColor: Colors.white,
              onPressed: () => _openConsentVerification(request),
            ),
    );
  }

  Future<void> _openConsentVerification(JoinRequest request) async {
    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      SacSharedAxisRoute<bool>(
        builder: (_) => ConsentVerificationView(
          request: request,
          canApprove: canApproveJoinRequests(
            ref.read(authNotifierProvider).value,
          ),
        ),
      ),
    );
  }

  /// Muestra el motivo del backend en rechazos de negocio (4xx, p. ej. cupo
  /// del cargo lleno); para el resto, el mensaje genérico.
  String _assignErrorMessage(Failure failure) =>
      _failureMessage(failure, 'members.role_assignment.assign_error');

  String _failureMessage(Failure failure, String fallbackKey) {
    if (failure.errorCode == RoleCandidateBlockedReason.birthdayRequired) {
      return 'errors.user_birthday_required'.tr();
    }
    final code = failure.code;
    final isBusinessRejection = code != null && code >= 400 && code < 500;
    if (isBusinessRejection && failure.message.trim().isNotEmpty) {
      return failure.message;
    }
    return fallbackKey.tr();
  }

  Widget _buildRoleList(BuildContext context, List<AssignableRole> roles) {
    final c = context.sac;
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: roles.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final assignable = roles[index];
        final role = assignable.roleName;
        final enabled = assignable.allowed;
        final reason = _blockedReason(assignable);
        final isSelected = role == _selectedRole;

        return Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Material(
            color: isSelected
                ? SacAccent.of(context).color.withValues(alpha: 0.08)
                : c.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusSM),
            child: SacInkWell(
              onTap:
                  enabled ? () => setState(() => _selectedRole = role) : null,
              borderRadius: BorderRadius.circular(AppTheme.radiusSM),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                  border: Border.all(
                    color: isSelected ? SacAccent.of(context).color : c.border,
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            RoleUtils.translate(role,
                                gender: widget.member.gender),
                            style: TextStyle(
                              fontSize: SacFontSize.titleMedium,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: isSelected
                                  ? SacAccent.of(context).color
                                  : c.text,
                            ),
                          ),
                          if (reason != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                reason,
                                style: TextStyle(
                                  fontSize: SacFontSize.bodySmall,
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (isSelected)
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                        color: SacAccent.of(context).color,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final rolesAsync = ref.watch(assignableRolesProvider(AssignableRolesParams(
      clubId: widget.clubContext.clubId,
      sectionId: widget.clubContext.sectionId,
      userId: widget.member.userId,
    )));

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
          title: 'members.role_assignment.title'.tr(),
          automaticallyImplyLeading: !_isLoading,
          frosted: true),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => SafeArea(
            child: Column(
              children: [
                // ── Member info ──────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: SacAccent.of(context).surface,
                        backgroundImage: widget.member.avatar != null
                            ? sacProfileImageProvider(widget.member.avatar!)
                            : null,
                        child: widget.member.avatar == null
                            ? Text(
                                widget.member.initials,
                                style: TextStyle(
                                  fontSize: SacFontSize.headlineSmall,
                                  fontWeight: FontWeight.w700,
                                  color: SacAccent.of(context).color,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.member.fullName,
                              style: TextStyle(
                                fontSize: SacFontSize.titleMedium,
                                fontWeight: FontWeight.w600,
                                color: c.text,
                              ),
                            ),
                            if (_held.isEmpty &&
                                widget.member.clubRoles.isEmpty &&
                                widget.member.clubRole != null)
                              Text(
                                tr('members.role_assignment.current_role',
                                    namedArgs: {
                                      'role': RoleUtils.translate(
                                          widget.member.clubRole,
                                          gender: widget.member.gender)
                                    }),
                                style: TextStyle(
                                  fontSize: SacFontSize.bodyMedium,
                                  color: c.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Container(height: 1, color: c.divider),

                if (_held.isNotEmpty) ...[
                  _HeldRoles(
                    roles: _held,
                    gender: widget.member.gender,
                    removingId: _removingId,
                    canRemove: _canRemove,
                    onRemove: _isLoading ? null : _remove,
                  ),
                  Container(height: 1, color: c.divider),
                ],

                // ── Role list ────────────────────────────────────────────
                Expanded(
                  child: rolesAsync.when(
                    loading: () => const Center(child: SacLoading()),
                    // Si el endpoint falla, se muestra la lista previa y el
                    // servidor aplica la regla al guardar.
                    error: (_, __) => _buildRoleList(context, [
                      for (final name in _displayOrder)
                        AssignableRole(
                          roleId: '',
                          roleName: name,
                          allowed: true,
                        ),
                    ]),
                    data: (result) => _buildRoleList(
                      context,
                      _sortRoles(result.roles),
                    ),
                  ),
                ),

                // ── Save button ──────────────────────────────────────────
                Container(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    12,
                    20,
                    12 + MediaQuery.of(context).padding.bottom,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(top: BorderSide(color: c.border)),
                  ),
                  child: SacButton.primary(
                    text: 'members.role_assignment.save_button'.tr(),
                    icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                    isLoading: _isLoading,
                    onPressed: _isLoading ||
                            _selectedRole == null ||
                            _removingId != null ||
                            _alreadyHasSelected
                        ? null
                        : _save,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The board roles the person holds now, each with its way out.
class _HeldRoles extends StatelessWidget {
  const _HeldRoles({
    required this.roles,
    required this.gender,
    required this.removingId,
    required this.canRemove,
    required this.onRemove,
  });

  final List<ClubRoleHeld> roles;
  final String? gender;
  final String? removingId;
  final bool Function(ClubRoleHeld role) canRemove;
  final ValueChanged<ClubRoleHeld>? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'members.role_assignment.current_roles_title'.tr(),
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              color: c.textSecondary,
            ),
          ),
          for (final role in roles)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      RoleUtils.translate(role.roleName, gender: gender),
                      style: TextStyle(
                        fontSize: SacFontSize.titleMedium,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                  ),
                  if (removingId == role.assignmentId)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: SacLoading(),
                      ),
                    )
                  else if (canRemove(role))
                    TextButton(
                      key: ValueKey('remove-role-${role.assignmentId}'),
                      style: TextButton.styleFrom(
                        foregroundColor: c.onErrorContainer,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: onRemove == null || removingId != null
                          ? null
                          : () => onRemove!(role),
                      child: Text(
                        'members.role_assignment.remove_action'.tr(),
                        semanticsLabel:
                            'members.role_assignment.remove_semantics'.tr(
                          namedArgs: {
                            'role': RoleUtils.translate(role.roleName,
                                gender: gender),
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
