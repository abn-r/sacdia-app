import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/authorization/access_subject.dart';
import 'package:sacdia_app/core/authorization/screen_catalog.dart';
import 'package:sacdia_app/core/consent/consent_error_messages.dart';
import 'package:sacdia_app/core/errors/forbidden.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/utils/review_reason.dart';
import 'package:sacdia_app/features/supervision/domain/entities/supervision_request.dart';
import 'package:sacdia_app/features/supervision/presentation/providers/supervision_requests_providers.dart';
import 'package:sacdia_app/features/supervision/presentation/widgets/supervision_decision_sheet.dart';
import 'package:sacdia_app/features/supervision/presentation/widgets/supervision_request_sheet.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_list_row.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_member_avatar.dart';
import 'package:sacdia_app/core/widgets/fixed_input_icon_slot.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_empty_state.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/auth/domain/utils/authorization_utils.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';

import '../../domain/entities/club_member.dart';
import '../../domain/entities/join_request.dart';
import '../providers/members_providers.dart';
import '../providers/section_transfer_requests_provider.dart';
import '../utils/join_request_groups.dart';
import '../utils/join_request_labels.dart';
import '../widgets/declared_age_confirm_dialog.dart';
import '../widgets/join_request_detail_sheet.dart';
import '../widgets/join_request_group.dart';
import '../widgets/join_request_row.dart';
import '../widgets/member_card.dart';
import '../widgets/member_class_group_header.dart';
import '../widgets/members_filter_bar.dart';
import '../widgets/members_list_skeleton.dart';
import '../widgets/members_mode_switcher.dart';
import '../utils/consent_access.dart';
import '../utils/create_minor_access.dart';
import '../utils/role_candidates_access.dart';
import '../widgets/role_candidates_sheet.dart';
import 'annual_continuations_view.dart';
import 'create_minor_view.dart';
import 'consent_verification_view.dart';
import 'member_profile_view.dart';
import 'role_assignment_view.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;

/// The mode the members screen shows. Without `club_members:approve` only
/// the member list (mode 0) exists; a verify-only reviewer (`consent:verify`)
/// also gets the requests (mode 1) but never the not-enrolled list (mode 2).
int effectiveMembersMode(
  int mode, {
  required bool canApprove,
  bool canVerify = false,
}) {
  if (canApprove) return mode;
  if (canVerify) return mode == 1 ? 1 : 0;
  return 0;
}

/// Vista principal de Miembros.
/// Modos: miembros, solicitudes, y no inscritos si hay `club_members:approve`.
class MembersView extends ConsumerStatefulWidget {
  /// Modo con el que abre (0 miembros, 1 solicitudes). Si el usuario no tiene
  /// acceso al modo, [effectiveMembersMode] lo devuelve a la lista.
  final int initialMode;

  const MembersView({super.key, this.initialMode = 0});

  @override
  ConsumerState<MembersView> createState() => _MembersViewState();
}

class _MembersViewState extends ConsumerState<MembersView> {
  late int _mode = widget.initialMode;

  /// Determina si el usuario actual puede asignar/revocar roles de club.
  bool _canManageClubRoles(WidgetRef ref) {
    final authState = ref.read(authNotifierProvider);
    final user = authState.value;
    if (user == null) return false;
    return hasAnyPermission(user, const {
      'club_roles:assign',
      'club_roles:revoke',
    });
  }

  /// Qué puede hacer el usuario con las solicitudes de ingreso: aprobar (y las
  /// continuaciones anuales), solo verificar fichas (`consent:verify`) o nada.
  JoinRequestsAccess _requestsAccess(WidgetRef ref) =>
      joinRequestsAccess(ref.read(authNotifierProvider).value);

