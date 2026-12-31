import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/auth/presentation/widgets/auth_sky_wash.dart';

/// Segundo paso del login cuando la cuenta tiene la verificación en dos pasos
/// activa (TOTP).
///
/// Un solo campo numérico (no seis cajas): admite pegar y el autocompletado
/// de código del sistema (`oneTimeCode`, también el gestor de contraseñas de
/// iOS). Al completar los 6 dígitos se envía solo. El error vive bajo el campo
/// y vacía el código para reintentar. Sin flecha atrás: la única salida es
/// «Usar otra cuenta», que cierra la sesión restringida.
class MfaChallengeView extends ConsumerStatefulWidget {
  const MfaChallengeView({super.key});

  @override
  ConsumerState<MfaChallengeView> createState() => _MfaChallengeViewState();
}

class _MfaChallengeViewState extends ConsumerState<MfaChallengeView> {
  static const _codeLength = 6;

  final _codeController = TextEditingController();
  final _codeFocus = FocusNode();
  String? _errorMessage;
  bool _isSubmitting = false;
  bool _isCancelling = false;

  bool get _isBusy => _isSubmitting || _isCancelling;

  @override
  void initState() {
    super.initState();
    _codeController.addListener(_onCodeChanged);
  }

  @override
  void dispose() {
    _codeController
      ..removeListener(_onCodeChanged)
      ..dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _onCodeChanged() {
    // Rebuild for the button state; clear a stale error as soon as they type.
    setState(() {
      if (_codeController.text.isNotEmpty) _errorMessage = null;
    });
    if (_codeController.text.length == _codeLength) _submit();
  }

  Future<void> _submit() async {
    final code = _codeController.text;
    if (_isBusy || code.length != _codeLength) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    final error =
        await ref.read(authNotifierProvider.notifier).verifyMfaCode(code);
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _errorMessage = error;
    });
    if (error != null) {
      HapticFeedback.mediumImpact();
      _codeController.clear();
      // The field is still disabled until this rebuild lands; a disabled
      // field ignores focus requests, so wait for the frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _codeFocus.requestFocus();
      });
    }
  }

  Future<void> _cancel() async {
    if (_isBusy) return;
    setState(() => _isCancelling = true);
    await ref.read(authNotifierProvider.notifier).cancelMfaChallenge();
    if (mounted) setState(() => _isCancelling = false);
  }

  @override
  Widget build(BuildContext context) {
    final isSmallPhone = Responsive.isSmallPhone(context);
    final textTheme = Theme.of(context).textTheme;
    final titleStyle =
        isSmallPhone ? textTheme.headlineLarge : textTheme.displayMedium;
    final errorMessage = _errorMessage;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: context.sac.background,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const AuthSkyWash(),
            SafeArea(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: Responsive.formPadding(context).copyWith(top: 56),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: Responsive.maxFormWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ExcludeSemantics(
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: context.sac.surface,
                                borderRadius:
                                    BorderRadius.circular(AppTheme.radiusMD),
                              ),
                              child: const Center(
                                child: HugeIcon(
                                  icon: HugeIcons.strokeRoundedSecurityCheck,
                                  size: 28,
                                  color: AppColors.loginBrandBlueDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Semantics(
                          header: true,
                          child: Text(
                            'auth.mfa.title'.tr(),
                            style: titleStyle?.copyWith(
                              letterSpacing: -0.6,
                              height: 1.05,
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'auth.mfa.description'.tr(),
                          style: textTheme.bodyMedium?.copyWith(
                            color: context.sac.textSecondary,
                            height: 1.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),
                        SacTextField(
                          controller: _codeController,
                          focusNode: _codeFocus,
                          label: 'auth.mfa.code_label'.tr(),
                          hint: 'auth.mfa.code_hint'.tr(),
                          prefixIcon: HugeIcons.strokeRoundedSmartPhone01,
                          keyboardType: TextInputType.number,
                          autocorrect: false,
                          autofocus: true,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          enabled: !_isBusy,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(_codeLength),
                          ],
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                        ),
                        if (errorMessage != null) ...[
                          const SizedBox(height: 8),
                          Semantics(
                            liveRegion: true,
                            container: true,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                HugeIcon(
                                  icon: HugeIcons.strokeRoundedAlert02,
                                  size: 18,
                                  color: context.sac.error,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    errorMessage,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: context.sac.error,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SacButton(
                          text: 'auth.mfa.verify'.tr(),
                          variant: SacButtonVariant.primary,
                          size: SacButtonSize.large,
                          fullWidth: true,
                          backgroundColor: AppColors.loginBrandBlue,
                          borderRadius: AppTheme.radiusFull,
                          isLoading: _isSubmitting,
                          isEnabled: !_isCancelling &&
                              _codeController.text.length == _codeLength,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'auth.mfa.lost_access'.tr(),
                          style: textTheme.bodySmall?.copyWith(
                            color: context.sac.textSecondary,
                            height: 1.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: SacButton.ghost(
                            text: 'auth.mfa.use_another_account'.tr(),
                            textColor: context.sac.link,
                            isLoading: _isCancelling,
                            onPressed: _isSubmitting ? null : _cancel,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
