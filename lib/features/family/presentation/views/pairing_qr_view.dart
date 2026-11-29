import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/widgets/sac_button.dart';
import '../../../../core/widgets/sac_frosted_footer.dart';
import '../../../../core/widgets/sac_list_row.dart';
import '../../../../core/widgets/sac_loading.dart';
import '../../../../core/widgets/sac_top_bar.dart';
import '../../../../core/widgets/secure_screen.dart';
import '../../../../core/widgets/status_progress/status_progress.dart';
import '../../domain/entities/linked_device.dart';
import '../family_error_messages.dart';
import '../providers/family_providers.dart';
import '../providers/linked_devices_providers.dart';
import '../widgets/family_row.dart';

/// Muestra el QR para vincular el teléfono de un menor de 13 (FP3-41).
///
/// Al abrirse pide un token de un solo uso (10 min). El QR lleva
/// `sacdia://pair?t=<token>`; el niño lo escanea desde su teléfono. Mientras el
/// QR está vigente se pregunta cada pocos segundos si ya apareció un teléfono
/// nuevo para avisar al tutor. Al vencer se ofrece generar otro: un token nuevo
/// anula al anterior.
///
/// El token es un secreto: se protege la pantalla contra capturas, no se
/// registra y solo vive en la memoria de esta vista.
class PairingQrView extends ConsumerStatefulWidget {
  const PairingQrView({
    super.key,
    required this.dependentId,
    this.pollInterval = const Duration(seconds: 4),
    this.clock,
  });

  final String dependentId;

  /// Cada cuánto se revisa si ya se vinculó un teléfono.
  final Duration pollInterval;

  /// Reloj inyectable para las pruebas.
  final DateTime Function()? clock;

  @override
  ConsumerState<PairingQrView> createState() => _PairingQrViewState();
}

class _PairingQrViewState extends ConsumerState<PairingQrView> {
  DevicePairingToken? _token;
  Object? _error;
  bool _loading = false;
  bool _paired = false;
  Set<String> _baseline = const {};
  Timer? _tick;
  Timer? _poll;
  int _secondsLeft = 0;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _issue());
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  void _stopTimers() {
    _tick?.cancel();
    _poll?.cancel();
    _tick = null;
    _poll = null;
  }

  Future<void> _issue() async {
    if (_loading) return;
    _stopTimers();
    setState(() {
      _loading = true;
      _error = null;
      _paired = false;
    });
    final result = await ref
        .read(linkedDevicesActionsProvider)
        .issuePairingToken(widget.dependentId);
    if (!mounted) return;
    await result.fold(
      (failure) async {
        setState(() {
          _loading = false;
          _token = null;
          _error = failure;
        });
      },
      (token) async {
        // Los teléfonos que ya estaban vinculados: cualquiera nuevo es el del
        // niño.
        final known = await _activeIds();
        if (!mounted) return;
        setState(() {
          _loading = false;
          _token = token;
          _baseline = known;
          _secondsLeft = token.secondsLeftAt(_now());
        });
        _startTimers();
      },
    );
  }

  Future<Set<String>> _activeIds() async {
    try {
      final devices =
          await ref.read(linkedDevicesActionsProvider).list(widget.dependentId);
      return {for (final d in devices.active) d.id};
    } catch (_) {
      return const {};
    }
  }

  void _startTimers() {
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final token = _token;
      if (!mounted || token == null) return;
      final left = token.secondsLeftAt(_now());
      if (left != _secondsLeft) setState(() => _secondsLeft = left);
      if (left == 0) _stopTimers();
    });
    _poll = Timer.periodic(widget.pollInterval, (_) => _checkPaired());
  }

  Future<void> _checkPaired() async {
    if (_paired || _token == null) return;
    final now = await _activeIds();
    if (!mounted || _paired) return;
    if (now.any((id) => !_baseline.contains(id))) {
      _stopTimers();
      ref.read(linkedDevicesActionsProvider).refresh(widget.dependentId);
      setState(() {
        _paired = true;
        _token = null;
      });
    }
  }

  void _done() {
    ref.read(linkedDevicesActionsProvider).refresh(widget.dependentId);
    if (context.canPop()) context.pop();
  }

  String _format(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final token = _token;
    final expired = token != null && _secondsLeft == 0;

    Widget? footer;
    if (!_loading) {
      if (_error != null) {
        footer = SacFrostedFooter(
          child: SacButton.primary(
            key: const ValueKey('pairing_retry'),
            text: 'common.retry'.tr(),
            icon: HugeIcons.strokeRoundedRefresh,
            onPressed: _issue,
          ),
        );
      } else if (_paired) {
        footer = SacFrostedFooter(
          child: SacButton.primary(
            key: const ValueKey('pairing_done'),
            text: 'common.done'.tr(),
            onPressed: _done,
          ),
        );
      } else if (expired) {
        footer = SacFrostedFooter(
          child: SacButton.primary(
            key: const ValueKey('pairing_regenerate'),
            text: 'family.devices.regenerate'.tr(),
            icon: HugeIcons.strokeRoundedRefresh,
            onPressed: _issue,
          ),
        );
      }
    }

    return SecureScreen(
      child: Scaffold(
        backgroundColor: c.background,
        appBar: SacTopBar(
          title: 'family.devices.pair_title'.tr(),
          backgroundColor: c.background,
          foregroundColor: c.text,
        ),
        bottomNavigationBar: footer,
        body: _content(context),
      ),
    );
  }

  Widget _content(BuildContext context) {
    if (_loading) return const Center(child: SacLoading());
    final name = ref
        .watch(dependentDetailProvider(widget.dependentId))
        .value
        ?.summary
        .firstName;
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 32),
      children: [
        if (_error != null)
          _panel(
            SacStatePanel(
              key: const ValueKey('pairing_error'),
              style: SacStatusStyle.of(
                context,
                SacStatusKind.rejected,
                label: 'family.devices.pair_error_title'.tr(),
              ),
              title: 'family.devices.pair_error_title'.tr(),
              message: familyErrorMessage(_error),
            ),
          )
        else if (_paired)
          _panel(
            SacStatePanel(
              key: const ValueKey('pairing_success'),
              style: SacStatusStyle.of(
                context,
                SacStatusKind.validated,
                label: 'family.devices.paired_title'.tr(),
              ),
              title: 'family.devices.paired_title'.tr(),
              message: name == null
                  ? 'family.devices.paired_body_generic'.tr()
                  : 'family.devices.paired_body'.tr(namedArgs: {'name': name}),
            ),
          )
        else if (_token != null)
          ..._qrBody(context, _token!, name),
      ],
    );
  }

  Widget _panel(Widget panel) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: panel,
      );

  List<Widget> _qrBody(
    BuildContext context,
    DevicePairingToken token,
    String? name,
  ) {
    final expired = _secondsLeft == 0;
    return [
      _QrCard(
        data: token.qrPayload,
        expired: expired,
        pill: _StatusPill(
          key: const ValueKey('pairing_countdown'),
          expired: expired,
          text: expired
              ? 'family.devices.expired'.tr()
              : 'family.devices.expires_in'
                  .tr(namedArgs: {'time': _format(_secondsLeft)}),
        ),
      ),
      SacGroupedSection(
        key: const ValueKey('pairing_steps'),
        label: name == null
            ? 'family.devices.pair_steps_title_generic'.tr()
            : 'family.devices.pair_steps_title'.tr(namedArgs: {'name': name}),
        action: const SizedBox.shrink(),
        dividerIndent: 54,
        children: [
          _StepRow(number: 1, text: 'family.devices.pair_step1'.tr()),
          _StepRow(number: 2, text: 'family.devices.pair_step2'.tr()),
          _StepRow(
            number: 3,
            text: (expired
                    ? 'family.devices.pair_step3_new'
                    : 'family.devices.pair_step3')
                .tr(),
          ),
        ],
      ),
      if (!expired) FamilyFootnote(text: 'family.devices.pair_footnote'.tr()),
    ];
  }
}

