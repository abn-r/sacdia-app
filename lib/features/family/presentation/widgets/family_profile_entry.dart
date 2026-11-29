import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/config/route_names.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/widgets/sac_list_row.dart';
import '../../../../core/widgets/status_progress/status_progress.dart';
import '../../../auth/presentation/providers/acting_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/family_providers.dart';
import 'profile_switcher_sheet.dart';

/// «Mi familia» in the profile, only for guardians with at least one minor.
///
/// Most users have no minors, so without them nothing is drawn here: the
/// entry to register one lives in Ajustes › Cuenta. With minors it is one
/// group with a row per destination: the first opens Mi familia, the second
/// opens the profile switcher.
///
/// Nothing is drawn while acting for a dependent (FP-57) or for a supervised
/// teen / account without age (FP3-32): the router also blocks /family.
///
/// The group brings its own side margins (20).
class FamilyProfileEntry extends ConsumerWidget {
  const FamilyProfileEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(actingDependentProvider) != null) {
      return const SizedBox.shrink();
    }
    final isTeen = ref.watch(
      authNotifierProvider.select((v) => v.value?.isLimitedAccount ?? false),
    );
    if (isTeen) return const SizedBox.shrink();
    final count = ref.watch(
      authNotifierProvider.select((v) => v.value?.family?.dependentsCount ?? 0),
    );
    if (count == 0) return const SizedBox.shrink();

    // Names and initials when the list is at hand; the count alone otherwise.
    final dependents =
        ref.watch(dependentsProvider).value?.dependents ?? const [];
    final names = [
      for (final d in dependents)
        if ((d.name ?? '').trim().isNotEmpty) d.name!.trim(),
    ];

    return SacGroupedSection(
      key: const ValueKey('family-entry-group'),
      label: 'family.profile.entry_title'.tr(),
      action: const SizedBox.shrink(),
      children: [
        SacListRow(
          key: const ValueKey('family-entry-open'),
          leading: _InitialsStack(names: names, count: count),
          title: 'family.profile.entry_count'.plural(count, name: 'count'),
          subtitle: names.isEmpty ? null : names.join(' · '),
          onTap: () => context.push(RouteNames.family),
        ),
        SacListRow(
          key: const ValueKey('family-entry-switch'),
          leading: const SacListRowIcon(
            HugeIcons.strokeRoundedArrowDataTransferHorizontal,
          ),
          title: 'family.profile.switch_row_title'.tr(),
          subtitle: 'family.profile.switch_row_subtitle'.tr(),
          onTap: () => showProfileSwitcherSheet(context),
        ),
      ],
    );
  }
}

/// Up to three overlapping initials circles in the accent tint; a single
/// well with the count when the names are not loaded yet.
class _InitialsStack extends StatelessWidget {
  const _InitialsStack({required this.names, required this.count});

  final List<String> names;
  final int count;

  static const double _size = 34;
  static const double _overlap = 12;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context);
    final shown = names.take(3).toList();
    if (shown.isEmpty) {
      return Container(
        width: _size,
        height: _size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: accent.light, shape: BoxShape.circle),
        child: Text(
          '$count',
          style: TextStyle(
            fontSize: SacFontSize.bodyMedium,
            fontWeight: FontWeight.w700,
            color: accent.color,
          ),
        ),
      );
    }

    return ExcludeSemantics(
      child: SizedBox(
        width: _size + (shown.length - 1) * (_size - _overlap),
        height: _size,
        child: Stack(
          children: [
            for (var i = 0; i < shown.length; i++)
              Positioned(
                left: i * (_size - _overlap),
                child: Container(
                  width: _size,
                  height: _size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.light,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.surface, width: 2),
                  ),
                  child: Text(
                    _initials(shown[i]),
                    style: TextStyle(
                      fontSize: SacFontSize.labelSmall,
                      fontWeight: FontWeight.w700,
                      color: accent.color,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}
