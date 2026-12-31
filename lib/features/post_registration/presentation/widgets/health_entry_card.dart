import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/animations/sac_state_swap.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';

/// Catalog row for allergies, diseases and medicines.
///
/// Same surface, radius and uniform border as `SacCard`. Selected: the whole
/// border and a tick take the accent, and [editor] opens inside the card.
class HealthEntryCard extends StatelessWidget {
  final String name;
  final String? subtitle;
  final bool isSelected;
  final bool isExpanded;
  final VoidCallback onTap;

  /// Fields of the selected entry (severity, year, dose, "other" text).
  final List<Widget> editor;
  final String removeLabel;
  final VoidCallback onRemove;

  const HealthEntryCard({
    super.key,
    required this.name,
    this.subtitle,
    required this.isSelected,
    required this.isExpanded,
    required this.onTap,
    required this.editor,
    required this.removeLabel,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context).color;
    final radius = BorderRadius.circular(AppTheme.radiusMD);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: radius,
        border: Border.all(color: isSelected ? accent : c.border),
      ),
      child: AnimatedSize(
        duration: SacMotion.reduceMotionOf(context)
            ? SacMotion.reducedSize
            : SacMotion.standard,
        curve: SacMotion.easeInOut,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              selected: isSelected,
              child: SacInkWell(
                onTap: onTap,
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontSize: SacFontSize.titleMedium,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: c.text,
                              ),
                            ),
                            if (subtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle!,
                                style: TextStyle(
                                  fontSize: SacFontSize.bodySmall,
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      SacStateSwap(
                        duration: SacMotion.press,
                        child: isSelected
                            ? HugeIcon(
                                key: const ValueKey('med-tick-on'),
                                icon: HugeIcons.strokeRoundedCheckmarkCircle02,
                                size: 22,
                                color: accent,
                              )
                            : const SizedBox(
                                key: ValueKey('med-tick-off'),
                                width: 22,
                                height: 22,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (isExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final field in editor) ...[
                      field,
                      const SizedBox(height: 16),
                    ],
                    Divider(height: 1, color: c.border),
                    const SizedBox(height: 4),
                    Center(
                      child: SacButton.text(
                        text: removeLabel,
                        color: c.textSecondary,
                        onPressed: onRemove,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
