import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/sac_button.dart';
import '../../../../core/widgets/sac_card.dart';
import '../../../../core/widgets/sac_notice.dart';
import '../../../../core/widgets/sac_text_field.dart';
import '../providers/majority_release_providers.dart';

/// Paso de correo de `/release` (`POST /users/me/release/email`; uno sin
/// verificar basta, R5). Va sobre el consentimiento de la compuerta legal.
///
/// El formulario solo se muestra con [needsEmail]; la pista de verificación
/// aparece apenas se guarda el correo, aunque el `/auth/me` que lo confirma
/// llegue un instante después.
class ReleaseEmailStep extends ConsumerStatefulWidget {
  const ReleaseEmailStep({super.key, required this.needsEmail});

  final bool needsEmail;

  @override
  ConsumerState<ReleaseEmailStep> createState() => _ReleaseEmailStepState();
}

class _ReleaseEmailStepState extends ConsumerState<ReleaseEmailStep> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _controller.text.trim().toLowerCase();
    await ref.read(releaseControllerProvider.notifier).addEmail(email);
  }

  @override
  Widget build(BuildContext context) {
    final action = ref.watch(releaseControllerProvider);
    final c = context.sac;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (action.emailAdded)
          SacNotice(
            key: const ValueKey('release_email_added'),
            text: 'release.email.added_hint'.tr(),
            tone: SacNoticeTone.success,
            liveRegion: true,
          ),
        if (action.emailAdded && widget.needsEmail) const SizedBox(height: 16),
        if (widget.needsEmail)
          SacCard(
            key: const ValueKey('release_step_email'),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'release.email.title'.tr(),
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'release.email.body'.tr(),
                    style: textTheme.bodyMedium
                        ?.copyWith(color: c.textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  SacTextField(
                    key: const ValueKey('release_email_field'),
                    controller: _controller,
                    label: 'release.email.label'.tr(),
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    enabled: !action.addingEmail,
                    validator: (v) => Validators.validateEmail(v?.trim()),
                    onSubmitted: (_) => _submit(),
                  ),
                  if (action.emailError != null) ...[
                    const SizedBox(height: 8),
                    SacNotice(
                      key: const ValueKey('release_email_error'),
                      text: action.emailError!,
                      tone: SacNoticeTone.error,
                      liveRegion: true,
                    ),
                  ],
                  const SizedBox(height: 12),
                  SacButton(
                    key: const ValueKey('release_email_submit'),
                    text: 'release.email.submit'.tr(),
                    variant: SacButtonVariant.primary,
                    fullWidth: true,
                    borderRadius: AppTheme.radiusFull,
                    isLoading: action.addingEmail,
                    isEnabled: !action.addingEmail,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
