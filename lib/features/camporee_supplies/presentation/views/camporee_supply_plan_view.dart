import 'package:easy_localization/easy_localization.dart';
import 'package:sacdia_app/core/utils/money_format.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/date_formatter.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';
import 'package:sacdia_app/core/widgets/sac_discard_guard.dart';
import 'package:sacdia_app/core/widgets/sac_settings.dart';
import 'package:sacdia_app/core/widgets/sac_top_bar.dart';
import 'package:sacdia_app/core/widgets/sac_loading.dart';
import 'package:sacdia_app/core/widgets/sac_sheet.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/camporee_orders/domain/entities/camporee_order.dart';
import 'package:sacdia_app/features/camporee_supplies/domain/entities/camporee_supply_plan.dart';
import 'package:sacdia_app/features/camporee_supplies/domain/utils/camporee_supply_plan_groups.dart';
import 'package:sacdia_app/features/camporee_supplies/presentation/providers/camporee_supplies_providers.dart';
import 'package:sacdia_app/features/camporees/presentation/providers/camporees_providers.dart';
import 'package:sacdia_app/features/camporees/presentation/widgets/camporee_participant_access_gate.dart';
import 'package:sacdia_app/core/widgets/sac_error_state.dart';

class CamporeeSuppliesCta extends ConsumerWidget {
  final int camporeeId;
  final CamporeeKind camporeeType;
  final bool embedded;

  const CamporeeSuppliesCta({
    super.key,
    required this.camporeeId,
    this.camporeeType = CamporeeKind.local,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registrationAsync =
        ref.watch(camporeeSectionRegistrationProvider(camporeeId));
    if (!camporeeParticipantsAreEnabled(registrationAsync)) {
      return const SizedBox.shrink();
    }

    void open() => context.push(
          RouteNames.camporeeSuppliesPath(
            camporeeId,
            type: camporeeType == CamporeeKind.union ? 'union' : 'local',
          ),
        );

    // Inside the camporee's «Recursos» group it is a list row.
    if (embedded) {
      return SacSettingsTile(
        key: const Key('camporee-supplies-cta'),
        icon: HugeIcons.strokeRoundedInvoice01,
        title: 'camporee_supplies.cta.label'.tr(),
        onTap: open,
      );
    }

    final button = SacButton(
      key: const Key('camporee-supplies-cta'),
      text: 'camporee_supplies.cta.label'.tr(),
      icon: HugeIcons.strokeRoundedInvoice01,
      variant: embedded ? SacButtonVariant.outline : SacButtonVariant.primary,
      onPressed: () => context.push(
        RouteNames.camporeeSuppliesPath(
          camporeeId,
          type: camporeeType == CamporeeKind.union ? 'union' : 'local',
        ),
      ),
      labelMaxLines: 2,
      labelOverflow: TextOverflow.visible,
      fullWidth: true,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: button,
    );
  }
}

class CamporeeSupplyPlanView extends ConsumerStatefulWidget {
  final int camporeeId;
  final CamporeeKind camporeeType;

  const CamporeeSupplyPlanView({
    super.key,
    required this.camporeeId,
    this.camporeeType = CamporeeKind.local,
  });

