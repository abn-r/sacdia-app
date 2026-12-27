import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:sacdia_app/core/widgets/sac_profile_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_empty_state.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/widgets/sac_skeleton.dart';
import 'package:sacdia_app/core/widgets/sac_sheet.dart';
import 'package:sacdia_app/core/utils/back_or_home.dart';

import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/domain/utils/authorization_utils.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../members/presentation/providers/members_providers.dart';
import '../../domain/entities/member_of_month.dart';
import '../../domain/entities/unit.dart';
import '../../domain/unit_access.dart';
import '../providers/units_providers.dart';
import 'member_of_month_history_view.dart';
import 'unit_detail_view.dart';
import 'unit_form_view.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;

// ── Permission helpers ────────────────────────────────────────────────────────

List<Unit> _filterUnitsByRole(
  List<Unit> units,
  bool canSeeAllSectionUnits,
  String? userId,
  int? sectionId,
) {
  final scopedUnits = sectionId == null
      ? units
      : units.where((u) => u.clubSectionId == sectionId).toList();

  if (canSeeAllSectionUnits) {
    return scopedUnits;
  }
  return scopedUnits.where((u) => u.isLedBy(userId)).toList();
}

/// Vista de lista de unidades disponibles para el usuario.
///
/// Muestra (en orden):
/// 1. Card "Miembro del Mes" si hay datos para el mes actual.
/// 2. Lista de unidades del usuario.
///
/// Si el usuario tiene exactamente una unidad y ni gestiona unidades
/// (`units:update` o `units:create`) ni ve las de su sección
/// ([canSeeSectionUnits]), navega directamente a [UnitDetailView]. Los demás
/// siempre aterrizan en la lista.
class UnitsListView extends ConsumerStatefulWidget {
  const UnitsListView({super.key});

  @override
  ConsumerState<UnitsListView> createState() => _UnitsListViewState();
}

class _UnitsListViewState extends ConsumerState<UnitsListView> {
  bool _openedSingleUnit = false;

