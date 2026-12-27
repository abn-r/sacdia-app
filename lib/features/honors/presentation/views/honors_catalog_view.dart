import 'package:sacdia_app/core/utils/search_text.dart';
import 'dart:async';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/fixed_input_icon_slot.dart';

import '../../domain/entities/honor.dart';
import '../theme/honor_category_palette.dart';
import '../../domain/entities/user_honor.dart';
import '../providers/honors_providers.dart';
import '../utils/honor_work_navigation.dart';
import '../widgets/honor_card.dart';
import '../widgets/honor_category_chip.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

// ── HonorCard with progress ───────────────────────────────────────────────────

/// Wraps [HonorCard] and injects progress stats for enrolled honors.
///
/// For non-enrolled honors, renders [HonorCard] directly with no progress data.
/// For enrolled honors, reads [honorProgressStatsProvider] (derived from
/// [userHonorProgressProvider]) and passes the stats to [HonorCard].
/// The provider is keepAlive so stats persist across tab switches.
class _HonorCardWithProgress extends ConsumerWidget {
  final Honor honor;
  final UserHonor? userHonor;

  const _HonorCardWithProgress({
    required this.honor,
    required this.userHonor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (userHonor == null) {
      return HonorCard(
        honor: honor,
        userHonor: null,
        onTap: () => context.push(
          RouteNames.honorDetailPath(honor.id.toString()),
          extra: honor,
        ),
      );
    }

    // Enrolled: read progress stats derived from the progress provider.
    // This is a synchronous derivation — no loading state.
    final stats = ref.watch(honorProgressStatsProvider(honor.id));

    return HonorCard(
      honor: honor,
      userHonor: userHonor,
      progressPercentage: stats.total > 0 ? stats.percentage : null,
      completedCount: stats.total > 0 ? stats.completed : null,
      totalRequirements: stats.total > 0 ? stats.total : null,
      onTap: () => context.push(
        honorWorkDestinationPath(userHonor!, honorName: honor.name),
        extra: honor,
      ),
    );
  }
}

/// Redesigned honors catalog view.
///
/// Layout:
/// - Dark header (#183651) with title + completed/total badge + search bar
/// - Horizontal category chips row ("Todas" default)
/// - Vertical list of HonorCard (border-left state indicators)
class HonorsCatalogView extends ConsumerStatefulWidget {
  const HonorsCatalogView({super.key});