  /// Abre el alta de un menor; al volver la lista ya se refrescó (la vista
  /// invalida `membersNotifierProvider` al crear).
  Future<void> _openCreateMinor(BuildContext context, int sectionId) {
    return Navigator.push<void>(
      context,
      SacSharedAxisRoute<void>(
        builder: (_) => CreateMinorView(clubSectionId: sectionId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final hPad = Responsive.horizontalPadding(context);
    final pendingCount = ref.watch(pendingRequestsCountProvider) +
        ref.watch(sectionTransferRequestsProvider).length;
    final isDirector = _canManageClubRoles(ref);
    final access = _requestsAccess(ref);
    final canApproveRequests = access == JoinRequestsAccess.approve;
    // Annual continuations follow the catalog gate (capability AND permission):
    // union/division roles hold club_members:approve but the API answers 403.
    final canContinue = canApproveRequests &&
        canViewScreen(
          subjectFromUser(ref.read(authNotifierProvider).value),
          'annual_continuations',
        );
    final verifyOnly = access == JoinRequestsAccess.verifyOnly;
    final canRequests = access != JoinRequestsAccess.none;
    // Continuations need club_members:approve and the requests need that or
    // consent:verify; without them the API answers 403 and only the member
    // list is left.
    final mode = effectiveMembersMode(
      _mode,
      canApprove: canContinue,
      // Approvers without the continuations gate keep the requests tab only.
      canVerify: verifyOnly || (canApproveRequests && !canContinue),
    );
    if (_mode != mode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _mode != mode) setState(() => _mode = mode);
      });
    }
    final continuationsAsync =
        canContinue ? ref.watch(annualContinuationsNotifierProvider) : null;
    final pendingContinuations = continuationsAsync?.value?.items.length ?? 0;
    final clubCtxAsync = ref.watch(clubContextProvider);
    final membersAsync = ref.watch(membersNotifierProvider);
    // 403 al listar miembros: el rol cambió en el servidor. Se pide una sola vez
    // por fallo (transición a error) que la autorización se refresque para que
    // pestañas y acciones se actualicen.
    ref.listen(membersNotifierProvider, (previous, next) {
      if (next is AsyncError && previous is! AsyncError) {
        if (isForbiddenFailure(next.error as Object)) {
          ref
              .read(authNotifierProvider.notifier)
              .refreshAuthorization(minInterval: Duration.zero);
        }
      }
    });
    // "Registrar un menor": permiso `dependents:create` Y bandera del servidor.
    final registerSectionId =
        canRegisterMinor(ref.watch(authNotifierProvider).value)
            ? clubCtxAsync.currentValue?.sectionId
            : null;
    // «Agregar directivo»: capacidad de asignar cargos de sección y sección
    // de Aventureros o Conquistadores (no Guías Mayores).
    final canAddBoard = canAddBoardMember(
      ref.watch(authNotifierProvider).value,
      clubCtxAsync.currentValue,
    );
    final onContinuations = canContinue && mode == 2;
    final fadeDuration = SacMotion.reducedFade;
    final refreshing = onContinuations
        ? (continuationsAsync?.isLoading ?? false)
        : membersAsync.isLoading;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
          title: 'members.view.title'.tr(),
          onBack: () => Navigator.of(context).maybePop(),
          actions: [
            if (registerSectionId != null)
              SacPressable(
                listenOnly: true,
                child: IconButton(
                  enableFeedback: false,
                  tooltip: 'members.create_minor.entry'.tr(),
                  onPressed: () => _openCreateMinor(context, registerSectionId),
                  icon: HugeIcon(
                    icon: HugeIcons.strokeRoundedUserAdd01,
                    color: c.textTertiary,
                    size: 18,
                  ),
                ),
              ),
            SacPressable(
              listenOnly: true,
              child: IconButton(
                enableFeedback: false,
                onPressed: refreshing
                    ? null
                    : () {
                        if (onContinuations) {
                          ref.invalidate(annualContinuationsNotifierProvider);
                        } else {
                          ref.invalidate(supervisionRequestsProvider);
                          ref.read(membersNotifierProvider.notifier).refresh();
                        }
                      },
                tooltip: 'common.refresh'.tr(),
                icon: refreshing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: SacLoadingSmall(color: c.textTertiary),
                      )
                    : HugeIcon(
                        icon: HugeIcons.strokeRoundedRefresh,
                        color: c.textTertiary,
                        size: 18,
                      ),
              ),
            ),
          ],
          frosted: true),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => SafeArea(
            child: Column(
              children: [
                if (canRequests)
                  Padding(
                    padding:
                        EdgeInsets.symmetric(horizontal: hPad, vertical: 8),
                    child: MembersModeSwitcher(
                      index: mode,
                      onChanged: (next) => setState(() => _mode = next),
                      showContinuations: canContinue,
                      pendingRequests: pendingCount,
                      pendingContinuations: pendingContinuations,
                    ),
                  ),
                Expanded(
                  child: clubCtxAsync.when(
                    data: (ctx) {
                      if (ctx == null) {
                        return _NoClubState();
                      }
                      final pages = <Widget>[
                        _MembersTab(
                          clubContext: ctx,
                          isDirector: isDirector,
                          canAddBoard: canAddBoard,
                          membersAsync: membersAsync,
                        ),
                        if (canRequests)
                          _JoinRequestsTab(
                            clubContext: ctx,
                            canApprove: canApproveRequests,
                            membersAsync: membersAsync,
                            verifyOnly: verifyOnly,
                          ),
                        if (canContinue) const AnnualContinuationsBody(),
                      ];
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          for (var i = 0; i < pages.length; i++)
                            IgnorePointer(
                              ignoring: mode != i,
                              child: AnimatedOpacity(
                                opacity: mode == i ? 1 : 0,
                                duration: fadeDuration,
                                curve: SacMotion.easeOut,
                                child: pages[i],
                              ),
                            ),
                        ],
                      );
                    },
                    loading: () => const Center(child: SacLoading()),
                    error: (error, _) => SacErrorState(
                      title: 'members.view.club_context_error'.tr(),
                      message: userErrorMessage(error),
                      onRetry: () => ref.invalidate(clubContextProvider),
                    ),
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

// ── Members Tab ───────────────────────────────────────────────────────────────

class _MembersTab extends ConsumerWidget {
  final ClubContext clubContext;
  final bool isDirector;

  /// Muestra «Agregar directivo» (ver [canAddBoardMember]).
  final bool canAddBoard;
  final AsyncValue<MembersData> membersAsync;

  const _MembersTab({
    required this.clubContext,
    required this.isDirector,
    required this.canAddBoard,
    required this.membersAsync,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membersByClass = ref.watch(membersByClassProvider);
    final hasActiveFilters = ref.watch(memberFiltersProvider).hasActiveFilters;
    final hPad = Responsive.horizontalPadding(context);
    final c = context.sac;

    return Column(
      children: [
        ColoredBox(
          color: c.background,
          child: Padding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
            child: const MembersFilterBar(),
          ),
        ),
        if (canAddBoard)
          ColoredBox(
            color: c.background,
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SacButton(
                  text: 'members.role_candidates.entry'.tr(),
                  icon: HugeIcons.strokeRoundedUserAdd01,
                  variant: SacButtonVariant.outline,
                  size: SacButtonSize.small,
                  onPressed: () => showRoleCandidatesSheet(
                    context,
                    clubContext: clubContext,
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: ClipRect(
            child: membersAsync.when(
              loading: () => const MembersListSkeleton(),
              error: (error, _) => isForbiddenFailure(error)
                  ? const ForbiddenView()
                  : SacErrorState(
                      title: 'members.view.load_error'.tr(),
                      message: userErrorMessage(error),
                      onRetry: () =>
                          ref.read(membersNotifierProvider.notifier).refresh(),
                    ),
              data: (_) => membersByClass.isEmpty
                  ? RefreshIndicator(
                      color: SacAccent.of(context).color,
                      onRefresh: () =>
                          ref.read(membersNotifierProvider.notifier).refresh(),
                      child: hasActiveFilters
                          ? SacEmptyState(
                              scrollable: true,
                              icon: HugeIcons.strokeRoundedSearch01,
                              title: 'members.view.no_results_title'.tr(),
                              body: 'members.view.no_results_subtitle'.tr(),
                              actionLabel: 'members.view.clear_filters'.tr(),
                              actionIcon: HugeIcons.strokeRoundedFilterRemove,
                              actionVariant: SacButtonVariant.outline,
                              onAction: () => ref
                                  .read(memberFiltersProvider.notifier)
                                  .state = const MemberFilters(),
                            )
                          : SacEmptyState(
                              scrollable: true,
                              icon: HugeIcons.strokeRoundedUserGroup,
                              title: 'members.view.no_members_title'.tr(),
                              body: 'members.view.no_members_subtitle'.tr(),
                            ),
                    )
                  : RefreshIndicator(
                      color: SacAccent.of(context).color,
                      onRefresh: () =>
                          ref.read(membersNotifierProvider.notifier).refresh(),
                      child: _buildMembersList(
                        context,
                        ref,
                        membersByClass,
                        hPad,
                        isDirector,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  /// Flatten grouped members into a virtualized ListView.builder.
  /// Each group produces: header → spacing → N member cards → spacing.
  Widget _buildMembersList(
    BuildContext context,
    WidgetRef ref,
    Map<String, List<ClubMember>> membersByClass,
    double hPad,
    bool isDirector,
  ) {
    // Flatten into indexed items: (header | member | spacing)
    final entries = membersByClass.entries.toList();
    // Pre-compute flat item count: per group = 1 header + 1 spacing + N members + 1 trailing spacing
    int totalItems = 0;
    for (final entry in entries) {
      totalItems +=
          2 + entry.value.length; // header + post-header spacing + members
      totalItems += 1; // trailing spacing
    }

    // Map flat index → (groupIndex, localIndex within group)
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 24),
      itemCount: totalItems,
      itemBuilder: (context, flatIndex) {
        int cursor = 0;
        for (final entry in entries) {
          // Header
          if (flatIndex == cursor) {
            return MemberClassGroupHeader(
              label: entry.key,
              count: entry.value.length,
            );
          }
          cursor++;

          // Post-header spacing
          if (flatIndex == cursor) {
            return const SizedBox(height: 6);
          }
          cursor++;

          // Member cards
          final membersInGroup = entry.value.length;
          if (flatIndex < cursor + membersInGroup) {
            final memberIndex = flatIndex - cursor;
            final member = entry.value[memberIndex];
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: MemberCard(
                member: member,
                onTap: () => _openMemberProfile(context, member),
                onAssignRole: isDirector
                    ? () => _openRoleAssignment(context, ref, member)
                    : null,
              ),
            );
          }
          cursor += membersInGroup;

          // Trailing spacing
          if (flatIndex == cursor) {
            return const SizedBox(height: 6);
          }
          cursor++;
        }
        return const SizedBox.shrink();
      },
    );
  }

  void _openMemberProfile(BuildContext context, ClubMember member) {
    Navigator.push(
      context,
      SacSharedAxisRoute(
        builder: (_) => MemberProfileView(member: member),
      ),
    );
  }

  Future<void> _openRoleAssignment(
    BuildContext context,
    WidgetRef ref,
    ClubMember member,
  ) async {
    // Un menor con solicitud pendiente y consentimiento sin verificar: si el
    // backend rechaza el cargo (409 MR_CONSENT_NOT_VERIFIED) la vista ofrece
    // abrir la verificación de esa solicitud.
    final requests = ref.read(membersNotifierProvider).value?.joinRequests ??
        const <JoinRequest>[];
    final pendingConsent = requests
        .where((r) => r.userId == member.userId && r.consentPending)
        .firstOrNull;

    // Result is ignored here — MembersNotifier.assignRole calls invalidateSelf()
    // internally so the list auto-refreshes via the AsyncNotifier build().
    await Navigator.push<bool>(
      context,
      SacSharedAxisRoute(
        builder: (_) => RoleAssignmentView(
          member: member,
          clubContext: clubContext,
          pendingConsentRequest: pendingConsent,
        ),
      ),
    );
    // Desde aquí se puede verificar la ficha de un menor: la lista se
    // refresca al volver (ver _openConsentVerification).
    if (context.mounted) ref.invalidate(membersNotifierProvider);
  }
}

// ── Join Requests Tab ─────────────────────────────────────────────────────────

class _JoinRequestsTab extends ConsumerStatefulWidget {
  final ClubContext clubContext;

  /// `club_members:approve`: approving and rejecting is a member permission,
  /// not a role-management one (a deputy director holds it too).
  final bool canApprove;
  final AsyncValue<MembersData> membersAsync;

  /// Solo `consent:verify`: el servidor entrega solo los menores con la ficha
  /// por verificar y aquí no se aprueba ni se rechaza nada.
  final bool verifyOnly;

  const _JoinRequestsTab({
    required this.clubContext,
    required this.canApprove,
    required this.membersAsync,
    this.verifyOnly = false,
  });

  @override
  ConsumerState<_JoinRequestsTab> createState() => _JoinRequestsTabState();
}

class _JoinRequestsTabState extends ConsumerState<_JoinRequestsTab> {
  /// IDs de solicitudes que están siendo procesadas (approve o reject en vuelo)
  final Set<String> _processingIds = {};

  /// El texto vacío debe reflejar el filtro activo: "pendientes" solo aplica
  /// cuando se filtra por pendientes.
  String _emptySubtitleKey(JoinRequestFilters filters) {
    if (filters.searchQuery.isNotEmpty) {
      return 'members.view.no_requests_filtered_subtitle';
    }
    return switch (filters.statusFilter) {
      null => 'members.view.no_requests_any_subtitle',
      JoinRequestStatus.pending => 'members.view.no_requests_subtitle',
      _ => 'members.view.no_requests_filtered_subtitle',
    };
  }

  @override
  Widget build(BuildContext context) {
    final filteredRequests = ref.watch(filteredJoinRequestsProvider);
    final filters = ref.watch(joinRequestFiltersProvider);
    final transfers = _visibleTransfers(filters);
    final hPad = Responsive.horizontalPadding(context);
    final c = context.sac;

    return Column(
      children: [
        if (widget.verifyOnly)
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
            child: Text(
              'members.view.verify_only_hint'.tr(),
              style: TextStyle(
                  fontSize: SacFontSize.bodySmall, color: c.textSecondary),
            ),
          ),
        ColoredBox(
          color: c.background,
          child: Padding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
            child: _JoinRequestSearchBar(
              filters: filters,
              onFiltersChanged: (updated) {
                ref.read(joinRequestFiltersProvider.notifier).state = updated;
              },
            ),
          ),
        ),
        Expanded(
          child: ClipRect(
            child: widget.membersAsync.when(
              loading: () => const Center(child: SacLoading()),
              error: (error, _) => isForbiddenFailure(error)
                  ? const ForbiddenView()
                  : SacErrorState(
                      title: 'members.view.load_error'.tr(),
                      message: userErrorMessage(error),
                      onRetry: () =>
                          ref.read(membersNotifierProvider.notifier).refresh(),
                    ),
              data: (data) => widget.verifyOnly && data.requestsScopeDenied
                  ? SacEmptyState(
                      icon: HugeIcons.strokeRoundedLockKey,
                      title: 'members.view.verify_scope_title'.tr(),
                      body: 'members.view.verify_scope_subtitle'.tr(),
                    )
                  : filteredRequests.isEmpty && transfers.isEmpty
                      ? SacEmptyState(
                          icon: widget.verifyOnly
                              ? HugeIcons.strokeRoundedFileVerified
                              : HugeIcons.strokeRoundedUserAdd01,
                          title: widget.verifyOnly
                              ? 'members.view.verify_empty_title'.tr()
                              : 'members.view.no_requests_title'.tr(),
                          body: widget.verifyOnly && filters.searchQuery.isEmpty
                              ? 'members.view.verify_empty_subtitle'.tr()
                              : _emptySubtitleKey(filters).tr(),
                        )
                      : RefreshIndicator(
                          color: SacAccent.of(context).color,
                          onRefresh: () {
                            ref.invalidate(supervisionRequestsProvider);
                            return ref
                                .read(membersNotifierProvider.notifier)
                                .refresh();
                          },
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 24),
                            children: [
                              if (transfers.isNotEmpty)
                                _buildTransfers(context, transfers),
                              if (transfers.isNotEmpty &&
                                  filteredRequests.isNotEmpty)
                                const SizedBox(height: 20),
                              ..._buildGroups(context, filteredRequests),
                            ],
                          ),
                        ),
            ),
          ),
        ),
      ],
    );
  }

  /// Pending transfers into this section, under the same filters.
  List<SupervisionRequest> _visibleTransfers(JoinRequestFilters filters) {
    final transfers = ref.watch(sectionTransferRequestsProvider);
    final status = filters.statusFilter;
    if (status != null && status != JoinRequestStatus.pending) return const [];
    final query = filters.searchQuery.trim().toLowerCase();
    if (query.isEmpty) return transfers;
    return [
      for (final transfer in transfers)
        if (transfer.personName.toLowerCase().contains(query)) transfer,
    ];
  }

  Widget _buildTransfers(
    BuildContext context,
    List<SupervisionRequest> transfers,
  ) {
    return JoinRequestGroupSection(
      title: 'members.requests.group_transfers'.tr(),
      count: transfers.length,
      dotColor: SacAccent.of(context).color,
      children: [
        for (final transfer in transfers)
          SacListRow(
            key: ValueKey(transfer.id),
            leading: SacMemberAvatar(name: transfer.personName, size: 40),
            title: transfer.personName,
            subtitle: 'members.requests.transfer_from'.tr(namedArgs: {
              'club': transfer.fromClubName ??
                  'supervision.requests.unknown_club'.tr(),
            }),
            onTap: () => _openTransfer(context, transfer),
          ),
      ],
    );
  }

  Future<void> _openTransfer(
    BuildContext context,
    SupervisionRequest transfer,
  ) async {
    final decided = await showSupervisionRequestSheet(
      context,
      transfer,
      canReview: true,
    );
    // An approved transfer adds a member to the list.
    if (decided == true && mounted) {
      await ref.read(membersNotifierProvider.notifier).refresh();
    }
  }

  /// Requests grouped by the next step; empty groups are hidden.
  List<Widget> _buildGroups(BuildContext context, List<JoinRequest> requests) {
    final c = context.sac;
    final groups = groupJoinRequests(requests);
    final sections = <({
      JoinRequestGroup group,
      String titleKey,
      Color dot,
      List<JoinRequest> items,
    })>[
      (
        group: JoinRequestGroup.ready,
        titleKey: 'members.requests.group_ready',
        dot: c.success,
        items: groups.ready,
      ),
      (
        group: JoinRequestGroup.review,
        titleKey: 'members.requests.group_review',
        dot: SacAccent.of(context).color,
        items: groups.review,
      ),
      (
        group: JoinRequestGroup.waiting,
        titleKey: 'members.requests.group_waiting',
        dot: c.textTertiary,
        items: groups.waiting,
      ),
    ];
    final widgets = <Widget>[];
    for (final section in sections) {
      if (section.items.isEmpty) continue;
      if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 20));
      widgets.add(
        JoinRequestGroupSection(
          title: section.titleKey.tr(),
          count: section.items.length,
          dotColor: section.dot,
          children: [
            for (final request in section.items)
              _buildRow(context, request, section.group),
          ],
        ),
      );
    }
    return widgets;
  }

  Widget _buildRow(
    BuildContext context,
    JoinRequest request,
    JoinRequestGroup group,
  ) {
    final key = ValueKey(request.assignmentId);
    if (widget.verifyOnly) {
      // Solo se verifica la ficha: ni aprobar ni rechazar, y la fila abre la
      // verificación (no el perfil, que este permiso no necesariamente puede
      // leer).
      final verify = request.consentPending
          ? () => _openConsentVerification(context, request)
          : null;
      return JoinRequestRow(
        key: key,
        request: request,
        group: group,
        onTap: verify,
        onAction: group == JoinRequestGroup.review ? verify : null,
      );
    }
    final isProcessing = _processingIds.contains(request.assignmentId);
    final canAct = _canAct(request);
    return JoinRequestRow(
      key: key,
      request: request,
      group: group,
      isProcessing: isProcessing,
      onTap: () => _openRequestDetail(context, request, group),
      onAction: canAct && group != JoinRequestGroup.waiting
          ? () => group == JoinRequestGroup.ready
              ? _approveRequest(context, request)
              : _openConsentVerification(context, request)
          : null,
      onReject: _rejectAction(context, request),
    );
  }

  /// Aprobar o rechazar no aplica a quien ya es miembro: solo falta su ficha.
  VoidCallback? _rejectAction(BuildContext context, JoinRequest request) =>
      _canAct(request) && !request.consentOnly
          ? () => _rejectRequest(context, request)
          : null;

  bool _canAct(JoinRequest request) =>
      widget.canApprove &&
      (request.consentOnly || request.status == JoinRequestStatus.pending) &&
      !_processingIds.contains(request.assignmentId);

  void _openRequestDetail(
    BuildContext context,
    JoinRequest request,
    JoinRequestGroup group,
  ) {
    final canAct = _canAct(request);
    showJoinRequestDetailSheet(
      context,
      request: request,
      actions: JoinRequestSheetActions(
        onViewProfile: () => _openRequestProfile(context, request),
        onApprove: canAct && group == JoinRequestGroup.ready
            ? () => _approveRequest(context, request)
            : null,
        onReview: canAct && group != JoinRequestGroup.ready
            ? () => _openConsentVerification(context, request)
            : null,
        onReject: _rejectAction(context, request),
      ),
    );
  }

  void _openRequestProfile(BuildContext context, JoinRequest request) {
    // Convertir la solicitud en un ClubMember parcial para reusar la vista
    final member = ClubMember(
      userId: request.userId,
      name: request.name,
      paternalSurname: request.paternalSurname,
      maternalSurname: request.maternalSurname,
      avatar: request.avatar,
      email: request.email,
      isEnrolled: false,
    );
    Navigator.push(
      context,
      SacSharedAxisRoute(
        builder: (_) => MemberProfileView(
          member: member,
          title: 'members.view.request_profile_title'.tr(),
        ),
      ),
    );
  }

  /// Abre la verificación de la ficha firmada de un menor (FP-76).
  ///
  /// La lista se refresca al volver: la verificación no la toca, así que un
  /// solo punto decide cuándo se vuelve a pedir.
  Future<void> _openConsentVerification(
    BuildContext context,
    JoinRequest request,
  ) async {
    await Navigator.push<bool>(
      context,
      SacSharedAxisRoute<bool>(
        builder: (_) => ConsentVerificationView(
          request: request,
          // Solo verificar: nunca se manda `approve: true` sin el permiso.
          canApprove: !widget.verifyOnly &&
              canApproveJoinRequests(
                ref.read(authNotifierProvider).value,
              ),
        ),
      ),
    );
    if (mounted) ref.invalidate(membersNotifierProvider);
  }

  Future<void> _approveRequest(
    BuildContext context,
    JoinRequest request,
  ) async {
    // Un menor sin ficha verificada no se aprueba directo (el backend lo
    // rechazaría con 409 MR_CONSENT_NOT_VERIFIED): se abre la verificación.
    if (request.consentPending) {
      await _openConsentVerification(context, request);
      return;
    }

    // El servidor pide confirmar la edad que la persona declaró al registrarse.
    var ageConfirmed = false;
    if (request.ageConfirmationRequired) {
      final confirmed =
          await showDeclaredAgeConfirmDialog(context, request: request);
      if (confirmed != true || !mounted || !context.mounted) return;
      ageConfirmed = true;
    }

    setState(() => _processingIds.add(request.assignmentId));
    try {
      final failure = await ref
          .read(membersNotifierProvider.notifier)
          .approveRequestOrFailure(
            request.assignmentId,
            declaredAgeConfirmed: ageConfirmed,
          );

      if (!context.mounted) return;
      if (failure == null) {
        SacSnackBar.show(
          context,
          tr('members.view.request_approved',
              namedArgs: {'name': joinRequestDisplayName(request)}),
        );
        return;
      }

      // La lista estaba desactualizada: era un menor con consentimiento
      // pendiente. Se explica y se abre la verificación.
      if (failure.errorCode == 'MR_CONSENT_NOT_VERIFIED') {
        SacSnackBar.show(
          context,
          'members.consent.approve_blocked'.tr(),
          isError: true,
        );
        await _openConsentVerification(context, request);
        return;
      }

      // Lista desactualizada: la solicitud ya exige confirmar la edad. Se
      // explica y se recarga para que la fila traiga la bandera; nunca cuenta
      // como aprobada.
      if (failure.errorCode == 'MR_DECLARED_AGE_CONFIRMATION_REQUIRED') {
        SacSnackBar.show(
          context,
          userErrorMessage(failure),
          isError: true,
        );
        ref.invalidate(membersNotifierProvider);
        return;
      }

      SacSnackBar.show(
        context,
        consentErrorKey(failure.errorCode) != null
            ? consentErrorMessage(failure)
            : 'members.view.approve_error'.tr(),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _processingIds.remove(request.assignmentId));
    }
  }

  Future<void> _rejectRequest(
    BuildContext context,
    JoinRequest request,
  ) async {
    // Rejecting is final for the applicant: the reason sheet (5-500 chars)
    // doubles as the confirmation, so a stray tap cannot reject.
    final reason = await showSupervisionDecisionSheet(
      context: context,
      title: 'members.view.reject_confirm_title'.tr(),
      message: tr('members.view.reject_confirm_body',
          namedArgs: {'name': joinRequestDisplayName(request)}),
      fieldLabel: 'members.view.reject_reason_label'.tr(),
      fieldHint: 'members.view.reject_reason_hint'.tr(),
      confirmLabel: 'members.view.reject_confirm_action'.tr(),
      minLength: kReviewReasonMin,
      maxLength: kReviewReasonMax,
    );
    if (reason == null || !mounted) return;

    setState(() => _processingIds.add(request.assignmentId));
    try {
      final success = await ref
          .read(membersNotifierProvider.notifier)
          .rejectRequest(request.assignmentId, reason: reason);

      if (context.mounted) {
        SacSnackBar.show(
          context,
          success
              ? tr('members.view.request_rejected',
                  namedArgs: {'name': joinRequestDisplayName(request)})
              : 'members.view.reject_error'.tr(),
          isError: !success,
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(request.assignmentId));
    }
  }
}

// ── Helper Widgets ────────────────────────────────────────────────────────────

/// Estado cuando el usuario no tiene club asignado
class _NoClubState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedBuilding01,
              size: 56,
              color: c.textTertiary,
            ),
            const SizedBox(height: 16),
            Text(
              'members.view.no_club_title'.tr(),
              style: TextStyle(
                fontSize: SacFontSize.titleLarge,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'members.view.no_club_subtitle'.tr(),
              style: TextStyle(
                fontSize: SacFontSize.titleSmall,
                color: c.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Barra de búsqueda para solicitudes de ingreso
class _JoinRequestSearchBar extends StatefulWidget {
  final JoinRequestFilters filters;
  final ValueChanged<JoinRequestFilters> onFiltersChanged;

  const _JoinRequestSearchBar({
    required this.filters,
    required this.onFiltersChanged,
  });

  @override
  State<_JoinRequestSearchBar> createState() => _JoinRequestSearchBarState();
}

class _JoinRequestSearchBarState extends State<_JoinRequestSearchBar> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.filters.searchQuery);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final filters = widget.filters;

    return Column(
      children: [
        // Search field
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusSM),
            border: Border.all(color: c.border),
          ),
          child: TextField(
            controller: _controller,
            onChanged: (value) {
              widget.onFiltersChanged(filters.copyWith(searchQuery: value));
            },
            style: TextStyle(fontSize: SacFontSize.titleSmall, color: c.text),
            decoration: InputDecoration(
              hintText: 'members.view.search_requests_hint'.tr(),
              hintStyle: TextStyle(
                  color: c.textTertiary, fontSize: SacFontSize.titleSmall),
              prefixIconConstraints: FixedInputIconSlot.constraints,
              prefixIcon: FixedInputIconSlot(
                icon: HugeIcons.strokeRoundedSearch01,
                color: c.textTertiary,
                iconSize: 20,
              ),
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
            ),
          ),
        ),

        // No status chips: GET membership-requests only returns pending
        // requests, so approved/rejected filters were always empty.
      ],
    );
  }
}
