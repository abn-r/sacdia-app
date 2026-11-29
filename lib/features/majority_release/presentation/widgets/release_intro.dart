import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/sac_notice.dart';
import '../../../auth/domain/entities/principal_info.dart';

/// Introducción de `/release`, que ocupa el encabezado de la compuerta legal
/// adulta: «Eres mayor de edad y aún no has reclamado tu cuenta» y, según el
/// estado, el plazo (pendiente) o el aviso de pausa (congelado).
///
/// Jamás promete un borrado automático ni muestra una fecha de purga (R6).
class ReleaseIntro extends StatelessWidget {
  const ReleaseIntro({super.key, required this.release, this.now});

  final ReleaseInfo? release;

  /// Inyectable para pruebas; por defecto `DateTime.now()`.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = SacAccent.of(context);
    final c = context.sac;
    final frozen = release?.isFrozen ?? false;
    final days = release?.daysLeftAt(now ?? DateTime.now());
    final frozenAt = release?.frozenAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: accent.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppTheme.radiusMD),
            ),
            alignment: Alignment.center,
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedUserCheck01,
              size: 28,
              color: accent.color,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'release.title'.tr(),
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'release.body'.tr(),
          textAlign: TextAlign.center,
          style: textTheme.bodyLarge?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: 20),
        if (frozen) ...[
          SacNotice(
            key: const ValueKey('release_frozen_notice'),
            text: 'release.frozen_notice'.tr(),
            tone: SacNoticeTone.info,
          ),
          if (frozenAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'release.frozen.since'.tr(namedArgs: {
                'date': SacDateFormatter.dateTime(frozenAt),
              }),
              key: const ValueKey('release_frozen_since'),
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: c.textTertiary),
            ),
          ],
        ] else if (days != null)
          SacNotice(
            key: const ValueKey('release_deadline'),
            text: days == 0
                ? 'release.deadline_today'.tr()
                : 'release.deadline'.tr(namedArgs: {'days': '$days'}),
            tone: SacNoticeTone.warning,
          ),
      ],
    );
  }
}