  @override
  ConsumerState<HonorsCatalogView> createState() => _HonorsCatalogViewState();
}

class _HonorsCatalogViewState extends ConsumerState<HonorsCatalogView> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      ref.read(searchQueryProvider.notifier).state = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.sac.background,
      body: Column(
        children: [
          // ── Dark header ──────────────────────────────────────────
          // Only rebuilds when userHonorStatsLocalProvider changes (user
          // honor list fetched/updated), NOT on search or category changes.
          Consumer(
            builder: (context, ref, child) {
              final statsAsync = ref.watch(userHonorStatsLocalProvider);
              return _buildHeader(context, statsAsync);
            },
          ),

          // ── Category filters ─────────────────────────────────────
          // Club type visibility is forced by the active section; the UI only
          // keeps category chips for catalogs that actually use categories.
          Consumer(
            builder: (context, ref, child) {
              final activeClubTypeAsync =
                  ref.watch(activeHonorCatalogClubTypeIdProvider);
              final activeClubTypeId = activeClubTypeAsync.value;
              final selectedCategory = ref.watch(selectedCategoryProvider);

              if (activeClubTypeAsync is AsyncLoading) {
                return const SizedBox(height: 8);
              }

              if (isAdventurerHonorClubType(activeClubTypeId)) {
                return const SizedBox.shrink();
              }

              final categoriesAsync = ref.watch(honorCategoriesProvider);
              return categoriesAsync.when(
                data: (categories) => _buildCategoryFilter(
                  context,
                  categories: categories,
                  selectedCategory: selectedCategory,
                ),
                loading: () => _buildCategoryFilter(
                  context,
                  selectedCategory: selectedCategory,
                  isCategoryLoading: true,
                ),
                error: (_, __) => _buildCategoryFilter(
                  context,
                  selectedCategory: selectedCategory,
                ),
              );
            },
          ),

          // ── Honor cards list ─────────────────────────────────────
          // Only this section rebuilds on every search keystroke.
          Expanded(
            child: Consumer(
              builder: (context, ref, child) {
                final honorsWithStatus = ref.watch(honorsWithStatusProvider);
                final query = ref.watch(searchQueryProvider).trim();
                final hasCategory = ref.watch(selectedCategoryProvider) !=
                        null &&
                    !isAdventurerHonorClubType(
                        ref.watch(activeHonorCatalogClubTypeIdProvider).value);
                // Same threshold as the filter: one letter does not search.
                final emptyMessage = foldSearchText(query).length >= 2
                    ? 'honors.catalog.no_results'
                        .tr(namedArgs: {'query': query})
                    : hasCategory
                        ? 'honors.catalog.empty'.tr()
                        : 'honors.catalog.empty_all'.tr();
                return honorsWithStatus.when(
                  data: (items) => _buildHonorsList(items, emptyMessage),
                  loading: () => const Center(child: SacLoading()),
                  error: (error, _) => _buildErrorState(context),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryFilter(
    BuildContext context, {
    List<dynamic>? categories,
    int? selectedCategory,
    bool isCategoryLoading = false,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Container(
        decoration: BoxDecoration(
          color: context.sac.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusLG),
          border: Border.all(color: context.sac.borderLight),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Text(
                'honors.catalog.category_filter_label'.tr(),
                style: TextStyle(
                  fontSize: SacFontSize.labelSmall,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: context.sac.textTertiary,
                ),
              ),
            ),
            if (isCategoryLoading)
              const SizedBox(height: 52)
            else
              _buildCategoryChips(
                categories ?? const [],
                selectedCategory,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AsyncValue<Map<String, dynamic>> statsAsync,
  ) {
    final completed = statsAsync.maybeWhen(
      data: (s) => s['validated'] as int? ?? 0,
      orElse: () => 0,
    );
    final total = statsAsync.maybeWhen(
      data: (s) => s['total'] as int? ?? 0,
      orElse: () => 0,
    );

    return Container(
      color: context.sac.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title row
              Row(
                children: [
                  // Back button
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedArrowLeft01,
                        color: context.sac.text,
                        size: 22,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'honors.catalog.title'.tr(),
                      style: TextStyle(
                          fontSize: SacFontSize.headlineMedium,
                          fontWeight: FontWeight.w700,
                          color: context.sac.text),
                    ),
                  ),
                  // Completed/total badge pill
                  if (total > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.sac.surfaceVariant,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                        border: Border.all(color: context.sac.borderLight),
                      ),
                      child: RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: '$completed',
                              style: TextStyle(
                                fontSize: SacFontSize.titleSmall,
                                fontWeight: FontWeight.w700,
                                color: context.sac.text,
                              ),
                            ),
                            TextSpan(
                              text: '/$total',
                              style: TextStyle(
                                fontSize: SacFontSize.titleSmall,
                                fontWeight: FontWeight.w500,
                                color: context.sac.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Search bar
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: TextStyle(
                    color: context.sac.text, fontSize: SacFontSize.titleSmall),
                decoration: InputDecoration(
                  hintText: 'honors.catalog.search_hint'.tr(),
                  hintStyle: TextStyle(
                    color: context.sac.textTertiary,
                    fontSize: SacFontSize.titleSmall,
                  ),
                  prefixIconConstraints: FixedInputIconSlot.constraints,
                  prefixIcon: FixedInputIconSlot(
                    icon: HugeIcons.strokeRoundedSearch01,
                    color: context.sac.textSecondary,
                    iconSize: 20,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? SacPressable(
                          listenOnly: true,
                          child: IconButton(
                            enableFeedback: false,
                            icon: HugeIcon(
                              icon: HugeIcons.strokeRoundedCancel01,
                              color: context.sac.textSecondary,
                              size: 18,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              ref.read(searchQueryProvider.notifier).state = '';
                            },
                          ),
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppTheme.radiusXS),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: context.sac.surfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChips(
    List<dynamic> categories,
    int? selectedCategory,
  ) {
    return SizedBox(
      height: 52,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: categories.length + 1, // +1 for "Todas"
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: HonorCategoryChip(
                label: 'honors.catalog.all_category'.tr(),
                isSelected: selectedCategory == null,
                activeColor: SacAccent.of(context).color,
                onTap: () {
                  ref.read(selectedCategoryProvider.notifier).state = null;
                },
              ),
            );
          }

          final category = categories[index - 1];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: HonorCategoryChip(
              label: category.name,
              isSelected: selectedCategory == category.id,
              activeColor: getCategoryColor(
                categoryId: category.id,
                categoryName: category.name,
              ),
              activeBorderColor: getCategoryAccentColor(
                categoryId: category.id,
                categoryName: category.name,
              ),
              onTap: () {
                final current = ref.read(selectedCategoryProvider);
                ref.read(selectedCategoryProvider.notifier).state =
                    current == category.id ? null : category.id;
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildHonorsList(
    List<({Honor honor, UserHonor? userHonor})> items,
    String emptyMessage,
  ) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedAward01,
              size: 56,
              color: context.sac.textTertiary,
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: SacFontSize.titleMedium,
                  color: context.sac.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: SacAccent.of(context).color,
      onRefresh: () async {
        ref.invalidate(honorsGroupedByCategoryProvider);
        ref.invalidate(allHonorsProvider);
        ref.invalidate(userHonorsProvider);
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return _HonorCardWithProgress(
            honor: item.honor,
            userHonor: item.userHonor,
          );
        },
      ),
    );
  }

  Widget _buildErrorState(BuildContext context) {
    return SacErrorState(
      title: 'honors.catalog.error_load'.tr(),
      retryLabel: 'honors.catalog.retry'.tr(),
      onRetry: () {
        ref.invalidate(honorsGroupedByCategoryProvider);
        ref.invalidate(allHonorsProvider);
        ref.invalidate(userHonorsProvider);
      },
    );
  }
}
