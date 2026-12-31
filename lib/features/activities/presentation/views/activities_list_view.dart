import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/animations/page_transitions.dart';
import 'package:sacdia_app/core/animations/staggered_list_animation.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_filter_chip.dart';

import 'package:sacdia_app/providers/catalogs_provider.dart';
import 'package:sacdia_app/features/auth/domain/utils/authorization_utils.dart';
import 'package:sacdia_app/features/auth/presentation/providers/acting_providers.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import '../../../members/presentation/providers/members_providers.dart';
import '../../../auth/domain/entities/pending_club_membership.dart';
import 'package:sacdia_app/core/config/route_access.dart';

import '../../domain/entities/activity.dart';
import '../providers/activities_providers.dart';
import '../widgets/activities_loading_skeleton.dart';
import '../widgets/activity_card.dart';
import 'activity_detail_view.dart';
import 'create_activity_view.dart';
import 'package:sacdia_app/core/widgets/sac_date_picker.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/widgets/sac_empty_state.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import '../../../../core/utils/extensions.dart' show AsyncValueExtensions;

/// Vista de lista de actividades - Estilo "Scout Vibrante"
///
/// Strip horizontal de fechas, chips de filtro por tipo,
/// ActivityCards rediseñadas con chip de tipo y metadata.
///
/// Cuando no se provee [clubId] explícitamente, la vista lo resuelve desde
/// [clubContextProvider] usando el contexto activo del usuario autenticado.
class ActivitiesListView extends ConsumerStatefulWidget {
  /// ID del club. Si es null, se resuelve desde [clubContextProvider].
  final int? clubId;

  /// ID del tipo de club usado para filtrar actividades en el backend
  /// (p.ej. 1 = Aventureros, 2 = Conquistadores, 3 = Guias Mayores).
  final int? clubTypeId;

  /// ID de la sección del club (club_sections).
  /// Si es null y clubId también es null, se resuelve desde [clubContextProvider].
  final int? clubSectionId;

  const ActivitiesListView({
    super.key,
    this.clubId,
    this.clubTypeId,
    this.clubSectionId,
  });

  @override
  ConsumerState<ActivitiesListView> createState() => _ActivitiesListViewState();
}

/// Cached year strip — shared across [_ActivitiesListViewState] instances so
/// rebuilding the view doesn't reallocate ~366 DateTime objects per mount.
List<DateTime>? _cachedYearDays;
int? _cachedYear;

List<DateTime> _yearDays(int year) {
  if (_cachedYearDays != null && _cachedYear == year) return _cachedYearDays!;
  final start = DateTime(year, 1, 1);
  final end = DateTime(year, 12, 31);
  final count = end.difference(start).inDays + 1;
  _cachedYearDays = List.generate(count, (i) => start.add(Duration(days: i)));
  _cachedYear = year;
  return _cachedYearDays!;
}

class _ActivitiesListDerivation {
  final List<Activity> filtered;
  final List<Object?> chronoItems;

  const _ActivitiesListDerivation({
    required this.filtered,
    required this.chronoItems,
  });
}

class _ActivitiesListViewState extends ConsumerState<ActivitiesListView> {
  bool _shouldScrollToToday = false;
  late final List<DateTime> _days;
  late final int _todayIndex;
  late final ScrollController _dateScrollController;
  late final ScrollController _chronoScrollController;
  late final ValueNotifier<int?> _selectedFilter;
  late final ValueNotifier<DateTime?> _selectedDate;
  late final ValueNotifier<bool> _isChronologicalView;
  late final ValueNotifier<DateTime> _visibleMonth;
  late DateFormat _monthFormatter;
  late DateFormat _dayHeaderFormatter;
  late DateFormat _daySemanticsFormatter;
  late DateFormat _weekdayFormatter;
  late DateFormat _dayNumberFormatter;
  final ValueNotifier<bool> _showTodayButton = ValueNotifier<bool>(false);

  List<Activity>? _cachedActivitiesSource;
  int? _cachedFilter;
  DateTime? _cachedSelectedDate;
  bool? _cachedChronologicalView;
  _ActivitiesListDerivation? _cachedDerivation;

  // M2: direction of the day change. Set while building, when the selected
  // day differs from the one the list was last built for.
  DateTime? _lastListDate;
  bool _slideFromRight = true;
  String? _slidingStamp;
  int? _lastFilter;
  bool _lastChrono = false;
  bool _listBuilt = false;

