import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/widgets/sac_filter_chip.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/fixed_input_icon_slot.dart';
import 'package:sacdia_app/core/widgets/sac_sheet.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import '../../../../core/utils/app_logger.dart';
import '../../data/models/allergy_model.dart';
import '../providers/personal_info_providers.dart';
import '../../../profile/presentation/widgets/medico/medico_tokens.dart';
import '../../../profile/presentation/widgets/medico/medico_section_card.dart';
import '../../../profile/presentation/widgets/medico/medical_chip.dart';
import '../utils/health_selection_state.dart';
import '../widgets/other_health_entry.dart';
import 'package:sacdia_app/core/errors/user_error_message.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/utils/search_text.dart';
import '../widgets/health_entry_card.dart';

/// Redesigned view for managing user allergies.
/// - AppBar: back only, no refresh, no Save
/// - Pull-to-refresh on scroll
/// - MedicoSectionCard "Ya registradas (n)" for server items
/// - Available list EXCLUDES registered items
/// - None toggle ABOVE search
/// - Sticky footer with counter + Save CTA
class AllergiesSelectionView extends ConsumerStatefulWidget {
  const AllergiesSelectionView({super.key});

  @override
  ConsumerState<AllergiesSelectionView> createState() =>
      _AllergiesSelectionViewState();
}

