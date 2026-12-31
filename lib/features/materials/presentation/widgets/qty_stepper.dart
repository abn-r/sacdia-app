import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/utils/icon_helper.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';

/// Asks for a whole number between [min] and [max]; null when cancelled.
Future<int?> showQuantityDialog(
  BuildContext context, {
  required int value,
  required int min,
  required int max,
}) =>
    SacDialog.present<int>(
      context,
      builder: (_) => _QuantityDialog(value: value, min: min, max: max),
    );

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({
    required this.value,
    required this.min,
    required this.max,
  });

  final int value;
  final int min;
  final int max;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: '${widget.value}')
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: '${widget.value}'.length,
    );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _accept() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.of(context).pop(int.parse(_controller.text));
  }

  @override
  Widget build(BuildContext context) => SacDialog(
        title: 'common.edit_quantity'.tr(),
        body: Form(
          key: _formKey,
          child: SacTextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _accept(),
            validator: (text) {
              final typed = int.tryParse(text ?? '');
              final valid =
                  typed != null && typed >= widget.min && typed <= widget.max;
              return valid
                  ? null
                  : 'common.quantity_range'.tr(
                      namedArgs: {
                        'min': '${widget.min}',
                        'max': '${widget.max}',
                      },
                    );
            },
          ),
        ),
        actions: [
          SacDialogAction(
            label: 'common.cancel'.tr(),
            style: SacDialogActionStyle.cancel,
            onPressed: () => Navigator.of(context).pop(),
          ),
          SacDialogAction(label: 'common.done'.tr(), onPressed: _accept),
        ],
      );
}

/// Stepper de cantidad − / qty / + con límites [min] y [max].
class QtyStepper extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  const QtyStepper({
    super.key,
    required this.value,
    this.min = 1,
    required this.max,
    required this.onChanged,
  });

  /// Lets the person write the number: 45 pieces are not 45 taps.
  Future<void> _typeQuantity(BuildContext context) async {
    final typed = await showQuantityDialog(
      context,
      value: value,
      min: min,
      max: max,
    );
    if (typed != null && typed != value) onChanged(typed);
  }

  @override
  Widget build(BuildContext context) {
    final canDecrement = value > min;
    final canIncrement = value < max;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          icon: HugeIcons.strokeRoundedMinusSign,
          semanticLabel: 'common.decrease_quantity'.tr(),
          enabled: canDecrement,
          onTap: canDecrement ? () => onChanged(value - 1) : null,
        ),
        Semantics(
          button: true,
          label: 'common.edit_quantity'.tr(),
          value: '$value',
          excludeSemantics: true,
          onTap: max > min ? () => _typeQuantity(context) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: max > min ? () => _typeQuantity(context) : null,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Text(
                  '$value',
                  style: const TextStyle(
                    fontSize: SacFontSize.titleMedium,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
        _StepButton(
          icon: HugeIcons.strokeRoundedAdd01,
          enabled: canIncrement,
          semanticLabel: 'common.increase_quantity'.tr(),
          onTap: canIncrement ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  final HugeIconData icon;
  final bool enabled;
  final String? semanticLabel;
  final VoidCallback? onTap;

  const _StepButton({
    required this.icon,
    required this.enabled,
    this.semanticLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final color = enabled ? SacAccent.of(context).color : c.textTertiary;

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: enabled ? SacAccent.of(context).light : c.surfaceVariant,
                borderRadius: BorderRadius.circular(AppTheme.radiusXS),
              ),
              alignment: Alignment.center,
              child: HugeIcon(icon: icon, size: 18, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