  @override
  ConsumerState<CamporeeSupplyPlanView> createState() =>
      _CamporeeSupplyPlanViewState();
}

class _CamporeeSupplyPlanViewState
    extends ConsumerState<CamporeeSupplyPlanView> {
  String? _date;
  String? _slotId;
  String? _productId;

  /// Lines edited on this screen. Null until the person changes something, so
  /// an emptied plan is not mistaken for an untouched one.
  List<CamporeeSupplyLineInput>? _draftLines;

  CamporeeSuppliesScope get _scope => CamporeeSuppliesScope(
        camporeeId: widget.camporeeId,
        type: widget.camporeeType,
      );

  List<CamporeeSupplyLineInput> _linesOf(CamporeeSupplyPlan? plan) =>
      _draftLines ??
      [
        if (plan != null)
          for (final line in plan.lines) line.toInput(),
      ];

  bool _hasUnsavedLines(CamporeeSupplyPlan? plan) {
    final draft = _draftLines;
    if (draft == null || plan?.isSubmitted == true) return false;
    final saved = {
      if (plan != null)
        for (final line in plan.lines) line.toInput(),
    };
    return !setEquals(draft.toSet(), saved);
  }

  /// Reads the saved plan again and drops the local copy.
  Future<void> _reloadPlan() async {
    ref.invalidate(camporeeSupplyPlanProvider(_scope));
    try {
      await ref.read(camporeeSupplyPlanProvider(_scope).future);
    } catch (_) {
      // The screen already shows its own error state.
      return;
    }
    if (mounted) setState(() => _draftLines = null);
  }

  @override
  Widget build(BuildContext context) {
    final envelopeAsync = ref.watch(camporeeSupplyPlanProvider(_scope));
    final c = context.sac;

    return SacDiscardGuard(
      hasChanges: () => _hasUnsavedLines(envelopeAsync.value?.plan),
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: c.background,
        appBar: SacTopBar(
            title: 'camporee_supplies.plan.title'.tr(), frosted: true),
        body: SacFrostedVeil(
          child: Builder(
            builder: (context) => envelopeAsync.when(
              loading: () => const Center(child: SacLoading()),
              error: (error, _) => SacErrorState(
                title: '',
                message: camporeeSuppliesErrorMessage(error),
                padding: SacTopBar.paddingBelowBar(
                  context,
                  const EdgeInsets.all(32),
                ),
                onRetry: () =>
                    ref.invalidate(camporeeSupplyPlanProvider(_scope)),
              ),
              data: (loaded) {
                final plan = loaded.plan;
                final dates = _datesBetween(
                  loaded.catalog.startDate,
                  loaded.catalog.endDate,
                );
                _date ??= dates.isEmpty ? null : dates.first;
                _slotId ??= loaded.catalog.slots.isEmpty
                    ? null
                    : loaded.catalog.slots.first.slotId;
                _productId ??= loaded.catalog.products.isEmpty
                    ? null
                    : loaded.catalog.products.first.productId;

                final submitted = plan?.isSubmitted == true;
                final lines = submitted
                    ? plan!.lines.map((line) => line.toInput()).toList()
                    : _linesOf(plan);
                final groups = groupCamporeeSupplyLines(
                  dates: dates,
                  slots: loaded.catalog.slots,
                  lines: lines,
                );
                final estimated = estimateCamporeeSupplyTotal(
                  lines: lines,
                  products: loaded.catalog.products,
                );
                // Once sent, each line also shows what the kitchen delivered.
                final delivered = submitted
                    ? {
                        for (final line in plan!.lines)
                          _lineKey(line.date, line.slotId, line.productId):
                              double.tryParse(line.deliveredQty) ?? 0,
                      }
                    : null;

                final ready = loaded.catalog.isReady;
                return Column(
                  children: [
                    Expanded(
                      child: RefreshIndicator(
                        color: SacAccent.of(context).color,
                        edgeOffset: SacTopBar.frostedInset(context),
                        onRefresh: () => ref
                            .refresh(camporeeSupplyPlanProvider(_scope).future)
                            .then((_) {}, onError: (_) {}),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: SacTopBar.paddingBelowBar(
                            context,
                            const EdgeInsets.fromLTRB(20, 16, 20, 32),
                          ),
                          children: [
                            _PaymentGroup(
                              plan: plan,
                              submitted: submitted,
                              estimatedCentavos: estimated,
                            ),
                            SacSettingsFooter(
                              'camporee_supplies.plan.cutoff'.tr(
                                namedArgs: {'time': loaded.catalog.cutoff},
                              ),
                            ),
                            const SizedBox(height: 24),
                            if (!ready)
                              SacSettingsGroup(
                                children: [
                                  _MessageRow(
                                    icon: HugeIcons.strokeRoundedPackage,
                                    text: 'camporee_supplies.plan.catalog_empty'
                                        .tr(),
                                  ),
                                ],
                              )
                            else ...[
                              SacSettingsGroup(
                                children: [
                                  SacSettingsTile(
                                    key: const Key('camporee-supply-add'),
                                    icon: HugeIcons.strokeRoundedAdd01,
                                    title:
                                        'camporee_supplies.plan.add_item'.tr(),
                                    subtitle:
                                        'camporee_supplies.plan.add_hint'.tr(),
                                    onTap: () => _openAddSheet(loaded),
                                  ),
                                ],
                              ),
                              if (lines.isEmpty)
                                SacSettingsFooter(
                                  'camporee_supplies.plan.empty'.tr(),
                                ),
                              for (final group in groups) ...[
                                const SizedBox(height: 24),
                                _DayCard(
                                  group: group,
                                  catalog: loaded.catalog,
                                  locale: context.locale.languageCode,
                                  delivered: delivered,
                                  onRemove: submitted
                                      ? null
                                      : (line) => setState(
                                            () => _draftLines = [
                                              for (final row in lines)
                                                if (!_isSameSlot(row, line))
                                                  row,
                                            ],
                                          ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (ready && !submitted)
                      SacPinnedActionBar(
                        child: Row(
                          children: [
                            Expanded(
                              child: SacButton.outline(
                                text: 'camporee_supplies.plan.save'.tr(),
                                onPressed: () => _save(lines),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SacButton.primary(
                                text: 'camporee_supplies.plan.submit'.tr(),
                                isEnabled: lines.isNotEmpty,
                                onPressed: () => _submit(estimated, lines),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAddSheet(CamporeeSupplyPlanEnvelope envelope) async {
    final dates = _datesBetween(
      envelope.catalog.startDate,
      envelope.catalog.endDate,
    );
    await showSacSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _AddSupplySheet(
          dates: dates,
          catalog: envelope.catalog,
          lines: _linesOf(envelope.plan),
          date: _date ?? (dates.isEmpty ? null : dates.first),
          slotId: _slotId ??
              (envelope.catalog.slots.isEmpty
                  ? null
                  : envelope.catalog.slots.first.slotId),
          productId: _productId ??
              (envelope.catalog.products.isEmpty
                  ? null
                  : envelope.catalog.products.first.productId),
          onAdd: (input) async {
            setState(() {
              _date = input.date;
              _slotId = input.slotId;
              _productId = input.productId;
            });
            await _addLine(envelope.plan, input);
          },
        );
      },
    );
  }

  Future<void> _addLine(
    CamporeeSupplyPlan? plan,
    CamporeeSupplyLineInput input,
  ) async {
    if (input.qty <= 0) {
      _toast('camporee_supplies.errors.qty_invalid'.tr());
      return;
    }
    final repo = ref.read(camporeeSuppliesRepositoryProvider);
    if (plan?.isSubmitted == true) {
      final result = await repo.adjustLine(
        camporeeId: widget.camporeeId,
        camporeeType: widget.camporeeType,
        line: input,
      );
      result.fold(
        (failure) => _toast(failure.message),
        (_) {
          ref.invalidate(camporeeSupplyPlanProvider(_scope));
          _toast('camporee_supplies.plan.adjusted'.tr());
        },
      );
      return;
    }
    setState(() {
      _draftLines = [
        for (final row in _linesOf(plan))
          if (!_isSameSlot(row, input)) row,
        input,
      ];
    });
  }

  Future<void> _save(List<CamporeeSupplyLineInput> lines) async {
    final result =
        await ref.read(camporeeSuppliesRepositoryProvider).replaceDraft(
              camporeeId: widget.camporeeId,
              camporeeType: widget.camporeeType,
              lines: lines,
            );
    result.fold(
      (failure) => _toast(failure.message),
      (_) {
        _reloadPlan();
        _toast('camporee_supplies.plan.saved'.tr());
      },
    );
  }

  Future<void> _submit(
    int estimatedCentavos,
    List<CamporeeSupplyLineInput> lines,
  ) async {
    final confirmed = await SacDialog.show(
      context,
      title: 'camporee_supplies.plan.submit_confirm_title'.tr(),
      content: 'camporee_supplies.plan.submit_confirm_body'.tr(),
      highlight: _formatPesos(estimatedCentavos),
      confirmLabel: 'camporee_supplies.plan.submit'.tr(),
      cancelLabel: 'common.cancel'.tr(),
    );
    if (confirmed != true || !mounted) return;

    final saved =
        await ref.read(camporeeSuppliesRepositoryProvider).replaceDraft(
              camporeeId: widget.camporeeId,
              camporeeType: widget.camporeeType,
              lines: lines,
            );
    final savedOk = saved.fold((failure) {
      _toast(failure.message);
      return false;
    }, (_) => true);
    if (!savedOk) return;
    final result = await ref.read(camporeeSuppliesRepositoryProvider).submit(
          camporeeId: widget.camporeeId,
          camporeeType: widget.camporeeType,
        );
    result.fold(
      (failure) => _toast(failure.message),
      (_) {
        _reloadPlan();
        _toast('camporee_supplies.plan.submitted'.tr());
      },
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    SacSnackBar.show(context, message);
  }
}

/// What the section pays for its supplies: the estimate while drafting,
/// then the amount due and every folio once the plan is sent.
class _PaymentGroup extends StatelessWidget {
  final CamporeeSupplyPlan? plan;
  final bool submitted;
  final int estimatedCentavos;

  const _PaymentGroup({
    required this.plan,
    required this.submitted,
    required this.estimatedCentavos,
  });

  @override
  Widget build(BuildContext context) {
    final payments = plan?.payments ?? const <CamporeeSupplyPayment>[];
    final outstanding = plan?.outstandingCentavos ?? 0;
    final (label, amount) = switch (submitted) {
      false => ('payment_estimated', estimatedCentavos),
      true when outstanding > 0 => ('payment_due', outstanding),
      true when outstanding < 0 => ('payment_refund_due', -outstanding),
      true => ('payment_done', plan?.netCentavos ?? 0),
    };
    return SacSettingsGroup(
      key: const Key('camporee-supply-payment'),
      title: 'camporee_supplies.plan.payment_title'.tr().toUpperCase(),
      children: [
        SacSettingsValueTile(
          icon: HugeIcons.strokeRoundedMoney03,
          label: 'camporee_supplies.plan.$label'.tr(),
          value: _formatPesos(amount),
          sub: submitted
              ? null
              : 'camporee_supplies.plan.payment_pending_folio'.tr(),
          emphasis: true,
        ),
        for (final payment in payments) ...[
          const SacSettingsDivider(),
          SacSettingsValueTile(
            icon: HugeIcons.strokeRoundedInvoice01,
            label: payment.folioReference,
            value: _formatPesos(payment.totalCentavos),
            sub: '${_paymentKindLabel(payment.kind)} · '
                '${_paymentStatusLabel(payment)}',
          ),
        ],
      ],
    );
  }
}

class _MessageRow extends StatelessWidget {
  final HugeIconData icon;
  final String text;

  const _MessageRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          HugeIcon(icon: icon, size: 20, color: c.textTertiary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: SacFontSize.bodyMedium,
                color: c.textSecondary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One day of the plan as a group: its slots with their lines.
class _DayCard extends StatelessWidget {
  final CamporeeSupplyDayBucket group;
  final CamporeeSupplyCatalog catalog;
  final String locale;
  final Map<String, double>? delivered;
  final ValueChanged<CamporeeSupplyLineInput>? onRemove;

  const _DayCard({
    required this.group,
    required this.catalog,
    required this.locale,
    this.delivered,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final dateLabel = SacDateFormatter.formatCalendar(
      _parseIsoDate(group.date),
      'EEE d MMM',
      locale: locale,
    );
    final day = 'camporee_supplies.plan.day_index'.tr(
      namedArgs: {'day': '${group.dayNumber}'},
    );

    return SacSettingsGroup(
      key: Key('camporee-supply-day-${group.date}'),
      title: (dateLabel.isEmpty ? day : '$day · $dateLabel').toUpperCase(),
      children: group.isEmpty
          ? [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'camporee_supplies.plan.day_empty'.tr(),
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: SacFontSize.bodyMedium,
                  ),
                ),
              ),
            ]
          : [
              for (var i = 0; i < group.slots.length; i++) ...[
                if (i > 0) Divider(height: 1, color: c.divider),
                _SlotBlock(
                  bucket: group.slots[i],
                  catalog: catalog,
                  date: group.date,
                  delivered: delivered,
                  onRemove: onRemove,
                ),
              ],
            ],
    );
  }
}

class _SlotBlock extends StatelessWidget {
  final CamporeeSupplySlotBucket bucket;
  final CamporeeSupplyCatalog catalog;
  final String date;
  final Map<String, double>? delivered;
  final ValueChanged<CamporeeSupplyLineInput>? onRemove;

  const _SlotBlock({
    required this.bucket,
    required this.catalog,
    required this.date,
    this.delivered,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final time = bucket.slot.deliverTime.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
          child: Text(
            time.isEmpty
                ? bucket.slot.label.toUpperCase()
                : '${bucket.slot.label} · $time'.toUpperCase(),
            key: Key('camporee-supply-slot-$date-${bucket.slot.slotId}'),
            style: TextStyle(
              color: c.textTertiary,
              fontSize: SacFontSize.labelSmall,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              height: 1.2,
            ),
          ),
        ),
        for (var i = 0; i < bucket.lines.length; i++) ...[
          if (i > 0) Divider(height: 1, color: c.divider),
          _LineTile(
            line: bucket.lines[i],
            catalog: catalog,
            deliveredQty: delivered?[_lineKey(
              bucket.lines[i].date,
              bucket.lines[i].slotId,
              bucket.lines[i].productId,
            )],
            onRemove:
                onRemove == null ? null : () => onRemove!(bucket.lines[i]),
          ),
        ],
      ],
    );
  }
}

bool _isSameSlot(CamporeeSupplyLineInput a, CamporeeSupplyLineInput b) =>
    a.date == b.date && a.slotId == b.slotId && a.productId == b.productId;

class _AddSupplySheet extends StatefulWidget {
  final List<String> dates;
  final CamporeeSupplyCatalog catalog;

  /// What the plan already asks for: picking one of these edits its quantity.
  final List<CamporeeSupplyLineInput> lines;
  final String? date;
  final String? slotId;
  final String? productId;
  final Future<void> Function(CamporeeSupplyLineInput input) onAdd;

  const _AddSupplySheet({
    required this.dates,
    required this.catalog,
    required this.lines,
    required this.onAdd,
    this.date,
    this.slotId,
    this.productId,
  });

  @override
  State<_AddSupplySheet> createState() => _AddSupplySheetState();
}

class _AddSupplySheetState extends State<_AddSupplySheet> {
  late String? _date;
  late String? _slotId;
  late String? _productId;
  late final TextEditingController _qtyController;

  @override
  void initState() {
    super.initState();
    _date = widget.date;
    _slotId = widget.slotId;
    _productId = widget.productId;
    _qtyController = TextEditingController(text: _initialQty);
  }

  CamporeeSupplyLineInput? get _existing {
    for (final line in widget.lines) {
      if (line.date == _date &&
          line.slotId == _slotId &&
          line.productId == _productId) {
        return line;
      }
    }
    return null;
  }

  String get _initialQty {
    final existing = _existing;
    return existing == null ? '1' : _formatQty(existing.qty);
  }

  /// Keeps what the user typed unless the choice moves to or from a line that
  /// is already in the plan.
  void _select(VoidCallback change) {
    final before = _existing;
    setState(change);
    if (before != _existing) _qtyController.text = _initialQty;
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final qty = double.tryParse(_qtyController.text.replaceAll(',', '.'));
    if (_date == null || _slotId == null || _productId == null) return;
    if (qty == null || qty <= 0) {
      SacSnackBar.show(context, 'camporee_supplies.errors.qty_invalid'.tr());
      return;
    }
    HapticFeedback.selectionClick();
    await widget.onAdd(
      CamporeeSupplyLineInput(
        date: _date!,
        slotId: _slotId!,
        productId: _productId!,
        qty: qty,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppTheme.radiusLG),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.border,
                      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'camporee_supplies.plan.add_item'.tr(),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 16),
                _AddRow(
                  dates: widget.dates,
                  catalog: widget.catalog,
                  date: _date,
                  slotId: _slotId,
                  productId: _productId,
                  qtyController: _qtyController,
                  isUpdate: _existing != null,
                  onDate: (value) => _select(() => _date = value),
                  onSlot: (value) => _select(() => _slotId = value),
                  onProduct: (value) => _select(() => _productId = value),
                  onAdd: () {
                    _submit();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  final List<String> dates;
  final CamporeeSupplyCatalog catalog;
  final String? date;
  final String? slotId;
  final String? productId;
  final TextEditingController qtyController;
  final bool isUpdate;
  final ValueChanged<String?> onDate;
  final ValueChanged<String?> onSlot;
  final ValueChanged<String?> onProduct;
  final VoidCallback onAdd;

  const _AddRow({
    required this.dates,
    required this.catalog,
    required this.date,
    required this.slotId,
    required this.productId,
    required this.qtyController,
    required this.isUpdate,
    required this.onDate,
    required this.onSlot,
    required this.onProduct,
    required this.onAdd,
  });

  CamporeeSupplySlot? get _slot {
    if (slotId == null) return null;
    for (final slot in catalog.slots) {
      if (slot.slotId == slotId) return slot;
    }
    return null;
  }

  CamporeeSupplyProduct? get _product {
    if (productId == null) return null;
    for (final product in catalog.products) {
      if (product.productId == productId) return product;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final slot = _slot;
    final product = _product;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SupplySelectField(
          fieldKey: const Key('camporee-supply-field-date'),
          label: 'camporee_supplies.plan.date'.tr(),
          value: date == null ? '' : _formatSupplyDate(context, date!),
          prefixIcon: HugeIcons.strokeRoundedCalendar01,
          onTap: () async {
            final picked = await _pickSupplyOption(
              context: context,
              title: 'camporee_supplies.plan.date'.tr(),
              options: [
                for (final item in dates)
                  (item, _formatSupplyDate(context, item)),
              ],
              selected: date,
            );
            if (picked != null) onDate(picked);
          },
        ),
        const SizedBox(height: 14),
        _SupplySelectField(
          fieldKey: const Key('camporee-supply-field-slot'),
          label: 'camporee_supplies.plan.slot'.tr(),
          value: slot == null ? '' : '${slot.label} (${slot.deliverTime})',
          prefixIcon: HugeIcons.strokeRoundedClock01,
          onTap: () async {
            final picked = await _pickSupplyOption(
              context: context,
              title: 'camporee_supplies.plan.slot'.tr(),
              options: [
                for (final item in catalog.slots)
                  (item.slotId, '${item.label} (${item.deliverTime})'),
              ],
              selected: slotId,
            );
            if (picked != null) onSlot(picked);
          },
        ),
        const SizedBox(height: 14),
        _SupplySelectField(
          fieldKey: const Key('camporee-supply-field-product'),
          label: 'camporee_supplies.plan.product'.tr(),
          value: product == null
              ? ''
              : '${product.name} · ${_formatPesos(product.unitCostCentavos)}/${_uomName(product.uom)}',
          prefixIcon: HugeIcons.strokeRoundedInvoice01,
          onTap: () async {
            final picked = await _pickSupplyOption(
              context: context,
              title: 'camporee_supplies.plan.product'.tr(),
              options: [
                for (final item in catalog.products)
                  (
                    item.productId,
                    '${item.name} · ${_formatPesos(item.unitCostCentavos)}/${_uomName(item.uom)}',
                  ),
              ],
              selected: productId,
            );
            if (picked != null) onProduct(picked);
          },
        ),
        const SizedBox(height: 14),
        SacTextField(
          key: const Key('camporee-supply-field-qty'),
          controller: qtyController,
          label: 'camporee_supplies.plan.qty'.tr(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          suffixText: product == null ? null : _uomName(product.uom),
        ),
        const SizedBox(height: 16),
        SacButton.primary(
          key: const Key('camporee-supply-add-confirm'),
          text: isUpdate
              ? 'camporee_supplies.plan.update_qty'.tr()
              : 'camporee_supplies.plan.add'.tr(),
          onPressed: onAdd,
        ),
      ],
    );
  }
}

class _SupplySelectField extends StatefulWidget {
  final Key fieldKey;
  final String label;
  final String value;
  final HugeIconData prefixIcon;
  final VoidCallback onTap;

  const _SupplySelectField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.prefixIcon,
    required this.onTap,
  });

  @override
  State<_SupplySelectField> createState() => _SupplySelectFieldState();
}

class _SupplySelectFieldState extends State<_SupplySelectField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant _SupplySelectField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return SacTextField(
      key: widget.fieldKey,
      controller: _controller,
      label: widget.label,
      prefixIcon: widget.prefixIcon,
      readOnly: true,
      onTap: widget.onTap,
      suffix: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowDown01,
            size: 20,
            color: c.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  final CamporeeSupplyLineInput line;
  final CamporeeSupplyCatalog catalog;

  /// Quantity the kitchen delivered; null while the plan is a draft.
  final double? deliveredQty;
  final VoidCallback? onRemove;

  const _LineTile({
    required this.line,
    required this.catalog,
    this.deliveredQty,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final product =
        catalog.products.where((item) => item.productId == line.productId);
    final uom = product.isEmpty ? '' : product.first.uom;
    final name = product.isEmpty ? line.productId : product.first.name;
    final qty = _formatQtyWithUnit(line.qty, uom);
    final delivery = deliveredQty == null
        ? null
        : _deliveryLabel(delivered: deliveredQty!, ordered: line.qty, uom: uom);
    final fullyDelivered =
        deliveredQty != null && deliveredQty! >= line.qty && line.qty > 0;
    final icon = _supplyProductIcon(name, uom);
    final color = _supplyProductColor(context, name, uom);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 6, onRemove == null ? 16 : 8, 6),
      child: Row(
        children: [
          _SupplyIcon(
            key: Key(
              'camporee-supply-icon-${line.date}-${line.slotId}-${line.productId}',
            ),
            icon: icon,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.text,
                    fontSize: SacFontSize.titleSmall,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                if (delivery != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      key: Key(
                        'camporee-supply-delivery-${line.date}-${line.slotId}-${line.productId}',
                      ),
                      children: [
                        HugeIcon(
                          icon: fullyDelivered
                              ? HugeIcons.strokeRoundedCheckmarkCircle02
                              : HugeIcons.strokeRoundedDeliveryTruck01,
                          size: 13,
                          color: fullyDelivered
                              ? c.onSuccessContainer
                              : c.textTertiary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            delivery,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fullyDelivered
                                  ? c.onSuccessContainer
                                  : c.textSecondary,
                              fontSize: SacFontSize.bodySmall,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            qty,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: SacFontSize.bodyMedium,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (onRemove != null)
            Semantics(
              button: true,
              label: 'common.delete'.tr(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedCancel01,
                      size: 18,
                      color: c.textTertiary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SupplyIcon extends StatelessWidget {
  final HugeIconData icon;
  final Color color;

  const _SupplyIcon({
    super.key,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppTheme.radiusXS),
      ),
      child: Center(
        child: HugeIcon(icon: icon, size: 16, color: color),
      ),
    );
  }
}

String _foldSupplyName(String raw) {
  const map = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };
  final buffer = StringBuffer();
  for (final rune in raw.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(map[char] ?? char);
  }
  return buffer.toString();
}

HugeIconData _supplyProductIcon(String name, String uom) {
  final folded = _foldSupplyName(name);
  if (folded.contains('hielo') || folded.contains('ice')) {
    return HugeIcons.strokeRoundedIceCubes;
  }
  if (folded.contains('leche') || folded.contains('milk')) {
    return HugeIcons.strokeRoundedMilkBottle;
  }
  if (folded.contains('agua') ||
      folded.contains('garraf') ||
      folded.contains('water')) {
    return HugeIcons.strokeRoundedDroplet;
  }
  if (folded.contains('tortilla') ||
      folded.contains('pan') ||
      folded.contains('bread')) {
    return HugeIcons.strokeRoundedBread01;
  }
  switch (uom.toUpperCase()) {
    case 'L':
      return HugeIcons.strokeRoundedDroplet;
    case 'KG':
      return HugeIcons.strokeRoundedPackage01;
    case 'BAG':
      return HugeIcons.strokeRoundedShoppingBag01;
    default:
      return HugeIcons.strokeRoundedPackage;
  }
}

Color _supplyProductColor(BuildContext context, String name, String uom) {
  final folded = _foldSupplyName(name);
  if (folded.contains('hielo') || folded.contains('ice')) {
    return context.sac.info;
  }
  if (folded.contains('leche') || folded.contains('milk')) {
    return context.sac.warning;
  }
  if (folded.contains('agua') ||
      folded.contains('garraf') ||
      folded.contains('water')) {
    return AppColors.secondary;
  }
  if (folded.contains('tortilla') ||
      folded.contains('pan') ||
      folded.contains('bread')) {
    return context.sac.warning;
  }
  return SacAccent.of(context).color;
}

Future<String?> _pickSupplyOption({
  required BuildContext context,
  required String title,
  required List<(String value, String label)> options,
  required String? selected,
}) {
  return showSacSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final c = sheetContext.sac;
      final theme = Theme.of(sheetContext);
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
          ),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppTheme.radiusLG),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.border,
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusFull),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(title, style: theme.textTheme.headlineSmall),
                  ),
                ),
                Divider(height: 1, color: c.divider),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.45,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: c.divider),
                    itemBuilder: (context, index) {
                      final option = options[index];
                      final isSelected = option.$1 == selected;
                      return SacPressable(
                        listenOnly: true,
                        child: Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              enableFeedback: false,
                              key: Key('camporee-supply-option-${option.$1}'),
                              title: Text(
                                option.$2,
                                style: TextStyle(
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: c.text,
                                ),
                              ),
                              trailing: isSelected
                                  ? HugeIcon(
                                      icon: HugeIcons.strokeRoundedTick02,
                                      size: 20,
                                      color: theme.colorScheme.primary,
                                    )
                                  : null,
                              onTap: () =>
                                  Navigator.pop(sheetContext, option.$1),
                            )),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

List<String> _datesBetween(String start, String end) {
  final startDate = DateTime.tryParse(start);
  final endDate = DateTime.tryParse(end);
  if (startDate == null || endDate == null || endDate.isBefore(startDate)) {
    return const [];
  }
  final dates = <String>[];
  var cursor = DateTime.utc(startDate.year, startDate.month, startDate.day);
  final last = DateTime.utc(endDate.year, endDate.month, endDate.day);
  while (!cursor.isAfter(last)) {
    dates.add(
      '${cursor.year.toString().padLeft(4, '0')}-'
      '${cursor.month.toString().padLeft(2, '0')}-'
      '${cursor.day.toString().padLeft(2, '0')}',
    );
    cursor = cursor.add(const Duration(days: 1));
  }
  return dates;
}

String _formatSupplyDate(BuildContext context, String iso) {
  final parsed = _parseIsoDate(iso);
  if (parsed == null) return iso;
  return DateFormat.yMMMd(context.locale.toString()).format(parsed);
}

DateTime? _parseIsoDate(String iso) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  if (match == null) return DateTime.tryParse(iso);
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

String _formatQty(double qty) {
  if (qty == qty.roundToDouble()) return qty.toStringAsFixed(0);
  return qty.toString();
}

String _formatPesos(int centavos) => SacMoney.fromCentavos(centavos);

String _lineKey(String date, String slotId, String productId) =>
    '$date|$slotId|$productId';

const _knownUoms = {'UNIT', 'BAG', 'KG', 'L'};

/// Unit name for prices and the qty field: "pieza", "bolsa", "kg", "L".
String _uomName(String uom) {
  final code = uom.toUpperCase();
  if (!_knownUoms.contains(code)) return uom;
  return 'camporee_supplies.uom.${code.toLowerCase()}'.tr();
}

/// Quantity with its unit, pluralized: "2 piezas", "1 bolsa", "1.5 kg".
String _formatQtyWithUnit(double qty, String uom) {
  final code = uom.toUpperCase();
  if (!_knownUoms.contains(code)) return '${_formatQty(qty)} $uom'.trim();
  return 'camporee_supplies.uom_qty.${code.toLowerCase()}'
      .plural(qty, args: [_formatQty(qty)]);
}

String _deliveryLabel({
  required double delivered,
  required double ordered,
  required String uom,
}) {
  if (delivered <= 0) return 'camporee_supplies.plan.delivery_pending'.tr();
  if (delivered >= ordered) return 'camporee_supplies.plan.delivery_done'.tr();
  return 'camporee_supplies.plan.delivery_partial'.tr(
    namedArgs: {'qty': _formatQtyWithUnit(delivered, uom)},
  );
}

String _paymentKindLabel(String kind) {
  switch (kind) {
    case 'PRINCIPAL':
      return 'camporee_supplies.plan.kind_principal'.tr();
    case 'CHARGE':
      return 'camporee_supplies.plan.kind_charge'.tr();
    case 'REFUND':
      return 'camporee_supplies.plan.kind_refund'.tr();
    default:
      return kind;
  }
}

String _paymentStatusLabel(CamporeeSupplyPayment payment) {
  switch (payment.status) {
    case 'ISSUED':
      return payment.isRefund
          ? 'camporee_supplies.plan.payment_refund_due'.tr()
          : 'camporee_supplies.plan.status_issued'.tr();
    case 'PAID':
      return 'camporee_supplies.plan.status_paid'.tr();
    case 'CANCELLED':
      return 'camporee_supplies.plan.status_cancelled'.tr();
    default:
      return payment.status;
  }
}