/// The QR on white (required to scan it) with the validity pill under it.
class _QrCard extends StatelessWidget {
  const _QrCard({
    required this.data,
    required this.expired,
    required this.pill,
  });

  final String data;
  final bool expired;
  final Widget pill;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Container(
        key: const ValueKey('pairing_qr'),
        padding: const EdgeInsets.fromLTRB(0, 22, 0, 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          // White is what makes the code scannable, in dark mode too.
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppTheme.radiusMD),
          border: Border.all(color: context.sac.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: expired ? 0.08 : 1,
              child: PairingQrCode(data: data),
            ),
            const SizedBox(height: 14),
            pill,
          ],
        ),
      ),
    );
  }
}

/// "Vence en 09:12" (info) or "El código venció" (error).
class _StatusPill extends StatelessWidget {
  const _StatusPill({super.key, required this.expired, required this.text});

  final bool expired;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final background = expired ? c.errorContainer : c.infoContainer;
    final foreground = expired ? c.onErrorContainer : c.onInfoContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HugeIcon(
            icon: HugeIcons.strokeRoundedClock01,
            size: 15,
            color: foreground,
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              fontWeight: FontWeight.w600,
              color: foreground,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// One numbered step: the number in a small neutral circle.
class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return SacListRow(
      key: ValueKey('pairing_step_$number'),
      leading: Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceVariant,
          shape: BoxShape.circle,
        ),
        child: Text(
          '$number',
          style: TextStyle(
            fontSize: SacFontSize.bodyMedium,
            fontWeight: FontWeight.w700,
            color: c.textSecondary,
          ),
        ),
      ),
      title: text,
    );
  }
}

/// El QR del enlace de vinculación. Widget propio para que las pruebas puedan
/// leer lo que se codifica sin que el token viaje en una `Key` ni en un log.
class PairingQrCode extends StatelessWidget {
  const PairingQrCode({super.key, required this.data});

  /// `sacdia://pair?t=<token>`: un secreto de un solo uso.
  final String data;

  @override
  Widget build(BuildContext context) {
    return QrImageView(
      data: data,
      version: QrVersions.auto,
      size: 200,
      backgroundColor: Colors.white,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      semanticsLabel: 'family.devices.qr_alt'.tr(),
    );
  }
}
