import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_dialog.dart';

import '../../domain/entities/join_request.dart';
import '../utils/join_request_labels.dart';

/// Asks the approver to confirm the age the person declared at sign-up.
///
/// Returns `true` only when the checkbox was ticked and «Aprobar» tapped;
/// `false`/`null` mean cancelled.
Future<bool?> showDeclaredAgeConfirmDialog(
  BuildContext context, {
  required JoinRequest request,
}) {
  return SacDialog.present<bool>(
    context,
    builder: (_) => DeclaredAgeConfirmDialog(request: request),
  );
}

class DeclaredAgeConfirmDialog extends StatefulWidget {
  const DeclaredAgeConfirmDialog({super.key, required this.request});

  final JoinRequest request;

  @override
  State<DeclaredAgeConfirmDialog> createState() =>
      _DeclaredAgeConfirmDialogState();
}

class _DeclaredAgeConfirmDialogState extends State<DeclaredAgeConfirmDialog> {
  bool _confirmed = false;

  void _toggle() => setState(() => _confirmed = !_confirmed);

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context);
    final age = widget.request.declaredAge;
    final name = joinRequestDisplayName(widget.request);

    return SacDialog(
      title: 'members.join_request.age_confirm.title'.tr(),
      content: age == null
          ? null
          : tr(
              'members.join_request.age_confirm.body',
              namedArgs: {'name': name, 'age': '$age'},
            ),
      body: InkWell(
        key: const ValueKey('declared_age_confirm_toggle'),
        onTap: _toggle,
        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: _confirmed,
              onChanged: (_) => _toggle(),
              activeColor: accent.color,
              checkColor: accent.onColor,
              side: WidgetStateBorderSide.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return BorderSide.none;
                }
                return BorderSide(color: c.textTertiary, width: 1.5);
              }),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radius2XS + 2),
              ),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, right: 4),
                child: Text(
                  'members.join_request.age_confirm.checkbox'.tr(),
                  style: TextStyle(
                    fontSize: SacFontSize.bodyMedium,
                    color: c.text,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        SacDialogAction(
          label: tr('core.dialog.cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          style: SacDialogActionStyle.cancel,
        ),
        SacDialogAction(
          label: 'members.join_request.approve'.tr(),
          onPressed: _confirmed ? () => Navigator.of(context).pop(true) : null,
          style: SacDialogActionStyle.success,
        ),
      ],
    );
  }
}