  // M1: list rows only stagger in the first moments of the screen. After the
  // timer fires, rows built later (day change, scroll back) appear at once.
  bool _animateListEntrance = true;
  Timer? _entranceTimer;

  static const double _dateItemWidth = 52.0;
  static const double _dateItemHorizontalMargin = 4.0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _days = _yearDays(now.year);
    _selectedFilter = ValueNotifier<int?>(null);
    _selectedDate = ValueNotifier<DateTime?>(
      DateTime(now.year, now.month, now.day),
    );
    _isChronologicalView = ValueNotifier<bool>(false);
    _visibleMonth = ValueNotifier<DateTime>(DateTime(now.year, now.month));
    _todayIndex = _days.indexWhere((d) => _isSameDay(d, now));
    _dateScrollController = ScrollController();
    _chronoScrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // DateFormat captures the locale at construction: rebuild on language change.
    final locale = context.locale.toString();
    _monthFormatter = DateFormat('MMMM yyyy', locale);
    _dayHeaderFormatter = DateFormat('EEEE, d MMM', locale);
    _daySemanticsFormatter = DateFormat('EEEE d MMMM', locale);
    _weekdayFormatter = DateFormat('EEE', locale);
    _dayNumberFormatter = DateFormat('d', locale);
  }

  @override
  void dispose() {
    _entranceTimer?.cancel();
    _dateScrollController.dispose();
    _chronoScrollController.dispose();
    _selectedFilter.dispose();
    _selectedDate.dispose();
    _isChronologicalView.dispose();
    _visibleMonth.dispose();
    _showTodayButton.dispose();
    super.dispose();
  }

  static const _entranceWindow = Duration(milliseconds: 800);

  /// M1: stagger for the first rows while the screen is entering.
  Widget _listEntrance(int index, Widget child) => SacEntrance(
        index: 3 + index,
        maxAnimated: _animateListEntrance ? 6 : 0,
        child: child,
      );

  PendingClubMembership? _pendingMembership() => ref.watch(
        authNotifierProvider.select((v) => v.value?.pendingClubMembership),
      );

  bool _canCreateActivities() {
    final authState = ref.read(authNotifierProvider);
    final user = authState.value;
    if (user == null) return false;
    return hasAnyPermission(user, const {'activities:create'});
  }

  double _offsetForIndex(int index) {
    const itemTotalWidth = _dateItemWidth + _dateItemHorizontalMargin * 2;
    final viewportWidth = _dateScrollController.hasClients
        ? _dateScrollController.position.viewportDimension
        : 334.0;
    final offset =
        index * itemTotalWidth - (viewportWidth / 2) + (itemTotalWidth / 2);
    return offset.clamp(0.0, double.infinity);
  }

  void _scrollToToday({bool animate = false}) {
    if (!_dateScrollController.hasClients) return;
    final offset = _offsetForIndex(_todayIndex);
    if (animate && !SacMotion.reduceMotionOf(context)) {
      _dateScrollController.animateTo(
        offset,
        duration: SacMotion.modal,
        curve: SacMotion.easeInOut,
      );
    } else {
      _dateScrollController.jumpTo(offset);
    }
  }

  void _scrollToIndex(int index, {bool animate = true}) {
    if (!_dateScrollController.hasClients) return;
    final offset = _offsetForIndex(index);
    if (animate && !SacMotion.reduceMotionOf(context)) {
      _dateScrollController.animateTo(
        offset,
        duration: SacMotion.modal,
        curve: SacMotion.easeInOut,
      );
    } else {
      _dateScrollController.jumpTo(offset);
    }
  }

  void _onDateStripScroll() {
    if (!_dateScrollController.hasClients) return;
    const itemTotalWidth = _dateItemWidth + _dateItemHorizontalMargin * 2;
    final scrollOffset = _dateScrollController.offset;
    final viewportWidth = _dateScrollController.position.viewportDimension;
    final centerOffset = scrollOffset + viewportWidth / 2;
    final centerIndex =
        (centerOffset / itemTotalWidth).round().clamp(0, _days.length - 1);
    final centeredDay = _days[centerIndex];
    final newMonth = DateTime(centeredDay.year, centeredDay.month);

    final todayOffset = _offsetForIndex(_todayIndex);
    final isAwayFromToday =
        (scrollOffset - todayOffset).abs() > itemTotalWidth * 1.5;

    if (newMonth != _visibleMonth.value) _visibleMonth.value = newMonth;
    if (isAwayFromToday != _showTodayButton.value) {
      _showTodayButton.value = isAwayFromToday;
    }
  }

  Future<void> _openDatePicker(BuildContext context) async {
    final now = DateTime.now();
    final yearStart = DateTime(now.year, 1, 1);
    final yearEnd = DateTime(now.year, 12, 31);
    final initial =
        _selectedDate.value ?? DateTime(now.year, now.month, now.day);

    final picked = await showSacDatePicker(
      context: context,
      initialDate: initial.isBefore(yearStart)
          ? yearStart
          : initial.isAfter(yearEnd)
              ? yearEnd
              : initial,
      firstDate: yearStart,
      lastDate: yearEnd,
      locale: const Locale('es'),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: SacAccent.of(context).color,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) _goToDay(picked);
  }

  /// Selects [date] in the calendar strip when it is inside the year.
  void _goToDay(DateTime date) {
    final pickedDay = DateTime(date.year, date.month, date.day);
    final idx = _days.indexWhere((d) => _isSameDay(d, pickedDay));
    if (idx < 0) return;
    _selectedDate.value = pickedDay;
    _scrollToIndex(idx);
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _capitalizeFirst(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  List<Object?> _buildChronoItems(List<Activity> activities) {
    final withDates = activities.where((a) => a.activityDate != null).toList()
      ..sort((a, b) => a.activityDate!.compareTo(b.activityDate!));
    final noDates = activities.where((a) => a.activityDate == null).toList();

    final items = <Object?>[];
    DateTime? lastDay;

    for (final a in withDates) {
      final local = a.activityDate!.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      if (lastDay == null || !_isSameDay(day, lastDay)) {
        items.add(day);
        lastDay = day;
      }
      items.add(a);
    }

    if (noDates.isNotEmpty) {
      items.add(null);
      items.addAll(noDates);
    }
    return items;
  }

  double _estimateTodayOffset(List<Object?> items) {
    const headerH = 52.0;
    const cardH = 156.0;
    const topPad = 8.0;
    double offset = topPad;
    final today = DateTime.now();
    for (final item in items) {
      if (item is DateTime) {
        if (_isSameDay(item, today)) break;
        if (item.isAfter(today)) break;
        offset += headerH;
      } else if (item != null) {
        offset += cardH;
      }
    }
    return offset;
  }

  _ActivitiesListDerivation _deriveActivities({
    required List<Activity> activities,
    required int? selectedFilter,
    required DateTime? selectedDate,
    required bool isChronologicalView,
  }) {
    final cached = _cachedDerivation;
    if (cached != null &&
        identical(_cachedActivitiesSource, activities) &&
        _cachedFilter == selectedFilter &&
        _cachedSelectedDate == selectedDate &&
        _cachedChronologicalView == isChronologicalView) {
      return cached;
    }

    var filtered = selectedFilter != null
        ? activities.where((a) => a.activityType == selectedFilter).toList()
        : List<Activity>.of(activities);

    if (!isChronologicalView && selectedDate != null) {
      final selectedDay = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
      );
      filtered = filtered.where((a) {
        if (a.activityDate == null) return false;
        final start = a.activityDate!.toLocal();
        final end = a.activityEndDate?.toLocal() ?? start;
        final startDay = DateTime(start.year, start.month, start.day);
        final endDay = DateTime(end.year, end.month, end.day);
        return !selectedDay.isBefore(startDay) && !selectedDay.isAfter(endDay);
      }).toList();
    }

    final derivation = _ActivitiesListDerivation(
      filtered: filtered,
      chronoItems:
          isChronologicalView ? _buildChronoItems(filtered) : const <Object?>[],
    );
    _cachedActivitiesSource = activities;
    _cachedFilter = selectedFilter;
    _cachedSelectedDate = selectedDate;
    _cachedChronologicalView = isChronologicalView;
    _cachedDerivation = derivation;
    return derivation;
  }

  String _dayLabel(DateTime date) {
    final today = DateTime.now();
    if (_isSameDay(date, today)) return 'activities.list.today_label'.tr();
    if (_isSameDay(date, today.subtract(const Duration(days: 1)))) {
      return 'activities.list.yesterday'.tr();
    }
    if (_isSameDay(date, today.add(const Duration(days: 1)))) {
      return 'activities.list.tomorrow'.tr();
    }
    return _capitalizeFirst(_dayHeaderFormatter.format(date));
  }

  Widget _buildActivitiesList({
    required AsyncValue<List<Activity>> activitiesAsync,
    required SacColors c,
    required DateTime today,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: _isChronologicalView,
      builder: (_, isChronologicalView, __) {
        return ValueListenableBuilder<int?>(
          valueListenable: _selectedFilter,
          builder: (_, selectedFilter, __) {
            return ValueListenableBuilder<DateTime?>(
              valueListenable: _selectedDate,
              builder: (_, selectedDate, __) {
                return activitiesAsync.when(
                  data: (activities) {
                    final derivation = _deriveActivities(
                      activities: activities,
                      selectedFilter: selectedFilter,
                      selectedDate: selectedDate,
                      isChronologicalView: isChronologicalView,
                    );
                    final filtered = derivation.filtered;
                    _entranceTimer ??= Timer(
                      _entranceWindow,
                      () => _animateListEntrance = false,
                    );

                    // M2: the day decides the direction the list slides in.
                    final dayStamp = selectedDate == null
                        ? ''
                        : '${selectedDate.year}-${selectedDate.month}-'
                            '${selectedDate.day}';
                    // Mode and filter changes keep the plain fade.
                    if (isChronologicalView || selectedFilter != _lastFilter) {
                      _slidingStamp = null;
                    }
                    // Any change after the first build ends the M1 entrance:
                    // rows built later appear at once.
                    if (_listBuilt &&
                        (selectedFilter != _lastFilter ||
                            selectedDate != _lastListDate ||
                            isChronologicalView != _lastChrono)) {
                      _animateListEntrance = false;
                    }
                    _listBuilt = true;
                    _lastChrono = isChronologicalView;
                    _lastFilter = selectedFilter;
                    final previousDate = _lastListDate;
                    if (selectedDate != previousDate) {
                      if (previousDate != null && selectedDate != null) {
                        _slideFromRight = selectedDate.isAfter(previousDate);
                        if (!isChronologicalView) _slidingStamp = dayStamp;
                      }
                      _lastListDate = selectedDate;
                    }

                    late final Widget content;
                    if (filtered.isEmpty) {
                      content = RefreshIndicator(
                        key: ValueKey(
                          isChronologicalView
                              ? 'empty-true'
                              : 'empty-false-$dayStamp',
                        ),
                        color: SacAccent.of(context).color,
                        onRefresh: () async {
                          ref.invalidate(clubActivitiesProvider);
                        },
                        child: SacEmptyState(
                          scrollable: true,
                          icon: HugeIcons.strokeRoundedCalendar04,
                          title: !isChronologicalView && selectedDate != null
                              ? 'activities.list.empty_this_day'.tr()
                              : selectedFilter != null
                                  ? 'activities.list.empty_this_type'.tr()
                                  : 'activities.list.empty_general'.tr(),
                        ),
                      );
                    } else if (isChronologicalView) {
                      final chronoItems = derivation.chronoItems;

                      if (_shouldScrollToToday) {
                        _shouldScrollToToday = false;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (_chronoScrollController.hasClients) {
                            final offset = _estimateTodayOffset(chronoItems);
                            final target = offset.clamp(
                              0.0,
                              _chronoScrollController.position.maxScrollExtent,
                            );
                            if (SacMotion.reduceMotionOf(context)) {
                              _chronoScrollController.jumpTo(target);
                            } else {
                              _chronoScrollController.animateTo(
                                target,
                                duration: SacMotion.modal,
                                curve: SacMotion.easeOut,
                              );
                            }
                          }
                        });
                      }

                      content = RefreshIndicator(
                        key: const ValueKey('chrono'),
                        color: SacAccent.of(context).color,
                        onRefresh: () async {
                          ref.invalidate(clubActivitiesProvider);
                        },
                        child: ListView.builder(
                          controller: _chronoScrollController,
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          itemCount: chronoItems.length,
                          itemBuilder: (context, index) {
                            final item = chronoItems[index];
                            if (item is DateTime) {
                              return _DayHeaderItem(
                                label: _dayLabel(item),
                                isToday: _isSameDay(item, today),
                              );
                            }
                            if (item == null) {
                              return _DayHeaderItem(
                                label: 'activities.list.no_date'.tr(),
                                isToday: false,
                              );
                            }
                            final activity = item as Activity;
                            return _listEntrance(
                              index,
                              ActivityCard(
                                activity: activity,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    SacSharedAxisRoute(
                                      builder: (context) => ActivityDetailView(
                                        activityId: activity.id,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      );
                    } else {
                      content = RefreshIndicator(
                        key: ValueKey('card-$dayStamp'),
                        color: SacAccent.of(context).color,
                        onRefresh: () async {
                          ref.invalidate(clubActivitiesProvider);
                        },
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final activity = filtered[index];
                            return _listEntrance(
                              index,
                              ActivityCard(
                                activity: activity,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    SacSharedAxisRoute(
                                      builder: (context) => ActivityDetailView(
                                        activityId: activity.id,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      );
                    }

                    final reduce = SacMotion.reduceMotionOf(context);
                    final slideNow = _slidingStamp == dayStamp;
                    final fromRight = _slideFromRight;
                    final width = MediaQuery.sizeOf(context).width;
                    return AnimatedSwitcher(
                      duration: reduce
                          ? SacMotion.reducedFade
                          : isChronologicalView
                              ? SacMotion.standard
                              : SacMotion.slide,
                      switchInCurve: SacMotion.easeOut,
                      switchOutCurve: SacMotion.easeOut,
                      transitionBuilder: (child, animation) {
                        final fade = FadeTransition(
                          opacity: animation,
                          child: child,
                        );
                        if (reduce) return fade;
                        // Only the incoming day slides; whatever leaves
                        // fades. The wrapper stays a SlideTransition (still at
                        // zero) so a rebuild never remounts the list.
                        final dx = (fromRight ? 1 : -1) *
                            SacMotion.slideOffset /
                            width;
                        return SlideTransition(
                          position: slideNow && child.key == content.key
                              ? Tween<Offset>(
                                  begin: Offset(dx, 0),
                                  end: Offset.zero,
                                ).animate(animation)
                              : const AlwaysStoppedAnimation(Offset.zero),
                          child: fade,
                        );
                      },
                      child: content,
                    );
                  },
                  loading: () => const ActivitiesLoadingSkeleton(),
                  error: (error, stack) => RefreshIndicator(
                    color: SacAccent.of(context).color,
                    onRefresh: () async {
                      ref.invalidate(clubActivitiesProvider);
                    },
                    child: SacErrorState(
                      scrollable: true,
                      title: isConnectivityError(error)
                          ? 'activities.list.offline_title'.tr()
                          : 'activities.list.error_load'.tr(),
                      message: userErrorMessage(error),
                      icon: isConnectivityError(error)
                          ? HugeIcons.strokeRoundedWifiOff01
                          : HugeIcons.strokeRoundedAlert02,
                      onRetry: () {
                        ref.invalidate(clubActivitiesProvider);
                      },
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Un tutor no tiene `agenda:read` sobre el menor: se dice, no se pide.
    final acting = ref.watch(actingDependentProvider);
    if (acting != null) {
      return Scaffold(
        backgroundColor: context.sac.background,
        body: SafeArea(
          child: SacEmptyState(
            icon: HugeIcons.strokeRoundedCalendar01,
            title: 'activities.list.acting_title'.tr(),
            body: 'activities.list.acting_body'.tr(),
          ),
        ),
      );
    }
    final clubCtxAsync = ref.watch(clubContextProvider);
    final resolvedClubId = widget.clubId ?? ref.watch(agendaClubIdProvider);
    final resolvedSectionId =
        widget.clubSectionId ?? clubCtxAsync.currentValue?.sectionId;
    final access = ref.watch(routeAccessProvider);

    final activitiesAsync = resolvedClubId != null
        ? ref.watch(clubActivitiesProvider(ClubActivitiesParams(
            clubId: resolvedClubId,
            clubTypeId: widget.clubTypeId,
          )))
        : const AsyncValue<List<Activity>>.loading();
    final activityTypesAsync = ref.watch(activityTypesProvider);
    final c = context.sac;
    final today = DateTime.now();

    // Sin club (ni cargando el contexto): no hay agenda que listar.
    if (resolvedClubId == null && !clubCtxAsync.isLoading) {
      return Scaffold(
        backgroundColor: c.background,
        body: SafeArea(child: _NoClubAgenda(pending: _pendingMembership())),
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            SacEntrance(
              index: 0,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: SacAccent.of(context).light,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
                      ),
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedCalendar01,
                        size: 22,
                        color: SacAccent.of(context).color,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'activities.list.title'.tr(),
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          ValueListenableBuilder<DateTime>(
                            valueListenable: _visibleMonth,
                            builder: (_, month, __) => Text(
                              _capitalizeFirst(
                                _monthFormatter.format(month),
                              ),
                              style: TextStyle(
                                fontSize: SacFontSize.bodyMedium,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (access.canManageActivities && _canCreateActivities())
                      Semantics(
                        label: 'activities.list.add'.tr(),
                        button: true,
                        child: Material(
                          color: c.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusSM),
                            side: BorderSide(color: c.border),
                          ),
                          child: SacInkWell(
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusSM),
                            onTap: () {
                              Navigator.push(
                                context,
                                SacSlideUpRoute(
                                  builder: (context) => CreateActivityView(
                                    clubId: resolvedClubId ?? 0,
                                    clubSectionId: resolvedSectionId ?? 0,
                                  ),
                                ),
                              ).then((created) {
                                // Si la actividad fue creada, refrescar la lista
                                if (created is DateTime && mounted) {
                                  ref.invalidate(clubActivitiesProvider);
                                  _goToDay(created);
                                }
                              });
                            },
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: 44,
                                minWidth: 44,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 9,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    HugeIcon(
                                      icon: HugeIcons.strokeRoundedAdd01,
                                      size: 20,
                                      color: c.textSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text('activities.list.add'.tr()),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<bool>(
                      valueListenable: _isChronologicalView,
                      builder: (_, isChronologicalView, __) {
                        return AnimatedContainer(
                          duration: SacMotion.reduceMotionOf(context)
                              ? Duration.zero
                              : SacMotion.standard,
                          decoration: BoxDecoration(
                            color: isChronologicalView
                                ? SacAccent.of(context).color
                                : c.surface,
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusSM),
                            border: Border.all(
                              color: isChronologicalView
                                  ? SacAccent.of(context).color
                                  : c.border,
                            ),
                            boxShadow: isChronologicalView
                                ? [
                                    BoxShadow(
                                      color: SacAccent.of(context)
                                          .color
                                          .withValues(alpha: 0.3),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    )
                                  ]
                                : null,
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: MergeSemantics(
                              child: SacInkWell(
                                borderRadius:
                                    BorderRadius.circular(AppTheme.radiusSM),
                                splashColor: isChronologicalView
                                    ? Colors.white.withValues(alpha: 0.2)
                                    : null,
                                onTap: () {
                                  final next = !_isChronologicalView.value;
                                  if (next) _shouldScrollToToday = true;
                                  _isChronologicalView.value = next;
                                },
                                child: Semantics(
                                  label: (isChronologicalView
                                          ? 'activities.list.show_calendar'
                                          : 'activities.list.show_list')
                                      .tr(),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 44,
                                      minWidth: 44,
                                    ),
                                    child: Center(
                                      child: HugeIcon(
                                        icon: isChronologicalView
                                            ? HugeIcons.strokeRoundedCalendar01
                                            : HugeIcons.strokeRoundedListView,
                                        size: 20,
                                        color: isChronologicalView
                                            ? Colors.white
                                            : c.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Date strip (solo en vista de tarjetas)
            SacEntrance(
              index: 1,
              child: ValueListenableBuilder<bool>(
                valueListenable: _isChronologicalView,
                builder: (_, isChronologicalView, __) {
                  return ClipRect(
                    child: AnimatedSize(
                      duration: SacMotion.reduceMotionOf(context)
                          ? SacMotion.reducedSize
                          : SacMotion.standard,
                      curve: SacMotion.easeInOut,
                      child: isChronologicalView
                          ? const SizedBox(height: 0)
                          : ValueListenableBuilder<DateTime?>(
                              valueListenable: _selectedDate,
                              builder: (_, selectedDate, __) {
                                return Column(
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          child: SizedBox(
                                            height: 76,
                                            child: NotificationListener<
                                                ScrollNotification>(
                                              onNotification: (notification) {
                                                if (notification
                                                        is ScrollUpdateNotification ||
                                                    notification
                                                        is ScrollEndNotification) {
                                                  _onDateStripScroll();
                                                }
                                                return false;
                                              },
                                              child: ListView.builder(
                                                controller:
                                                    _dateScrollController,
                                                scrollDirection:
                                                    Axis.horizontal,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 16,
                                                ),
                                                itemCount: _days.length,
                                                itemBuilder: (context, index) {
                                                  final day = _days[index];
                                                  final isToday =
                                                      _isSameDay(day, today);
                                                  final isSelected =
                                                      selectedDate != null &&
                                                          _isSameDay(
                                                            day,
                                                            selectedDate,
                                                          );

                                                  return Semantics(
                                                    label:
                                                        _daySemanticsFormatter
                                                            .format(day),
                                                    button: true,
                                                    selected: isSelected,
                                                    child: AnimatedContainer(
                                                      duration: SacMotion
                                                              .reduceMotionOf(
                                                        context,
                                                      )
                                                          ? Duration.zero
                                                          : SacMotion.standard,
                                                      width: 52,
                                                      margin: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 4,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: isSelected
                                                            ? SacAccent.of(
                                                                    context)
                                                                .color
                                                            : isToday
                                                                ? AppColors
                                                                    .primaryLight
                                                                : c.surface,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(
                                                          16,
                                                        ),
                                                        border: Border.all(
                                                          color: isToday &&
                                                                  !isSelected
                                                              ? SacAccent.of(
                                                                      context)
                                                                  .color
                                                                  .withValues(
                                                                    alpha: 0.35,
                                                                  )
                                                              : Colors
                                                                  .transparent,
                                                          width: 1.5,
                                                        ),
                                                        boxShadow: isSelected
                                                            ? [
                                                                BoxShadow(
                                                                  color: SacAccent.of(
                                                                          context)
                                                                      .color
                                                                      .withValues(
                                                                          alpha:
                                                                              0.28),
                                                                  blurRadius: 8,
                                                                  offset:
                                                                      const Offset(
                                                                    0,
                                                                    3,
                                                                  ),
                                                                )
                                                              ]
                                                            : null,
                                                      ),
                                                      child: Material(
                                                        color:
                                                            Colors.transparent,
                                                        child: SacInkWell(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(16),
                                                          splashColor:
                                                              isSelected
                                                                  ? Colors.white
                                                                      .withValues(
                                                                      alpha:
                                                                          0.2,
                                                                    )
                                                                  : null,
                                                          onTap: () {
                                                            _selectedDate
                                                                .value = day;
                                                          },
                                                          child: Column(
                                                            mainAxisAlignment:
                                                                MainAxisAlignment
                                                                    .center,
                                                            children: [
                                                              Text(
                                                                _weekdayFormatter
                                                                    .format(day)
                                                                    .substring(
                                                                      0,
                                                                      2,
                                                                    )
                                                                    .toUpperCase(),
                                                                style:
                                                                    TextStyle(
                                                                  fontSize:
                                                                      SacFontSize
                                                                          .caption,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: isSelected
                                                                      ? Colors.white.withValues(
                                                                          alpha:
                                                                              0.8,
                                                                        )
                                                                      : c.textTertiary,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                height: 4,
                                                              ),
                                                              Text(
                                                                _dayNumberFormatter
                                                                    .format(
                                                                        day),
                                                                style:
                                                                    TextStyle(
                                                                  fontSize:
                                                                      SacFontSize
                                                                          .headlineMedium,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  height: 1,
                                                                  color: isSelected
                                                                      ? Colors.white
                                                                      : isToday
                                                                          ? SacAccent.of(context).color
                                                                          : c.text,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 12),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              SizedBox(
                                                width: 44,
                                                height: 44,
                                                child: Material(
                                                  color: SacAccent.of(context)
                                                      .light,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            AppTheme.radiusSM),
                                                    side: BorderSide(
                                                      color:
                                                          SacAccent.of(context)
                                                              .color
                                                              .withValues(
                                                                alpha: 0.25,
                                                              ),
                                                    ),
                                                  ),
                                                  child: SacInkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            AppTheme.radiusSM),
                                                    onTap: () =>
                                                        _openDatePicker(
                                                            context),
                                                    child: Center(
                                                      child: HugeIcon(
                                                        icon: HugeIcons
                                                            .strokeRoundedCalendar02,
                                                        size: 20,
                                                        color: SacAccent.of(
                                                                context)
                                                            .color,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              ValueListenableBuilder<bool>(
                                                valueListenable:
                                                    _showTodayButton,
                                                builder: (_, show, __) {
                                                  if (!show) {
                                                    return const SizedBox
                                                        .shrink();
                                                  }
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      top: 4,
                                                    ),
                                                    child: SizedBox(
                                                      width: 60,
                                                      height: 44,
                                                      child: Material(
                                                        color: SacAccent.of(
                                                                context)
                                                            .color,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(
                                                          22,
                                                        ),
                                                        child: SacInkWell(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(22),
                                                          splashColor: Colors
                                                              .white
                                                              .withValues(
                                                            alpha: 0.2,
                                                          ),
                                                          onTap: () {
                                                            final now =
                                                                DateTime.now();
                                                            _selectedDate
                                                                    .value =
                                                                DateTime(
                                                              now.year,
                                                              now.month,
                                                              now.day,
                                                            );
                                                            _showTodayButton
                                                                .value = false;
                                                            _visibleMonth
                                                                    .value =
                                                                DateTime(
                                                              now.year,
                                                              now.month,
                                                            );
                                                            _scrollToToday(
                                                              animate: true,
                                                            );
                                                          },
                                                          child: Center(
                                                            child: Text(
                                                              'activities.list.today_label'
                                                                  .tr(),
                                                              style:
                                                                  const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize:
                                                                    SacFontSize
                                                                        .labelSmall,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                );
                              },
                            ),
                    ),
                  );
                },
              ),
            ),

            // Filter chips - cargados dinámicamente desde el catálogo
            SacEntrance(
              index: 2,
              child: SizedBox(
                height: SacFilterChip.barHeight,
                child: ValueListenableBuilder<int?>(
                  valueListenable: _selectedFilter,
                  builder: (_, selectedFilter, __) {
                    return activityTypesAsync.when(
                      loading: () => ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: 4,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, index) =>
                            _FilterChipSkeleton(c: c),
                      ),
                      error: (_, __) => ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        children: [
                          SacFilterChip(
                            label: 'activities.list.all_filter'.tr(),
                            selected: selectedFilter == null,
                            onTap: () => _selectedFilter.value = null,
                          ),
                        ],
                      ),
                      data: (types) {
                        final chips = <Widget>[
                          SacFilterChip(
                            label: 'activities.list.all_filter'.tr(),
                            selected: selectedFilter == null,
                            onTap: () => _selectedFilter.value = null,
                          ),
                          ...types.map(
                            (t) => SacFilterChip(
                              label: t.name,
                              selected: selectedFilter == t.activityTypeId,
                              onTap: () =>
                                  _selectedFilter.value = t.activityTypeId,
                            ),
                          ),
                        ];
                        return ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: chips.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) => chips[i],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Activities list
            Expanded(
              child: _buildActivitiesList(
                activitiesAsync: activitiesAsync,
                c: c,
                today: today,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Filter chip helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Sesión sin club activo. Con una solicitud de ingreso propia en revisión
/// (`pending_club_membership`, ausente en un servidor anterior) se distingue
/// «en revisión» de «sin club».
class _NoClubAgenda extends StatelessWidget {
  final PendingClubMembership? pending;

  const _NoClubAgenda({required this.pending});

  @override
  Widget build(BuildContext context) {
    final pending = this.pending;
    if (pending == null) {
      return SacEmptyState(
        key: const ValueKey('activities_no_club'),
        title: 'activities.list.no_club'.tr(),
        icon: HugeIcons.strokeRoundedCalendar01,
      );
    }
    final type = pending.clubTypeName;
    final hasType = type != null && type.isNotEmpty;
    return SacEmptyState(
      key: const ValueKey('activities_pending_membership'),
      title: 'activities.list.pending_title'.tr(),
      body: (hasType
              ? 'activities.list.pending_body'
              : 'activities.list.pending_body_no_type')
          .tr(namedArgs: {'club': pending.clubName, if (hasType) 'type': type}),
      icon: HugeIcons.strokeRoundedClock01,
    );
  }
}

class _FilterChipSkeleton extends StatelessWidget {
  final SacColors c;

  const _FilterChipSkeleton({required this.c});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.center,
      child: Container(
        width: 72,
        height: SacFilterChip.minHeight,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusLG),
          border: Border.all(color: c.border),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _DayHeaderItem extends StatelessWidget {
  final String label;
  final bool isToday;

  const _DayHeaderItem({required this.label, required this.isToday});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          if (isToday)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: SacAccent.of(context).color,
                borderRadius: BorderRadius.circular(AppTheme.radiusLG),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: SacFontSize.bodyMedium,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            )
          else
            Text(
              label,
              style: TextStyle(
                fontSize: SacFontSize.bodyMedium,
                fontWeight: FontWeight.w700,
                color: c.textSecondary,
              ),
            ),
          const SizedBox(width: 10),
          Expanded(child: Divider(color: c.divider, height: 1)),
        ],
      ),
    );
  }
}