class _AllergiesSelectionViewState
    extends ConsumerState<AllergiesSelectionView> {
  // ── Server state (seeded once) ──────────────────────────────────────────
  Set<int> _serverIds = {};
  bool _serverSeeded = false;

  /// Map id → severity for server-registered allergies (editable)
  final Map<int, AllergySeverity> _serverSeverityMap = {};

  /// Modified registered items (delta from server state)
  final Map<int, AllergySeverity> _modifiedRegistered = {};

  // ── Pending new selections ──────────────────────────────────────────────
  final Set<int> _selectedIds = {};
  final Map<int, AllergySeverity> _pendingSeverityMap = {};

  // ── UI state ────────────────────────────────────────────────────────────
  int? _expandedAvailableId;
  int? _expandedRegisteredId;
  bool _noneExplicit = false;
  bool _isSaving = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // ── GlobalKey for scroll-to ─────────────────────────────────────────────
  final Map<int, GlobalKey> _tileKeys = {};

  // ── «Otra» / «Otro»: entrada que la persona escribe ──────────────────────
  static const _i18nBase = 'post_registration.health.allergies';
  final OtherHealthDraft _other = OtherHealthDraft();
  int? _otherId;
  final GlobalKey _registeredKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(userAllergiesProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _other.dispose();
    super.dispose();
  }

  // ── Seeding ─────────────────────────────────────────────────────────────

  void _seedFromServer(List<AllergyModel> items) {
    if (_serverSeeded) return;
    _serverSeeded = true;
    _serverIds = items.map((a) => a.id).toSet();
    String? otherText;
    for (final a in items) {
      if (a.otherText != null) {
        _otherId = a.id;
        otherText = a.otherText;
      }
    }
    _other.seed(otherText);
    for (final a in items) {
      _serverSeverityMap[a.id] = a.severity;
    }
  }

  void _hydrateSavedNone(bool savedNone) {
    if (!savedNone ||
        _serverIds.isNotEmpty ||
        _noneExplicit ||
        _selectedIds.isNotEmpty ||
        _modifiedRegistered.isNotEmpty) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !savedNone ||
          _serverIds.isNotEmpty ||
          _noneExplicit ||
          _selectedIds.isNotEmpty ||
          _modifiedRegistered.isNotEmpty) {
        return;
      }
      setState(() => _noneExplicit = true);
    });
  }

  // ── Tone helpers ────────────────────────────────────────────────────────

  SeverityTone _toneForSeverity(AllergySeverity s) {
    switch (s) {
      case AllergySeverity.alta:
        return SeverityTone.rose;
      case AllergySeverity.media:
        return SeverityTone.amber;
      case AllergySeverity.leve:
        return SeverityTone.mint;
    }
  }

  AllergySeverity _severityFor(int id) =>
      _pendingSeverityMap[id] ?? AllergySeverity.leve;

  AllergySeverity _registeredSeverityFor(int id) =>
      _modifiedRegistered[id] ?? _serverSeverityMap[id] ?? AllergySeverity.leve;

  // ── Pending state helpers ───────────────────────────────────────────────

  bool get _hasPendingChanges {
    return hasHealthSelectionPendingChanges(
      noneExplicit: _noneExplicit,
      hasNewSelections: _selectedIds.isNotEmpty,
      hasModifiedRegistered: _modifiedRegistered.isNotEmpty,
    );
  }

  int get _pendingCount => _selectedIds.length + _modifiedRegistered.length;

  // ── None toggle ─────────────────────────────────────────────────────────

  Future<void> _handleNoneToggle(BuildContext context) async {
    if (_noneExplicit) {
      // Turn OFF — just re-enable
      setState(() => _noneExplicit = false);
      return;
    }

    // Turn ON
    if (_selectedIds.isNotEmpty) {
      final confirmed = await SacDialog.show(
        context,
        title: 'post_registration.health.allergies.no_allergies_confirm_title'
            .tr(),
        content:
            'post_registration.health.allergies.no_allergies_confirm_content'
                .tr(),
        confirmLabel: 'common.confirm'.tr(),
      );
      if (confirmed != true) return;
      setState(() {
        _selectedIds.clear();
        _other.reset();
        _pendingSeverityMap.clear();
        _expandedAvailableId = null;
        _noneExplicit = true;
      });
      return;
    }

    if (_serverIds.isNotEmpty) {
      final count = _serverIds.length;
      final confirmed = await SacDialog.show(
        context,
        title: 'post_registration.health.allergies.no_allergies_confirm_title'
            .tr(),
        content:
            'post_registration.health.allergies.no_allergies_destructive_content'
                .plural(count, name: 'count'),
        confirmLabel: 'common.confirm'.tr(),
        confirmIsDestructive: true,
      );
      if (confirmed != true) return;
    }

    setState(() {
      _selectedIds.clear();
      _pendingSeverityMap.clear();
      _expandedAvailableId = null;
      _noneExplicit = true;
    });
  }

  // ── Available list interactions ─────────────────────────────────────────

  void _handleAvailableTap(int id) {
    if (_noneExplicit) {
      // Only auto-toggle OFF if no server items
      if (_serverIds.isEmpty) {
        setState(() => _noneExplicit = false);
      }
      return;
    }

    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (id == _otherId) _other.reset();
        _pendingSeverityMap.remove(id);
        if (_expandedAvailableId == id) _expandedAvailableId = null;
      } else {
        _selectedIds.add(id);
        _expandedAvailableId = id;
        // Ensure a default severity is set
        _pendingSeverityMap[id] ??= AllergySeverity.leve;
      }
    });

    // Scroll to tile after frame
    if (_selectedIds.contains(id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final key = _tileKeys[id];
        if (key?.currentContext != null) {
          SacTopBar.revealBelowBar(
            key!.currentContext!,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  /// Toque en «Otra»: la elige, o suma lo buscado a lo que ya estaba escrito.
  void _handleOtherTap(int id, {required bool addsQuery}) {
    final registered = _serverIds.contains(id);
    if (_noneExplicit || (!registered && !_selectedIds.contains(id))) {
      if (!_noneExplicit && addsQuery) _other.add(_searchQuery);
      _handleAvailableTap(id);
      return;
    }
    if (!registered && !addsQuery) {
      _handleAvailableTap(id);
      return;
    }

    setState(() {
      if (addsQuery) _other.add(_searchQuery);
      if (registered) {
        if (addsQuery) _modifiedRegistered[id] = _registeredSeverityFor(id);
        _expandedRegisteredId = id;
        _searchController.clear();
        _searchQuery = '';
      } else {
        _expandedAvailableId = id;
      }
    });
    if (registered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _registeredKey.currentContext;
        if (target != null) SacTopBar.revealBelowBar(target);
      });
    }
  }

  /// Falso (y abre el campo) si «Otra» está elegida pero sin escribir.
  bool _otherIsWritten() {
    final id = _otherId;
    if (id == null || _noneExplicit || !_other.isEmpty) return true;
    final registered = _serverIds.contains(id);
    if (!registered && !_selectedIds.contains(id)) return true;
    setState(() {
      if (registered) {
        _expandedRegisteredId = id;
      } else {
        _expandedAvailableId = id;
      }
    });
    _other.showMissing();
    return false;
  }

  void _removeAvailable(int id) {
    setState(() {
      _selectedIds.remove(id);
      if (id == _otherId) _other.reset();
      _pendingSeverityMap.remove(id);
      if (_expandedAvailableId == id) _expandedAvailableId = null;
    });
  }

  // ── Registered chip interactions ─────────────────────────────────────────

  void _handleRegisteredChipTap(int id) {
    setState(() {
      _expandedRegisteredId = _expandedRegisteredId == id ? null : id;
    });
  }

  Future<void> _handleRegisteredLongPress(
    BuildContext context,
    int id,
    String name,
  ) async {
    final m = MedicoTokens.of(context);
    await showSacSheet<void>(
      context: context,
      backgroundColor: m.paper,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppTheme.radiusLG)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SacPressable(
                  listenOnly: true,
                  child: ListTile(
                    enableFeedback: false,
                    leading: HugeIcon(
                      icon: HugeIcons.strokeRoundedEdit02,
                      size: 22,
                      color: m.iconStrong,
                    ),
                    title: Text(
                      'post_registration.health.allergies.edit_chip_a11y'.tr(),
                      style: TextStyle(color: m.textPrimary),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      setState(() {
                        _expandedRegisteredId = id;
                      });
                    },
                  ),
                ),
                SacPressable(
                  listenOnly: true,
                  child: ListTile(
                    enableFeedback: false,
                    leading: HugeIcon(
                      icon: HugeIcons.strokeRoundedDelete02,
                      size: 22,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      'post_registration.health.allergies.remove_selection'
                          .tr(),
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      await _showDeleteConfirmation(context, id, name);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showDeleteConfirmation(
    BuildContext context,
    int allergyId,
    String allergyName,
  ) async {
    final confirmed = await SacDialog.show(
      context,
      title: 'post_registration.health.allergies.delete_dialog_title'.tr(),
      content: 'post_registration.health.allergies.delete_dialog_content'
          .tr(namedArgs: {'name': allergyName}),
      confirmLabel: 'common.delete'.tr(),
      confirmIsDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(userAllergiesProvider.notifier).deleteAllergy(allergyId);
        setState(() {
          _serverIds.remove(allergyId);
          if (allergyId == _otherId) _other.clear();
          _serverSeverityMap.remove(allergyId);
          _modifiedRegistered.remove(allergyId);
          if (_expandedRegisteredId == allergyId) _expandedRegisteredId = null;
        });
        if (context.mounted) {
          SacSnackBar.show(
              context, 'post_registration.health.allergies.delete_success'.tr(),
              isSuccess: true);
        }
      } catch (e) {
        AppLogger.e('Delete allergy error', tag: 'AllergiesView', error: e);
        if (context.mounted) {
          SacSnackBar.show(
              context,
              'post_registration.health.allergies.delete_error'
                  .tr(namedArgs: {'error': userErrorMessage(e)}),
              isError: true);
        }
      }
    }
  }

  // ── Pull-to-refresh ─────────────────────────────────────────────────────

  Future<void> _onRefresh() async {
    setState(() {
      _serverSeeded = false;
    });
    ref.read(allergiesCatalogProvider);
    await ref.read(userAllergiesProvider.notifier).refresh();
  }

  // ── Save ────────────────────────────────────────────────────────────────

  Future<void> _save(BuildContext context) async {
    if (_isSaving || !_hasPendingChanges) return;
    if (!_otherIsWritten()) return;

    setState(() {
      _isSaving = true;
    });

    try {
      // Build the final list:
      // - Registered items WITH modifications applied
      // - NEW selected items
      // - If noneExplicit, save empty list (deleteAll + saveAll([]))

      final List<AllergyEntry> entries = [];

      if (!_noneExplicit) {
        // Keep existing registered with possible modifications
        for (final id in _serverIds) {
          entries.add(AllergyEntry(
            id: id,
            severity: _registeredSeverityFor(id),
            otherText: id == _otherId ? _other.text : null,
          ));
        }
        // Add new selections
        for (final id in _selectedIds) {
          entries.add(AllergyEntry(
            id: id,
            severity: _severityFor(id),
            otherText: id == _otherId ? _other.text : null,
          ));
        }
      }
      // If noneExplicit → entries is empty → saveAll([]) clears everything

      await ref.read(userAllergiesProvider.notifier).saveAll(entries);

      // Re-seed from updated server state
      final updated = ref.read(userAllergiesProvider).value ?? [];
      ref.read(selectedAllergiesProvider.notifier).state =
          updated.map((a) => a.id).toList();
      setState(() {
        _serverSeeded = false;
        _selectedIds.clear();
        _pendingSeverityMap.clear();
        _modifiedRegistered.clear();
        _expandedAvailableId = null;
        _expandedRegisteredId = null;
        _isSaving = false;
        _noneExplicit = false;
      });
      _seedFromServer(updated);

      if (context.mounted) {
        SacSnackBar.show(
            context, 'post_registration.health.allergies.save_success'.tr(),
            isSuccess: true);
        await Future.delayed(const Duration(milliseconds: 300));
        if (context.mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      AppLogger.e('Save allergies error', tag: 'AllergiesView', error: e);
      setState(() {
        _isSaving = false;
      });
      if (context.mounted) {
        SacSnackBar.show(context, 'common.save_error_retry'.tr(),
            isError: true,
            action: SnackBarAction(
              label: 'common.retry'.tr(),
              textColor: Colors.white,
              onPressed: () => _save(context),
            ));
      }
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Seed once when user allergies arrive
    ref.listen<AsyncValue<List<AllergyModel>>>(
      userAllergiesProvider,
      (prev, next) {
        // Riverpod 2.6 `.value` rethrew an error that has no previous value
        // (reaching the global error handler, with nothing seeded). Riverpod 3
        // returns null instead, so the rethrow is kept explicit here. It must
        // be the original error: `requireValue` wraps it in a ProviderException,
        // which the container's error handler silences.
        if (next.hasError && !next.hasValue) {
          Error.throwWithStackTrace(next.error!, next.stackTrace!);
        }
        final seed = next.value;
        if (seed != null && !_serverSeeded) {
          _seedFromServer(seed);
          // Also init selectedIds provider for backwards compat
          ref.read(selectedAllergiesProvider.notifier).state =
              seed.map((a) => a.id).toList();
        }
      },
    );

    final catalogAsync = ref.watch(allergiesCatalogProvider);
    final userAsync = ref.watch(userAllergiesProvider);
    final savedNone =
        ref.watch(healthNoneStateProvider).value?.allergies ?? false;
    _hydrateSavedNone(savedNone);
    final m = MedicoTokens.of(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: m.canvas,
      appBar: SacTopBar(
          title: 'post_registration.health.allergies.title'.tr(),
          frosted: true),
      body: SacFrostedVeil(
        child: Builder(
          builder: (context) => catalogAsync.when(
            loading: () => const Center(child: SacLoading()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedAlert02,
                      size: 48,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'post_registration.health.allergies.load_error'
                          .tr(namedArgs: {'error': userErrorMessage(error)}),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    SacButton(
                      text: 'common.retry'.tr(),
                      icon: HugeIcons.strokeRoundedRefresh,
                      variant: SacButtonVariant.primary,
                      fullWidth: false,
                      onPressed: () => ref.refresh(allergiesCatalogProvider),
                    ),
                  ],
                ),
              ),
            ),
            data: (catalog) {
              final serverItems = userAsync.value ?? [];
              if (!_serverSeeded && serverItems.isNotEmpty) {
                _seedFromServer(serverItems);
              }

              // Available = catalog minus server-registered
              final matches = catalog
                  .where((item) => !item.isOther)
                  .where((item) => !_serverIds.contains(item.id))
                  .where((item) => matchesSearch(item.name, _searchQuery))
                  .toList();
              // «Otra» siempre al final y visible: es la salida cuando la
              // búsqueda no encuentra nada.
              final others = catalog.where((item) => item.isOther);
              if (others.isNotEmpty) _otherId = others.first.id;
              final available = [...matches, ...others];
              final otherAddsQuery =
                  matches.isEmpty && _other.lacks(_searchQuery);

              return Column(
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      color: SacAccent.of(context).color,
                      onRefresh: _onRefresh,
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverToBoxAdapter(
                              child: SizedBox(
                                  height: SacTopBar.frostedInset(context))),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // ── Info banner ──────────────────────────
                                  _InfoBanner(
                                    text:
                                        'post_registration.health.allergies.info_text'
                                            .tr(),
                                    bgColor: m.roseSoft,
                                    fgColor: m.roseInk,
                                    iconWidget: HugeIcon(
                                      icon: HugeIcons.strokeRoundedFirstAidKit,
                                      size: 16,
                                      color: m.roseFg,
                                    ),
                                  ),

                                  const SizedBox(height: 12),

                                  // ── Ya registradas ───────────────────────
                                  if (userAsync.isLoading)
                                    const Center(child: SacLoading())
                                  else if (_serverIds.isNotEmpty) ...[
                                    MedicoSectionCard(
                                      dense: true,
                                      iconWidget: HugeIcon(
                                        icon:
                                            HugeIcons.strokeRoundedFirstAidKit,
                                        size: 20,
                                        color: m.roseFg,
                                      ),
                                      iconBg: m.roseSoft,
                                      title: _registeredTitle(
                                          context, _serverIds.length),
                                      child: _RegisteredChipsSection(
                                        key: _registeredKey,
                                        otherId: _otherId,
                                        otherField: OtherHealthField(
                                          i18nBase: _i18nBase,
                                          draft: _other,
                                          onChanged: () => setState(() {
                                            final id = _otherId;
                                            if (id != null) {
                                              _modifiedRegistered[id] =
                                                  _registeredSeverityFor(id);
                                            }
                                          }),
                                        ),
                                        serverItems: serverItems,
                                        expandedId: _expandedRegisteredId,
                                        modifiedMap: _modifiedRegistered,
                                        serverSeverityMap: _serverSeverityMap,
                                        onChipTap: _handleRegisteredChipTap,
                                        onChipLongPress: (id, name) =>
                                            _handleRegisteredLongPress(
                                                context, id, name),
                                        onSeverityChange: (id, sev) {
                                          setState(() =>
                                              _modifiedRegistered[id] = sev);
                                        },
                                        onRemove: (id, name) =>
                                            _showDeleteConfirmation(
                                                context, id, name),
                                        toneForSeverity: _toneForSeverity,
                                        registeredSeverityFor:
                                            _registeredSeverityFor,
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 14),

                                  // ── "Agregar nuevas" label ────────────────
                                  Text(
                                    'post_registration.health.allergies.add_new_section'
                                        .tr(),
                                    style: TextStyle(
                                      fontSize: SacFontSize.headlineSmall,
                                      fontWeight: FontWeight.w800,
                                      color: m.iconMuted,
                                    ),
                                  ),

                                  const SizedBox(height: 8),

                                  // ── Search bar ───────────────────────────
                                  TextField(
                                    controller: _searchController,
                                    onChanged: (v) =>
                                        setState(() => _searchQuery = v),
                                    style: TextStyle(
                                      fontSize: SacFontSize.titleMedium,
                                      fontWeight: FontWeight.w500,
                                      color: m.textPrimary,
                                    ),
                                    decoration: InputDecoration(
                                      hintText:
                                          'post_registration.health.allergies.search_hint'
                                              .tr(),
                                      hintStyle: TextStyle(
                                          color: m.textSecondary,
                                          fontSize: SacFontSize.titleMedium),
                                      prefixIconConstraints:
                                          FixedInputIconSlot.constraints,
                                      prefixIcon: FixedInputIconSlot(
                                        icon: HugeIcons.strokeRoundedSearch01,
                                        iconSize: 22,
                                        color: m.textSecondary,
                                      ),
                                      suffixIcon: _searchQuery.isNotEmpty
                                          ? SacPressable(
                                              listenOnly: true,
                                              child: IconButton(
                                                enableFeedback: false,
                                                icon: HugeIcon(
                                                  icon: HugeIcons
                                                      .strokeRoundedCancel01,
                                                  size: 20,
                                                  color: m.textSecondary,
                                                ),
                                                onPressed: () => setState(() {
                                                  _searchController.clear();
                                                  _searchQuery = '';
                                                }),
                                              ),
                                            )
                                          : null,
                                      filled: true,
                                      fillColor: m.controlBg,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 16, vertical: 14),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                            AppTheme.radiusSM),
                                        borderSide: BorderSide.none,
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                            AppTheme.radiusSM),
                                        borderSide: BorderSide(
                                            color: SacAccent.of(context).color,
                                            width: 1.5),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                            AppTheme.radiusSM),
                                        borderSide: BorderSide.none,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 12),

                                  // ── None toggle ──────────────────────────
                                  _NoneToggleCard(
                                    isActive: _noneExplicit,
                                    label:
                                        'post_registration.health.allergies.no_allergies_toggle_label'
                                            .tr(),
                                    helper:
                                        'post_registration.health.allergies.no_allergies_toggle_helper'
                                            .tr(),
                                    onTap: () => _handleNoneToggle(context),
                                  ),

                                  const SizedBox(height: 12),
                                ],
                              ),
                            ),
                          ),

                          // ── Available list ────────────────────────────────
                          if (_noneExplicit)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                child: Opacity(
                                  opacity: 0.4,
                                  child: IgnorePointer(
                                    child: Text(
                                      'post_registration.health.allergies.none_active_caption'
                                          .tr(),
                                      style: TextStyle(
                                        fontSize: SacFontSize.bodyMedium,
                                        color: m.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else if (available.isEmpty && _searchQuery.isNotEmpty)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 48),
                                child: Column(
                                  children: [
                                    HugeIcon(
                                      icon: HugeIcons.strokeRoundedSearchRemove,
                                      size: 64,
                                      color: m.iconMuted.withValues(alpha: 0.6),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'common.no_results'.tr(),
                                      style: TextStyle(color: m.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  if (index >= available.length) return null;
                                  final item = available[index];
                                  final isSelected =
                                      _selectedIds.contains(item.id);
                                  final isExpanded =
                                      _expandedAvailableId == item.id;

                                  final String title;
                                  if (!item.isOther) {
                                    title = item.name;
                                  } else if (otherAddsQuery) {
                                    title = '$_i18nBase.other_add'.tr(
                                        namedArgs: {
                                          'text': _searchQuery.trim()
                                        });
                                  } else if (isSelected && !_other.isEmpty) {
                                    title = _other.text;
                                  } else {
                                    title = '$_i18nBase.other_label'.tr();
                                  }

                                  _tileKeys[item.id] ??= GlobalKey();

                                  return HealthEntryCard(
                                    key: _tileKeys[item.id],
                                    name: title,
                                    subtitle: item.isOther && !isSelected
                                        ? '$_i18nBase.other_helper'.tr()
                                        : null,
                                    isSelected: isSelected,
                                    isExpanded: isExpanded,
                                    onTap: () => item.isOther
                                        ? _handleOtherTap(item.id,
                                            addsQuery: otherAddsQuery)
                                        : _handleAvailableTap(item.id),
                                    editor: [
                                      if (item.isOther)
                                        OtherHealthField(
                                          i18nBase: _i18nBase,
                                          draft: _other,
                                          onChanged: () => setState(() {}),
                                        ),
                                      _SeverityPicker(
                                        selected: _severityFor(item.id),
                                        toneFor: _toneForSeverity,
                                        onChanged: (sev) => setState(() =>
                                            _pendingSeverityMap[item.id] = sev),
                                      ),
                                    ],
                                    removeLabel:
                                        '$_i18nBase.remove_selection'.tr(),
                                    onRemove: () => _removeAvailable(item.id),
                                  );
                                },
                                childCount: available.length,
                              ),
                            ),

                          const SliverToBoxAdapter(child: SizedBox(height: 8)),
                        ],
                      ),
                    ),
                  ),

                  // ── Sticky footer ────────────────────────────────────────
                  _StickyFooter(
                    registeredCount: _serverIds.length,
                    pendingCount: _pendingCount,
                    isSaving: _isSaving,
                    canSave: _hasPendingChanges,
                    onSave: () => _save(context),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _registeredTitle(BuildContext context, int count) {
    if (count == 1) {
      return 'post_registration.health.allergies.registered_count_one'.tr();
    }
    return 'post_registration.health.allergies.registered_count'
        .tr(namedArgs: {'count': '$count'});
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Registered chips section (inside MedicoSectionCard)
// ─────────────────────────────────────────────────────────────────────────────

class _RegisteredChipsSection extends StatelessWidget {
  final List<AllergyModel> serverItems;
  final int? otherId;
  final Widget otherField;
  final int? expandedId;
  final Map<int, AllergySeverity> modifiedMap;
  final Map<int, AllergySeverity> serverSeverityMap;
  final void Function(int id) onChipTap;
  final void Function(int id, String name) onChipLongPress;
  final void Function(int id, AllergySeverity sev) onSeverityChange;
  final void Function(int id, String name) onRemove;
  final SeverityTone Function(AllergySeverity) toneForSeverity;
  final AllergySeverity Function(int) registeredSeverityFor;

  const _RegisteredChipsSection({
    super.key,
    required this.otherId,
    required this.otherField,
    required this.serverItems,
    required this.expandedId,
    required this.modifiedMap,
    required this.serverSeverityMap,
    required this.onChipTap,
    required this.onChipLongPress,
    required this.onSeverityChange,
    required this.onRemove,
    required this.toneForSeverity,
    required this.registeredSeverityFor,
  });

  @override
  Widget build(BuildContext context) {
    AllergyModel? expandedItem;
    for (final item in serverItems) {
      if (item.id == expandedId) {
        expandedItem = item;
        break;
      }
    }
    final expanded = expandedItem;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: serverItems.map((item) {
            final sev = registeredSeverityFor(item.id);
            final tone = toneForSeverity(sev);

            return GestureDetector(
              onTap: () => onChipTap(item.id),
              onLongPress: () => onChipLongPress(item.id, item.name),
              child: Semantics(
                label:
                    '${item.name}, ${sev.i18nKey.tr()}, ${tr('post_registration.health.allergies.edit_chip_a11y')}',
                button: true,
                child: MedicalChip(
                  label: item.name,
                  tone: tone,
                  sub: sev.i18nKey.tr(),
                ),
              ),
            );
          }).toList(),
        ),
        if (expanded != null) ...[
          const SizedBox(height: 8),
          if (expanded.id == otherId) ...[
            otherField,
            const SizedBox(height: 12),
          ],
          _SeverityPicker(
            selected: registeredSeverityFor(expanded.id),
            toneFor: toneForSeverity,
            onChanged: (s) => onSeverityChange(expanded.id, s),
          ),
          const SizedBox(height: 4),
          Center(
            child: SacButton.text(
              text:
                  'post_registration.health.allergies.delete_dialog_title'.tr(),
              icon: HugeIcons.strokeRoundedDelete02,
              color: Theme.of(context).colorScheme.error,
              onPressed: () => onRemove(expanded.id, expanded.name),
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Severity picker
// ─────────────────────────────────────────────────────────────────────────────

class _SeverityPicker extends StatelessWidget {
  final AllergySeverity selected;
  final SeverityTone Function(AllergySeverity) toneFor;
  final ValueChanged<AllergySeverity> onChanged;

  const _SeverityPicker({
    required this.selected,
    required this.toneFor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final m = MedicoTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'post_registration.allergies.severity_label'.tr(),
          style: TextStyle(
            fontSize: SacFontSize.bodyMedium,
            fontWeight: FontWeight.w600,
            color: m.textPrimary,
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final severity in AllergySeverity.values)
              SacFilterChip(
                label: severity.i18nKey.tr(),
                selected: severity == selected,
                variant: SacFilterChipVariant.quiet,
                accentBackground: severity == selected
                    ? m.toneFor(toneFor(severity)).bg
                    : null,
                accentForeground: severity == selected
                    ? m.toneFor(toneFor(severity)).fg
                    : null,
                onTap: () => onChanged(severity),
              ),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Info banner
// ─────────────────────────────────────────────────────────────────────────────

class _InfoBanner extends StatelessWidget {
  final String text;
  final Color bgColor;
  final Color fgColor;
  final Widget iconWidget;

  const _InfoBanner({
    required this.text,
    required this.bgColor,
    required this.fgColor,
    required this.iconWidget,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          iconWidget,
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: SacFontSize.bodySmall,
                color: fgColor,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// None toggle card
// ─────────────────────────────────────────────────────────────────────────────

class _NoneToggleCard extends StatelessWidget {
  final bool isActive;
  final String label;
  final String helper;
  final VoidCallback onTap;

  const _NoneToggleCard({
    required this.isActive,
    required this.label,
    required this.helper,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final m = MedicoTokens.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isActive ? m.mintSoft : m.paper,
          borderRadius: BorderRadius.circular(AppTheme.radiusSM),
          border: Border.all(
            color: isActive ? m.mintFg : m.border,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: SacFontSize.titleSmall,
                      fontWeight: FontWeight.w600,
                      color: m.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    helper,
                    style: TextStyle(
                      fontSize: SacFontSize.bodySmall,
                      color: m.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            SacPressable(
              listenOnly: true,
              child: Switch(
                value: isActive,
                onChanged: (_) => onTap(),
                activeThumbColor: m.paper,
                activeTrackColor: m.mintInk,
                inactiveThumbColor: m.paper,
                inactiveTrackColor: m.iconMuted.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sticky footer
// ─────────────────────────────────────────────────────────────────────────────

class _StickyFooter extends StatelessWidget {
  final int registeredCount;
  final int pendingCount;
  final bool isSaving;
  final bool canSave;
  final VoidCallback onSave;

  const _StickyFooter({
    required this.registeredCount,
    required this.pendingCount,
    required this.isSaving,
    required this.canSave,
    required this.onSave,
  });

  String _counterText() {
    if (pendingCount == 0) {
      return 'common.no_pending_changes'.plural(registeredCount, name: 'count');
    }
    if (pendingCount == 1) {
      return 'common.pending_changes_one'
          .tr(namedArgs: {'registered': '$registeredCount'});
    }
    return 'common.pending_changes_other'.tr(namedArgs: {
      'registered': '$registeredCount',
      'pending': '$pendingCount'
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = MedicoTokens.of(context);
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: 12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: m.paper,
        border: Border(top: BorderSide(color: m.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _counterText(),
              style: TextStyle(
                fontSize: SacFontSize.bodyMedium,
                fontWeight: FontWeight.w500,
                color: m.iconMuted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SacButton(
            text: 'common.save'.tr(),
            variant: SacButtonVariant.primary,
            fullWidth: false,
            isLoading: isSaving,
            onPressed: canSave && !isSaving ? onSave : null,
          ),
        ],
      ),
    );
  }
}
