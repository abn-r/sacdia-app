import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/core/widgets/fixed_input_icon_slot.dart';
import 'package:sacdia_app/core/widgets/sac_sheet.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import '../../../../core/utils/app_logger.dart';
import '../../data/models/medicine_model.dart';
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

/// Redesigned view for managing user medicines.
/// Mint tone. Inline dose editor. None toggle above search.
class MedicinesSelectionView extends ConsumerStatefulWidget {
  const MedicinesSelectionView({super.key});

  @override
  ConsumerState<MedicinesSelectionView> createState() =>
      _MedicinesSelectionViewState();
}

class _MedicinesSelectionViewState
    extends ConsumerState<MedicinesSelectionView> {
  // ── Server state ─────────────────────────────────────────────────────────
  Set<int> _serverIds = {};
  bool _serverSeeded = false;
  final Map<int, String?> _serverDoseMap = {};
  final Map<int, String?> _modifiedRegistered = {};

  // ── Pending new ──────────────────────────────────────────────────────────
  final Set<int> _selectedIds = {};
  final Map<int, String?> _pendingDoseMap = {};

  // ── UI state ─────────────────────────────────────────────────────────────
  int? _expandedAvailableId;
  int? _expandedRegisteredId;
  bool _noneExplicit = false;
  bool _isSaving = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Map<int, GlobalKey> _tileKeys = {};

  // ── «Otra» / «Otro»: entrada que la persona escribe ──────────────────────
  static const _i18nBase = 'post_registration.health.medicines';
  final OtherHealthDraft _other = OtherHealthDraft();
  int? _otherId;
  final GlobalKey _registeredKey = GlobalKey();

  final Map<int, TextEditingController> _availableDoseControllers = {};
  final Map<int, TextEditingController> _registeredDoseControllers = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(userMedicinesProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _other.dispose();
    for (final c in _availableDoseControllers.values) {
      c.dispose();
    }
    for (final c in _registeredDoseControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ── Seeding ──────────────────────────────────────────────────────────────

  void _seedFromServer(List<MedicineModel> items) {
    if (_serverSeeded) return;
    _serverSeeded = true;
    _serverIds = items.map((m) => m.id).toSet();
    String? otherText;
    for (final m in items) {
      if (m.otherText != null) {
        _otherId = m.id;
        otherText = m.otherText;
      }
    }
    _other.seed(otherText);
    for (final m in items) {
      _serverDoseMap[m.id] = m.dose;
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

  // ── Helpers ──────────────────────────────────────────────────────────────

  String? _doseFor(int id) => _pendingDoseMap[id];
  String? _registeredDoseFor(int id) => _modifiedRegistered.containsKey(id)
      ? _modifiedRegistered[id]
      : _serverDoseMap[id];

  bool get _hasPendingChanges {
    return hasHealthSelectionPendingChanges(
      noneExplicit: _noneExplicit,
      hasNewSelections: _selectedIds.isNotEmpty,
      hasModifiedRegistered: _modifiedRegistered.isNotEmpty,
    );
  }

  int get _pendingCount => _selectedIds.length + _modifiedRegistered.length;

  TextEditingController _availableControllerFor(int id) {
    return _availableDoseControllers.putIfAbsent(
      id,
      () => TextEditingController(text: _pendingDoseMap[id] ?? ''),
    );
  }

  TextEditingController _registeredControllerFor(int id) {
    return _registeredDoseControllers.putIfAbsent(
      id,
      () => TextEditingController(text: _registeredDoseFor(id) ?? ''),
    );
  }

  // ── None toggle ───────────────────────────────────────────────────────────

  Future<void> _handleNoneToggle(BuildContext context) async {
    if (_noneExplicit) {
      setState(() => _noneExplicit = false);
      return;
    }

    if (_selectedIds.isNotEmpty) {
      final confirmed = await SacDialog.show(
        context,
        title: 'post_registration.health.medicines.no_medicines_confirm_title'
            .tr(),
        content:
            'post_registration.health.medicines.no_medicines_confirm_content'
                .tr(),
        confirmLabel: 'common.confirm'.tr(),
      );
      if (confirmed != true) return;
      setState(() {
        _selectedIds.clear();
        _other.reset();
        _pendingDoseMap.clear();
        _expandedAvailableId = null;
        _noneExplicit = true;
      });
      return;
    }

    if (_serverIds.isNotEmpty) {
      final count = _serverIds.length;
      final confirmed = await SacDialog.show(
        context,
        title: 'post_registration.health.medicines.no_medicines_confirm_title'
            .tr(),
        content:
            'post_registration.health.medicines.no_medicines_destructive_content'
                .plural(count, name: 'count'),
        confirmLabel: 'common.confirm'.tr(),
        confirmIsDestructive: true,
      );
      if (confirmed != true) return;
    }

    setState(() {
      _selectedIds.clear();
      _pendingDoseMap.clear();
      _expandedAvailableId = null;
      _noneExplicit = true;
    });
  }

  // ── Available list ────────────────────────────────────────────────────────

  void _handleAvailableTap(int id) {
    if (_noneExplicit) {
      if (_serverIds.isEmpty) setState(() => _noneExplicit = false);
      return;
    }

    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (id == _otherId) _other.reset();
        _pendingDoseMap.remove(id);
        _availableDoseControllers[id]?.dispose();
        _availableDoseControllers.remove(id);
        if (_expandedAvailableId == id) _expandedAvailableId = null;
      } else {
        _selectedIds.add(id);
        _expandedAvailableId = id;
      }
    });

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
        if (addsQuery) _modifiedRegistered[id] = _registeredDoseFor(id);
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
      _pendingDoseMap.remove(id);
      _availableDoseControllers[id]?.dispose();
      _availableDoseControllers.remove(id);
      if (_expandedAvailableId == id) _expandedAvailableId = null;
    });
  }

  // ── Registered ────────────────────────────────────────────────────────────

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
                      'post_registration.health.medicines.edit_chip_a11y'.tr(),
                      style: TextStyle(color: m.textPrimary),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      setState(() => _expandedRegisteredId = id);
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
                      'post_registration.health.medicines.remove_selection'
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
    int medicineId,
    String medicineName,
  ) async {
    final confirmed = await SacDialog.show(
      context,
      title: 'post_registration.health.medicines.delete_dialog_title'.tr(),
      content: 'post_registration.health.medicines.delete_dialog_content'
          .tr(namedArgs: {'name': medicineName}),
      confirmLabel: 'common.delete'.tr(),
      confirmIsDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref
            .read(userMedicinesProvider.notifier)
            .deleteMedicine(medicineId);
        setState(() {
          _serverIds.remove(medicineId);
          if (medicineId == _otherId) _other.clear();
          _serverDoseMap.remove(medicineId);
          _modifiedRegistered.remove(medicineId);
          _registeredDoseControllers[medicineId]?.dispose();
          _registeredDoseControllers.remove(medicineId);
          if (_expandedRegisteredId == medicineId) _expandedRegisteredId = null;
        });
        if (context.mounted) {
          SacSnackBar.show(
              context, 'post_registration.health.medicines.delete_success'.tr(),
              isSuccess: true);
        }
      } catch (e) {
        AppLogger.e('Delete medicine error', tag: 'MedicinesView', error: e);
        if (context.mounted) {
          SacSnackBar.show(
              context,
              'post_registration.health.medicines.delete_error'
                  .tr(namedArgs: {'error': userErrorMessage(e)}),
              isError: true);
        }
      }
    }
  }

  // ── Pull-to-refresh ───────────────────────────────────────────────────────

  Future<void> _onRefresh() async {
    setState(() => _serverSeeded = false);
    await ref.read(userMedicinesProvider.notifier).refresh();
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save(BuildContext context) async {
    if (_isSaving || !_hasPendingChanges) return;
    if (!_otherIsWritten()) return;

    setState(() => _isSaving = true);

    try {
      final List<MedicineEntry> entries = [];

      if (!_noneExplicit) {
        for (final id in _serverIds) {
          entries.add(MedicineEntry(
            id: id,
            dose: _registeredDoseFor(id),
            otherText: id == _otherId ? _other.text : null,
          ));
        }
        for (final id in _selectedIds) {
          entries.add(MedicineEntry(
            id: id,
            dose: _doseFor(id),
            otherText: id == _otherId ? _other.text : null,
          ));
        }
      }

      await ref.read(userMedicinesProvider.notifier).saveAll(entries);

      final updated = ref.read(userMedicinesProvider).value ?? [];
      ref.read(selectedMedicinesProvider.notifier).state =
          updated.map((m) => m.id).toList();
      setState(() {
        _serverSeeded = false;
        _selectedIds.clear();
        _pendingDoseMap.clear();
        _modifiedRegistered.clear();
        _expandedAvailableId = null;
        _expandedRegisteredId = null;
        _isSaving = false;
        _noneExplicit = false;
        for (final c in _availableDoseControllers.values) {
          c.dispose();
        }
        _availableDoseControllers.clear();
        for (final c in _registeredDoseControllers.values) {
          c.dispose();
        }
        _registeredDoseControllers.clear();
      });
      _seedFromServer(updated);

      if (context.mounted) {
        SacSnackBar.show(
            context, 'post_registration.health.medicines.save_success'.tr(),
            isSuccess: true);
        await Future.delayed(const Duration(milliseconds: 300));
        if (context.mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      AppLogger.e('Save medicines error', tag: 'MedicinesView', error: e);
      setState(() => _isSaving = false);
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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<MedicineModel>>>(
      userMedicinesProvider,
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
          ref.read(selectedMedicinesProvider.notifier).state =
              seed.map((m) => m.id).toList();
        }
      },
    );

    final catalogAsync = ref.watch(medicinesCatalogProvider);
    final userAsync = ref.watch(userMedicinesProvider);
    final savedNone =
        ref.watch(healthNoneStateProvider).value?.medicines ?? false;
    _hydrateSavedNone(savedNone);
    final m = MedicoTokens.of(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: m.canvas,
      appBar: SacTopBar(
          title: 'post_registration.health.medicines.title'.tr(),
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
                      'post_registration.health.medicines.load_error'
                          .tr(namedArgs: {'error': userErrorMessage(error)}),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    SacButton(
                      text: 'common.retry'.tr(),
                      icon: HugeIcons.strokeRoundedRefresh,
                      variant: SacButtonVariant.primary,
                      fullWidth: false,
                      onPressed: () => ref.refresh(medicinesCatalogProvider),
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
                                  // Info banner (mint)
                                  _InfoBanner(
                                    text:
                                        'post_registration.health.medicines.info_text'
                                            .tr(),
                                    bgColor: m.mintSoft,
                                    fgColor: m.mintInk,
                                    iconWidget: HugeIcon(
                                      icon: HugeIcons.strokeRoundedMedicine01,
                                      size: 16,
                                      color: m.mintFg,
                                    ),
                                  ),

                                  const SizedBox(height: 12),

                                  // Ya registrados
                                  if (userAsync.isLoading)
                                    const Center(child: SacLoading())
                                  else if (_serverIds.isNotEmpty) ...[
                                    MedicoSectionCard(
                                      dense: true,
                                      iconWidget: HugeIcon(
                                        icon: HugeIcons.strokeRoundedMedicine01,
                                        size: 20,
                                        color: m.mintFg,
                                      ),
                                      iconBg: m.mintSoft,
                                      title: _serverIds.length == 1
                                          ? 'post_registration.health.medicines.registered_count_one'
                                              .tr()
                                          : 'post_registration.health.medicines.registered_count'
                                              .tr(namedArgs: {
                                              'count': '${_serverIds.length}'
                                            }),
                                      child: _RegisteredMedicinesSection(
                                        key: _registeredKey,
                                        otherId: _otherId,
                                        otherField: OtherHealthField(
                                          i18nBase: _i18nBase,
                                          draft: _other,
                                          onChanged: () => setState(() {
                                            final id = _otherId;
                                            if (id != null) {
                                              _modifiedRegistered[id] =
                                                  _registeredDoseFor(id);
                                            }
                                          }),
                                        ),
                                        serverItems: serverItems,
                                        expandedId: _expandedRegisteredId,
                                        modifiedMap: _modifiedRegistered,
                                        onChipTap: _handleRegisteredChipTap,
                                        onChipLongPress: (id, name) =>
                                            _handleRegisteredLongPress(
                                                context, id, name),
                                        onDoseChange: (id, dose) {
                                          setState(() =>
                                              _modifiedRegistered[id] = dose);
                                        },
                                        onRemove: (id, name) =>
                                            _showDeleteConfirmation(
                                                context, id, name),
                                        registeredDoseFor: _registeredDoseFor,
                                        controllerFor: _registeredControllerFor,
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 14),

                                  // "Agregar nuevos"
                                  Text(
                                    'post_registration.health.medicines.add_new_section'
                                        .tr(),
                                    style: TextStyle(
                                      fontSize: SacFontSize.headlineSmall,
                                      fontWeight: FontWeight.w800,
                                      color: m.iconMuted,
                                    ),
                                  ),

                                  const SizedBox(height: 8),

                                  // Search bar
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
                                          'post_registration.health.medicines.search_hint'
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

                                  // None toggle
                                  _NoneToggleCard(
                                    isActive: _noneExplicit,
                                    label:
                                        'post_registration.health.medicines.no_medicines_toggle_label'
                                            .tr(),
                                    helper:
                                        'post_registration.health.medicines.no_medicines_toggle_helper'
                                            .tr(),
                                    onTap: () => _handleNoneToggle(context),
                                  ),

                                  const SizedBox(height: 12),
                                ],
                              ),
                            ),
                          ),

                          // Available list
                          if (_noneExplicit)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                child: Opacity(
                                  opacity: 0.4,
                                  child: IgnorePointer(
                                    child: Text(
                                      'post_registration.health.medicines.none_active_caption'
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
                                      if (isSelected)
                                        _DoseEditor(
                                          controller:
                                              _availableControllerFor(item.id),
                                          onChanged: (dose) => setState(() =>
                                              _pendingDoseMap[item.id] = dose),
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

                  // Sticky footer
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
}

// ─────────────────────────────────────────────────────────────────────────────
// Registered medicines section
// ─────────────────────────────────────────────────────────────────────────────

class _RegisteredMedicinesSection extends StatelessWidget {
  final List<MedicineModel> serverItems;
  final int? otherId;
  final Widget otherField;
  final int? expandedId;
  final Map<int, String?> modifiedMap;
  final void Function(int id) onChipTap;
  final void Function(int id, String name) onChipLongPress;
  final void Function(int id, String? dose) onDoseChange;
  final void Function(int id, String name) onRemove;
  final String? Function(int) registeredDoseFor;
  final TextEditingController Function(int) controllerFor;

  const _RegisteredMedicinesSection({
    super.key,
    required this.otherId,
    required this.otherField,
    required this.serverItems,
    required this.expandedId,
    required this.modifiedMap,
    required this.onChipTap,
    required this.onChipLongPress,
    required this.onDoseChange,
    required this.onRemove,
    required this.registeredDoseFor,
    required this.controllerFor,
  });

  @override
  Widget build(BuildContext context) {
    MedicineModel? expandedItem;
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
            final dose = registeredDoseFor(item.id);

            return GestureDetector(
              onTap: () => onChipTap(item.id),
              onLongPress: () => onChipLongPress(item.id, item.name),
              child: Semantics(
                label:
                    '${item.name}${dose != null ? ', $dose' : ''}, ${tr('post_registration.health.medicines.edit_chip_a11y')}',
                button: true,
                child: MedicalChip(
                  label: item.name,
                  tone: SeverityTone.mint,
                  sub: dose,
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
          _DoseEditor(
            controller: controllerFor(expanded.id),
            onChanged: (d) => onDoseChange(expanded.id, d),
          ),
          const SizedBox(height: 4),
          Center(
            child: SacButton.text(
              text:
                  'post_registration.health.medicines.delete_dialog_title'.tr(),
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
// Dose editor
// ─────────────────────────────────────────────────────────────────────────────

class _DoseEditor extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String?> onChanged;

  const _DoseEditor({
    required this.controller,
    required this.onChanged,
  });

  void _validate(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      onChanged(null);
      return;
    }
    if (trimmed.length > 255) {
      onChanged(null);
    } else {
      onChanged(trimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SacTextField(
      controller: controller,
      label: 'post_registration.medicines.dose_label'.tr(),
      hint: 'post_registration.medicines.dose_hint'.tr(),
      maxLength: 255,
      validator: (value) {
        final trimmed = value?.trim() ?? '';
        if (trimmed.isEmpty) return null;
        if (trimmed.length > 255) {
          return 'post_registration.medicines.dose_too_long'.tr();
        }
        return null;
      },
      onChanged: _validate,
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
      'pending': '$pendingCount',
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