  @override
  void initState() {
    super.initState();

    // El provider puede llegar ya resuelto. ref.listen no dispara el valor
    // actual, así que la decisión de una sola unidad se evalúa al primer frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _tryOpenSingleUnit();
    });
  }

  /// Quien edita unidades o ve las de su sección nunca es redirigido a una.
  static bool _landsOnList(UserEntity? user) =>
      canSeeSectionUnits(user) ||
      hasAnyPermission(user, const {'units:update'});

  void _tryOpenSingleUnit() {
    if (_openedSingleUnit || !mounted) return;

    final state = ref.read(unitsNotifierProvider);
    if (state.isLoading || state.units.isEmpty) return;

    final clubAsync = ref.read(clubContextProvider);
    final auth = ref.read(authNotifierProvider);
    if (clubAsync.isLoading || auth.isLoading) return;

    final user = auth.value;
    if (_landsOnList(user)) return;
    final visible = _filterUnitsByRole(
      state.units,
      canSeeSectionUnits(user),
      user?.id,
      clubAsync.currentValue?.sectionId,
    );
    if (visible.length != 1) return;

    _openedSingleUnit = true;
    final unit = visible.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _navigateToUnit(unit, replace: true);
    });
  }

  void _navigateToUnit(Unit unit, {bool replace = false}) {
    final notifier = ref.read(unitsNotifierProvider.notifier);
    notifier.selectUnit(unit);

    final route = SacSharedAxisRoute<void>(
      builder: (_) => UnitDetailView(unit: unit),
    );

    if (replace) {
      Navigator.of(context).pushReplacement(route);
    } else {
      Navigator.of(context).push(route);
    }
  }

  void _navigateToMemberOfMonthHistory(int clubId, int sectionId) {
    Navigator.of(context).push(
      SacSharedAxisRoute<void>(
        builder: (_) => MemberOfMonthHistoryView(
          clubId: clubId,
          sectionId: sectionId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(unitsNotifierProvider, (previous, next) => _tryOpenSingleUnit());
    ref.listen(clubContextProvider, (previous, next) => _tryOpenSingleUnit());
    ref.listen(authNotifierProvider, (previous, next) => _tryOpenSingleUnit());

    final state = ref.watch(unitsNotifierProvider);
    final c = context.sac;

    // Resolve club context for role-based features (non-blocking — async)
    final clubContextAsync = ref.watch(clubContextProvider);
    final authAsync = ref.watch(authNotifierProvider);
    final currentUser = authAsync.value;

    final sectionId = clubContextAsync.currentValue?.sectionId;
    final userId = currentUser?.id;
    final canManage = hasAnyPermission(currentUser, const {'units:update'});
    final canCreate = hasAnyPermission(currentUser, const {'units:create'});
    final seesSection = canSeeSectionUnits(currentUser);
    final canDelete = hasAnyPermission(currentUser, const {'units:delete'});
    final canReadMom = hasAnyPermission(currentUser, const {'mom:read'});

    final visibleUnits = _filterUnitsByRole(
      state.units,
      seesSection,
      userId,
      sectionId,
    );

    final initialLoad =
        state.units.isEmpty && (state.isLoading || clubContextAsync.isLoading);
    final identityPending = state.units.isNotEmpty &&
        visibleUnits.isEmpty &&
        (authAsync.isLoading || clubContextAsync.isLoading);
    // El esqueleto de redirección solo existe mientras una apertura
    // automática está realmente pendiente. Quien gestiona, o ya fue
    // redirigido, ve la lista.
    final redirectingToOnlyUnit = !_openedSingleUnit &&
        !_landsOnList(currentUser) &&
        !state.isLoading &&
        !identityPending &&
        visibleUnits.length == 1;

    final Widget content;
    if (initialLoad || identityPending || redirectingToOnlyUnit) {
      content = const _UnitsLoading();
    } else if (state.units.isEmpty && state.errorMessage != null) {
      content = _UnitsLoadError(message: state.errorMessage!);
    } else if (visibleUnits.isEmpty) {
      content = SacEmptyState(
        icon: HugeIcons.strokeRoundedUserGroup,
        title: 'units.list.empty_title'.tr(),
        body: canCreate
            ? 'units.list.empty_subtitle_can_create'.tr()
            : seesSection
                ? 'units.list.empty_subtitle_section'.tr()
                : 'units.list.empty_subtitle'.tr(),
        actionLabel: canCreate ? 'units.list.empty_action'.tr() : null,
        onAction: canCreate ? () => openUnitForm(context) : null,
      );
    } else {
      content = _Body(
        state: state,
        visibleUnits: visibleUnits,
        canManage: canManage,
        canDelete: canDelete,
        canReadMom: canReadMom,
        onUnitTap: _navigateToUnit,
        onMemberOfMonthTap: _navigateToMemberOfMonthHistory,
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: c.background,
      appBar: SacTopBar(
          title: 'units.list.title'.tr(),
          onBack: () => backOrHome(context),
          actions: [
            if (canCreate)
              SacPressable(
                listenOnly: true,
                child: IconButton(
                  enableFeedback: false,
                  tooltip: 'units.list.empty_action'.tr(),
                  onPressed: () {
                    openUnitForm(context);
                  },
                  icon: HugeIcon(
                    icon: HugeIcons.strokeRoundedAdd01,
                    size: 22,
                    color: SacAccent.of(context).color,
                  ),
                ),
              ),
          ],
          frosted: true),
      body: SacFrostedVeil(
        child: Builder(builder: (context) => content),
      ),
    );
  }
}

// ── Body ──────────────────────────────────────────────────────────────────────

class _Body extends ConsumerWidget {
  final UnitsState state;

  /// The pre-filtered list of units to display (role-filtered by the parent).
  final List<Unit> visibleUnits;

  final bool canManage;
  final bool canDelete;
  final bool canReadMom;
  final void Function(Unit unit) onUnitTap;
  final void Function(int clubId, int sectionId) onMemberOfMonthTap;

  const _Body({
    required this.state,
    required this.visibleUnits,
    required this.canManage,
    required this.canDelete,
    required this.canReadMom,
    required this.onUnitTap,
    required this.onMemberOfMonthTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Leer el contexto del club para tener clubId/sectionId
    final clubContextAsync = ref.watch(clubContextProvider);

    final listPadding = SacTopBar.paddingBelowBar(
        context, const EdgeInsets.fromLTRB(16, 12, 16, 100));

    Future<void> onRefresh() async {
      ref.invalidate(clubContextProvider);
      await ref.read(unitsNotifierProvider.notifier).refresh();
    }

    return RefreshIndicator(
      color: SacAccent.of(context).color,
      onRefresh: onRefresh,
      child: clubContextAsync.when(
        data: (ctx) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: listPadding,
          children: [
            if (canReadMom && ctx != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _MemberOfMonthHistoryLink(
                  onTap: () => onMemberOfMonthTap(ctx.clubId, ctx.sectionId),
                ),
              ),
            if (state.memberOfMonth != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _MemberOfMonthCard(
                  memberOfMonth: state.memberOfMonth!,
                  onTap: ctx != null
                      ? () => onMemberOfMonthTap(ctx.clubId, ctx.sectionId)
                      : null,
                ),
              ),
            for (final entry in visibleUnits.asMap().entries)
              _buildUnitCard(context, ref, entry.value, entry.key),
          ],
        ),
        loading: () => SacSkeletonList(padding: listPadding),
        error: (error, __) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: listPadding,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SacErrorState.inline(
                message: userErrorMessage(error),
                onRetry: () => ref.invalidate(clubContextProvider),
              ),
            ),
            for (final entry in visibleUnits.asMap().entries)
              _buildUnitCard(context, ref, entry.value, entry.key),
          ],
        ),
      ),
    );
  }

  Widget _buildUnitCard(
    BuildContext context,
    WidgetRef ref,
    Unit unit,
    int index,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SacCard(
        animate: true,
        animationDelay: Duration(milliseconds: min(index, 6) * 80),
        onTap: () => onUnitTap(unit),
        padding: EdgeInsets.zero,
        borderColor: context.sac.borderLight,
        child: _UnitCard(
          unit: unit,
          canManage: canManage,
          onActions: canManage
              ? () => _showUnitActionsSheet(context, ref, unit)
              : null,
        ),
      ),
    );
  }

  Future<void> _showUnitActionsSheet(
    BuildContext context,
    WidgetRef ref,
    Unit unit,
  ) async {
    HapticFeedback.selectionClick();
    final action = await showSacSheet<_UnitAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UnitActionsSheet(unit: unit, canDelete: canDelete),
    );

    if (!context.mounted || action == null) return;

    switch (action) {
      case _UnitAction.edit:
        await openUnitForm(context, unit: unit);
        break;
      case _UnitAction.delete:
        await _confirmDeleteUnit(context, ref, unit);
        break;
    }
  }

  Future<void> _confirmDeleteUnit(
    BuildContext context,
    WidgetRef ref,
    Unit unit,
  ) async {
    final confirmed = await showSacSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DeleteUnitSheet(unit: unit),
    );

    if (!context.mounted || confirmed != true) return;
    HapticFeedback.mediumImpact();
    await ref.read(unitsNotifierProvider.notifier).deleteUnit(unitId: unit.id);
  }
}

