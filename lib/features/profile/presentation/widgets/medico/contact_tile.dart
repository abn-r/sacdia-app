import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/features/post_registration/data/models/emergency_contact_model.dart';
import 'medico_tokens.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';

/// Fila de contacto de emergencia con avatar de inicial y botones
/// rápidos de llamar / SMS.
///
/// Los callbacks [onCall] y [onSms] reciben el teléfono limpio (solo
/// dígitos y "+") para que el padre llame a `launchUrl(Uri.parse('tel:...'))`.
class ContactTile extends StatelessWidget {
  final EmergencyContactModel contact;
  final ValueChanged<String>? onCall;
  final ValueChanged<String>? onSms;

  const ContactTile({
    super.key,
    required this.contact,
    this.onCall,
    this.onSms,
  });

  static String _cleanPhone(String p) => p.replaceAll(RegExp(r'[^0-9+]'), '');

  String get _initial =>
      contact.name.isNotEmpty ? contact.name[0].toUpperCase() : '?';

  String get _cleanedPhone => _cleanPhone(contact.phone);

  @override
  Widget build(BuildContext context) {
    final relation = contact.relationshipTypeName ?? '—';
    final meta = '$relation · ${contact.phone}';
    final m = MedicoTokens.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: m.tileBg,
        borderRadius: BorderRadius.circular(AppTheme.radiusMD),
      ),
      child: Row(
        children: [
          _avatar(m),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  contact.name,
                  style: TextStyle(
                    fontSize: SacFontSize.titleSmall,
                    fontWeight: FontWeight.w700,
                    color: m.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: SacFontSize.bodySmall,
                    color: m.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _quickButton(
            icon: HugeIcons.strokeRoundedCall,
            bg: m.mintSoft,
            fg: m.mintFg,
            onTap: () => onCall?.call(_cleanedPhone),
          ),
          const SizedBox(width: 6),
          _quickButton(
            icon: HugeIcons.strokeRoundedMessage01,
            bg: m.controlBg,
            fg: m.iconMuted,
            onTap: () => onSms?.call(_cleanedPhone),
          ),
        ],
      ),
    );
  }

  Widget _avatar(MedicoPalette m) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: m.coralSoft,
        borderRadius: BorderRadius.circular(AppTheme.radiusSM),
      ),
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: TextStyle(
          color: m.coralFg,
          fontSize: SacFontSize.titleMedium,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _quickButton({
    required List<List<dynamic>> icon,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(MedicoTokens.rField),
      child: SacInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MedicoTokens.rField),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: HugeIcon(icon: icon, color: fg, size: 16),
          ),
        ),
      ),
    );
  }
}