// ── Member of Month entry ─────────────────────────────────────────────────────

class _MemberOfMonthHistoryLink extends StatelessWidget {
  const _MemberOfMonthHistoryLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context).color;

    return SacCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderColor: c.borderLight,
      child: Row(
        children: [
          Container(
            alignment: Alignment.center,
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppTheme.radiusMD),
            ),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedAward01,
              color: accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'units.list.member_of_month'.tr(),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: c.text,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  'units.list.mom_history_subtitle'.tr(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.textSecondary,
                        height: 1.3,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          HugeIcon(
            icon: HugeIcons.strokeRoundedArrowRight01,
            size: 18,
            color: c.textTertiary,
          ),
        ],
      ),
    );
  }
}

// ── Member of Month Card ──────────────────────────────────────────────────────

/// Card que muestra el Miembro del Mes actual.
///
/// No se renderiza si [memberOfMonth] es null (gestionado por el padre).
/// Si hay empate, muestra un stack de avatares con el primer ganador destacado.
class _MemberOfMonthCard extends StatelessWidget {
  final MemberOfMonth memberOfMonth;
  final VoidCallback? onTap;

  const _MemberOfMonthCard({
    required this.memberOfMonth,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final members = memberOfMonth.members;
    // Guard: backend may return an empty members list in edge cases.
    if (members.isEmpty) return const SizedBox.shrink();
    final isTie = members.length > 1;
    final primary = members.first;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.gold.withValues(alpha: 0.15),
              AppColors.goldLight.withValues(alpha: 0.10),
            ],
          ),
          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
          border: Border.all(
            color: AppColors.gold.withValues(alpha: 0.4),
            width: 1.5,
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: título + trofeo + mes/año
            Row(
              children: [
                HugeIcon(
                  icon: HugeIcons.strokeRoundedAward01,
                  size: 18,
                  color: AppColors.gold,
                ),
                const SizedBox(width: 8),
                Text(
                  'units.list.member_of_month'.tr(),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.goldDark,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                ),
                const Spacer(),
                Text(
                  '${memberOfMonth.monthName} ${memberOfMonth.year}',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: c.textSecondary,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Contenido principal: avatar + nombre + puntos
            Row(
              children: [
                // Avatar stack para empates
                if (isTie)
                  _TieAvatarStack(members: members)
                else
                  _SingleAvatar(member: primary),

                const SizedBox(width: 14),

                // Nombres y puntos
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isTie
                            ? members.map((m) => m.name).join(', ')
                            : primary.name,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: c.text,
                              fontWeight: FontWeight.w700,
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          HugeIcon(
                            icon: HugeIcons.strokeRoundedStar,
                            size: 13,
                            color: AppColors.gold,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isTie
                                ? 'units.list.points_with_tie'
                                    .plural(primary.totalPoints, name: 'points')
                                : 'units.list.points'.plural(
                                    primary.totalPoints,
                                    name: 'points'),
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Chevron indicando que se puede navegar al historial
                if (onTap != null)
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight01,
                    size: 18,
                    color: c.textTertiary,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SingleAvatar extends StatelessWidget {
  final MemberOfMonthEntry member;

  const _SingleAvatar({required this.member});

  @override
  Widget build(BuildContext context) {
    final initials = _initials(member.name);
    return ClipOval(
      child: SizedBox(
        width: 56,
        height: 56,
        child: (member.photoUrl != null && member.photoUrl!.isNotEmpty)
            ? SacProfileImage(
                imageUrl: member.photoUrl!,
                fit: BoxFit.cover,
                memCacheWidth: 112,
                memCacheHeight: 112,
                placeholder: (_, __) => _MomInitials(initials: initials),
                errorWidget: (_, __, ___) => _MomInitials(initials: initials),
              )
            : _MomInitials(initials: initials),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

class _TieAvatarStack extends StatelessWidget {
  final List<MemberOfMonthEntry> members;
  static const double _size = 40;

  const _TieAvatarStack({required this.members});

  @override
  Widget build(BuildContext context) {
    // Mostrar hasta 3 avatares con offset
    final visible = members.take(3).toList();
    const overlap = 20.0;
    final totalWidth = _size + (visible.length - 1) * overlap;

    return SizedBox(
      width: totalWidth,
      height: _size,
      child: Stack(
        children: List.generate(visible.length, (i) {
          final member = visible[i];
          final initials = _initials(member.name);
          return Positioned(
            left: i * overlap,
            child: ClipOval(
              child: SizedBox(
                width: _size,
                height: _size,
                child: (member.photoUrl != null && member.photoUrl!.isNotEmpty)
                    ? SacProfileImage(
                        imageUrl: member.photoUrl!,
                        fit: BoxFit.cover,
                        memCacheWidth: 80,
                        memCacheHeight: 80,
                        placeholder: (_, __) => _MomInitials(
                            initials: initials,
                            fontSize: SacFontSize.bodySmall),
                        errorWidget: (_, __, ___) => _MomInitials(
                            initials: initials,
                            fontSize: SacFontSize.bodySmall),
                      )
                    : _MomInitials(
                        initials: initials, fontSize: SacFontSize.bodySmall),
              ),
            ),
          );
        }),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

/// Fallback de iniciales con colores de "Miembro del Mes".
class _MomInitials extends StatelessWidget {
  final String initials;
  final double fontSize;

  const _MomInitials({required this.initials, this.fontSize = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.gold.withValues(alpha: 0.2),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: AppColors.goldDark,
          fontWeight: FontWeight.w700,
          fontSize: fontSize,
        ),
      ),
    );
  }
}

// ── Unit Card ─────────────────────────────────────────────────────────────────

class _UnitCard extends StatelessWidget {
  final Unit unit;
  final bool canManage;
  final VoidCallback? onActions;

  const _UnitCard({
    required this.unit,
    this.canManage = false,
    this.onActions,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context).color;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          _UnitIdentityMark(unit: unit, accent: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: c.text,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    _InfoChip(
                      icon: HugeIcons.strokeRoundedLabel,
                      label: unit.type,
                    ),
                    _InfoChip(
                      icon: HugeIcons.strokeRoundedUser,
                      label: 'units.list.members_count'
                          .plural(unit.memberCount, name: 'count'),
                    ),
                  ],
                ),
                if (unit.leaderName != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedUserStar01,
                        size: 12,
                        color: c.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'units.list.leader_label'.tr(
                            namedArgs: {'name': unit.leaderName!},
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: c.textTertiary,
                                    fontWeight: FontWeight.w500,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (canManage)
            Semantics(
              button: true,
              label: 'units.list.manage_unit'.tr(
                namedArgs: {'name': unit.name},
              ),
              child: Material(
                color: Colors.transparent,
                child: SacInkWell(
                  onTap: onActions,
                  borderRadius: BorderRadius.circular(AppTheme.radiusLG),
                  child: Ink(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppTheme.radiusLG),
                    ),
                    child: Center(
                      child: Container(
                        alignment: Alignment.center,
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            accent.withValues(alpha: 0.09),
                            c.surface,
                          ),
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusMD),
                        ),
                        child: HugeIcon(
                          icon: HugeIcons.strokeRoundedMoreHorizontal,
                          size: 14,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            HugeIcon(
              icon: HugeIcons.strokeRoundedArrowRight01,
              size: 20,
              color: c.textTertiary,
            ),
        ],
      ),
    );
  }
}

/// Discriminated union for the unit card contextual actions.
enum _UnitAction { edit, delete }

class _UnitIdentityMark extends StatelessWidget {
  final Unit unit;
  final Color accent;

  const _UnitIdentityMark({
    required this.unit,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accent.withValues(alpha: 0.20),
                accent.withValues(alpha: 0.08),
              ],
            ),
            borderRadius: BorderRadius.circular(AppTheme.radiusLG),
            border: Border.all(color: accent.withValues(alpha: 0.16)),
          ),
          alignment: Alignment.center,
          child: Text(
            _unitInitials(unit.name),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
          ),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            alignment: Alignment.center,
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              border: Border.all(color: c.borderLight),
              boxShadow: [
                BoxShadow(
                  color: c.shadow,
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedUserGroup,
              size: 12,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}

String _unitInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return '--';

  final initials = words.length >= 2
      ? words.take(2).map((word) => String.fromCharCodes(word.runes.take(1)))
      : [String.fromCharCodes(words.first.runes.take(2))];

  return initials.join().toUpperCase();
}

class _InfoChip extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String label;

  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: c.surfaceVariant,
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HugeIcon(icon: icon, size: 11, color: c.textSecondary),
          const SizedBox(width: 3),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

// ── Mobile Action Sheets ─────────────────────────────────────────────────────

class _UnitActionsSheet extends StatelessWidget {
  final Unit unit;
  final bool canDelete;

  const _UnitActionsSheet({
    required this.unit,
    required this.canDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context).color;
    final bottom = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 20),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusXL),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.textTertiary.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _UnitIdentityMark(unit: unit, accent: accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'units.list.action_sheet_title'.tr(),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: c.text,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      unit.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: c.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _ActionSheetTile(
            icon: HugeIcons.strokeRoundedEdit02,
            title: 'units.list.edit_action_title'.tr(),
            subtitle: 'units.list.edit_action_subtitle'.tr(),
            color: accent,
            onTap: () => Navigator.of(context).pop(_UnitAction.edit),
          ),
          if (canDelete) ...[
            const SizedBox(height: 10),
            _ActionSheetTile(
              icon: HugeIcons.strokeRoundedDelete02,
              title: 'units.list.delete_action_title'.tr(),
              subtitle: 'units.list.delete_action_subtitle'.tr(),
              color: c.error,
              destructive: true,
              onTap: () => Navigator.of(context).pop(_UnitAction.delete),
            ),
          ],
        ],
      ),
    );
  }
}

class _DeleteUnitSheet extends StatelessWidget {
  final Unit unit;

  const _DeleteUnitSheet({required this.unit});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final bottom = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 20),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusXL),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.textTertiary.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Container(
            alignment: Alignment.center,
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: c.error.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppTheme.radiusLG),
            ),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedDelete02,
              color: c.error,
              size: 26,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'units.list.delete_sheet_title'.tr(),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: c.text,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'units.list.delete_sheet_body'.tr(namedArgs: {'name': unit.name}),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: c.textSecondary,
                  height: 1.45,
                ),
          ),
          const SizedBox(height: 22),
          SacButton.destructive(
            text: 'units.list.delete_sheet_confirm'.tr(),
            icon: HugeIcons.strokeRoundedDelete02,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          SacButton(
            text: 'units.list.delete_sheet_cancel'.tr(),
            variant: SacButtonVariant.ghost,
            fullWidth: true,
            textColor: c.textSecondary,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

class _ActionSheetTile extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool destructive;
  final VoidCallback onTap;

  const _ActionSheetTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;

    return Semantics(
      button: true,
      label: title,
      child: Material(
        color: Colors.transparent,
        child: SacInkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusLG),
          child: Ink(
            decoration: BoxDecoration(
              color: destructive
                  ? color.withValues(alpha: 0.08)
                  : c.surfaceVariant,
              borderRadius: BorderRadius.circular(AppTheme.radiusLG),
              border: Border.all(
                color:
                    destructive ? color.withValues(alpha: 0.16) : c.borderLight,
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      alignment: Alignment.center,
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
                      ),
                      child: HugeIcon(
                        icon: icon,
                        color: color,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style:
                                Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      color: destructive ? color : c.text,
                                      fontWeight: FontWeight.w700,
                                    ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                      height: 1.35,
                                    ),
                          ),
                        ],
                      ),
                    ),
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedArrowRight01,
                      size: 16,
                      color: destructive ? color : c.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Loading / error ───────────────────────────────────────────────────────────

class _UnitsLoading extends StatelessWidget {
  const _UnitsLoading();

  @override
  Widget build(BuildContext context) {
    return const SacSkeletonList();
  }
}

class _UnitsLoadError extends ConsumerWidget {
  const _UnitsLoadError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SacErrorState(
      title: message,
      onRetry: () => ref.read(unitsNotifierProvider.notifier).refresh(),
    );
  }
}
