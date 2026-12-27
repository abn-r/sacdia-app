import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/animations/motion_tokens.dart';
import 'package:sacdia_app/core/animations/staggered_list_animation.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/constants/app_constants.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_accent.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/icon_helper.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/utils/validators.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/core/widgets/sac_legal_consent.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/auth/presentation/providers/login_notice_provider.dart';
import 'package:sacdia_app/features/auth/presentation/theme/auth_tokens.dart';
import 'package:sacdia_app/features/auth/presentation/widgets/auth_sky_wash.dart';
import 'package:sacdia_app/features/auth/presentation/widgets/login_club_constellation.dart';
import 'package:sacdia_app/features/auth/presentation/widgets/sac_brand_mark.dart';
import 'package:sacdia_app/features/auth/presentation/widgets/social_sign_in_buttons.dart';

/// Vista de login.
///
/// Canvas blanco (igual que el resto de la app), marca del icono SACDIA,
/// [SacTextField] sin cambios, CTA cápsula en azul del logo.
class LoginView extends ConsumerStatefulWidget {
  const LoginView({super.key});

  @override
  ConsumerState<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends ConsumerState<LoginView> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _identifierFocus = FocusNode();
  final _passwordFocus = FocusNode();

  static const _maxFailedAttempts = 3;
  static const _cooldownSeconds = 30;

  int _failedAttempts = 0;
  int _cooldownRemaining = 0;
  Timer? _cooldownTimer;

  bool get _isCoolingDown => _cooldownRemaining > 0;

  @override
  void initState() {
    super.initState();
    // Si el login falló (p. ej. `/auth/me` dio error) la pantalla se reconstruye:
    // lo que se había escrito se recupera. La contraseña nunca se guarda.
    _identifierController.text = ref.read(lastLoginIdentifierProvider);
    _identifierFocus.addListener(_onFieldFocusChanged);
    _passwordFocus.addListener(_onFieldFocusChanged);
  }

  void _onFieldFocusChanged() {
    if (mounted) setState(() {});
  }

  void _hideKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _dismissKeyboardOnOutsideTap(PointerDownEvent _) {
    _hideKeyboard();
  }

  void _focusPassword() {
    _passwordFocus.requestFocus();
  }

  void _submitFromKeyboard() {
    _hideKeyboard();
    _signIn();
  }

  void _startCooldown() {
    setState(() => _cooldownRemaining = _cooldownSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cooldownRemaining--;
        if (_cooldownRemaining <= 0) {
          timer.cancel();
          _failedAttempts = 0;
        }
      });
    });
  }

  @override
  void dispose() {
    _identifierFocus.removeListener(_onFieldFocusChanged);
    _passwordFocus.removeListener(_onFieldFocusChanged);
    _identifierFocus.dispose();
    _passwordFocus.dispose();
    _identifierController.dispose();
    _passwordController.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_isCoolingDown ||
        ref.read(authNotifierProvider).isLoading ||
        ref.read(socialSignInInFlightProvider)) {
      return;
    }
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    await ref.read(authNotifierProvider.notifier).signIn(
          identifier: _identifierController.text.trim(),
          password: _passwordController.text.trim(),
        );

    if (!mounted) return;
    final authState = ref.read(authNotifierProvider);
    if (authState.hasError) {
      _failedAttempts++;
      if (_failedAttempts >= _maxFailedAttempts) {
        _startCooldown();
      }
    } else {
      _failedAttempts = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isLoading = authState.isLoading;
    final socialInFlight = ref.watch(socialSignInInFlightProvider);
    // `AuthNotifier` ya deja un mensaje traducido (String); cualquier otro
    // objeto (p. ej. una Exception) cae al mensaje genérico, nunca se imprime.
    final authError = authState.error;
    final errorMessage = authState.hasError
        ? (authError is String && authError.isNotEmpty
            ? authError
            : 'auth.login_error'.tr())
        : null;
    final notice = ref.watch(loginNoticeProvider);
    final cooldownMessage = _isCoolingDown
        ? 'auth.cooldown_message'
            .tr(namedArgs: {'seconds': '$_cooldownRemaining'})
        : null;

    final logoSize = (Responsive.isLandscape(context) ? 72.0 : 108.0) * 1.2;
    final logoBottomSpacing = Responsive.authLogoBottomSpacing(context);
    final reduceMotion = SacMotion.reduceMotionOf(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: context.sac.background,
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const AuthSkyWash(),
                        const Positioned.fill(
                          child: LoginClubConstellation(),
                        ),
                        SafeArea(
                          child: Padding(
                            padding: Responsive.formPadding(context),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: Responsive.maxFormWidth,
                              ),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const SizedBox(height: 24),
                                    StaggeredColumn(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      initialDelay: Duration.zero,
                                      staggerDelay: SacMotion.stagger,
                                      duration: SacMotion.standard,
                                      slideOffset: 8,
                                      animate: !reduceMotion,
                                      children: [
                                        Center(
                                          child: Hero(
                                            tag: AuthTokens.brandMarkHeroTag,
                                            child: SacBrandMark(size: logoSize),
                                          ),
                                        ),
                                        SizedBox(height: logoBottomSpacing),
                                        Column(
                                          children: [
                                            Text(
                                              'SACDIA',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .displayMedium
                                                  ?.copyWith(
                                                    letterSpacing: -0.6,
                                                    height: 1.05,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                              textAlign: TextAlign.center,
                                            ),
                                            const SizedBox(height: 8),
                                            const SacBrandHairline(),
                                            const SizedBox(height: 8),
                                            Text(
                                              'auth.login_subtitle'.tr(),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    color: context
                                                        .sac.textSecondary,
                                                  ),
                                              textAlign: TextAlign.center,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 32),
                                        SacTextField(
                                          controller: _identifierController,
                                          focusNode: _identifierFocus,
                                          label: 'auth.login.identifier.label'
                                              .tr(),
                                          hint:
                                              'auth.login.identifier.hint'.tr(),
                                          // Texto libre: un usuario no es un
                                          // correo. Sin autocorrección ni
                                          // mayúsculas automáticas.
                                          keyboardType: TextInputType.text,
                                          autofillHints: const [
                                            AutofillHints.username
                                          ],
                                          autocorrect: false,
                                          prefixIcon:
                                              HugeIcons.strokeRoundedUser,
                                          validator: Validators
                                              .validateLoginIdentifier,
                                          textInputAction: TextInputAction.next,
                                          onEditingComplete: _focusPassword,
                                          onTapOutside:
                                              _dismissKeyboardOnOutsideTap,
                                        ),
                                        const SizedBox(height: 16),
                                        SacTextField(
                                          controller: _passwordController,
                                          autofillHints: const [
                                            AutofillHints.password
                                          ],
                                          focusNode: _passwordFocus,
                                          label: 'auth.password_label'.tr(),
                                          hint: 'auth.password_hint_login'.tr(),
                                          obscureText: true,
                                          prefixIcon:
                                              HugeIcons.strokeRoundedLockKey,
                                          validator:
                                              Validators.validateLoginPassword,
                                          textInputAction: TextInputAction.send,
                                          onEditingComplete: _hideKeyboard,
                                          onSubmitted: (_) => _signIn(),
                                          onTapOutside:
                                              _dismissKeyboardOnOutsideTap,
                                        ),
                                        const SizedBox(height: 4),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          // SacButton.text ya garantiza 44pt de
                                          // alto táctil (kSacMinTapTarget).
                                          child: SacButton.text(
                                            text: 'auth.forgot_password'.tr(),
                                            color: context.sac.link,
                                            onPressed: () => context.push(
                                                RouteNames.forgotPassword),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    if (errorMessage != null &&
                                        !_isCoolingDown) ...[
                                      Semantics(
                                        liveRegion: true,
                                        container: true,
                                        child: SacCard(
                                          backgroundColor:
                                              context.sac.errorContainer,
                                          borderColor: context
                                              .sac.onErrorContainer
                                              .withValues(alpha: 0.3),
                                          padding: const EdgeInsets.all(12),
                                          child: Row(
                                            children: [
                                              HugeIcon(
                                                icon: HugeIcons
                                                    .strokeRoundedAlert02,
                                                size: 20,
                                                color: context
                                                    .sac.onErrorContainer,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  errorMessage,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        color: context.sac
                                                            .onErrorContainer,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                    ],
                                    if (notice != null) ...[
                                      _LoginNoticeCard(
                                        message: switch (notice) {
                                          LoginNotice.supervisedAccessRevoked =>
                                            'auth.login.notice.supervised_access_revoked'
                                                .tr(),
                                          LoginNotice.passwordChanged =>
                                            'auth.login.notice.password_changed'
                                                .tr(),
                                        },
                                        onDismiss: () => ref
                                            .read(loginNoticeProvider.notifier)
                                            .state = null,
                                      ),
                                      const SizedBox(height: 16),
                                    ],
                                    if (cooldownMessage != null) ...[
                                      Semantics(
                                        liveRegion: true,
                                        container: true,
                                        child: SacCard(
                                          backgroundColor:
                                              context.sac.warningContainer,
                                          borderColor: context
                                              .sac.onWarningContainer
                                              .withValues(alpha: 0.3),
                                          padding: const EdgeInsets.all(12),
                                          child: Row(
                                            children: [
                                              HugeIcon(
                                                icon: HugeIcons
                                                    .strokeRoundedClock01,
                                                size: 20,
                                                color: context
                                                    .sac.onWarningContainer,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  cooldownMessage,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        color: context.sac
                                                            .onWarningContainer,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                    ],
                                    SacButton(
                                      text: 'auth.submit_idle'.tr(),
                                      variant: SacButtonVariant.primary,
                                      size: SacButtonSize.large,
                                      fullWidth: true,
                                      backgroundColor: AppColors.loginBrandBlue,
                                      borderRadius: AppTheme.radiusFull,
                                      isLoading: isLoading,
                                      isEnabled:
                                          !_isCoolingDown && !socialInFlight,
                                      onPressed: _signIn,
                                    ),
                                    SocialSignInButtons(
                                      enabled: !_isCoolingDown,
                                    ),
                                    const SizedBox(height: 16),
                                    // Static notice, not acceptance evidence:
                                    // acceptance is recorded at register and
                                    // by the legal gate.
                                    const SacLegalNoticeText(
                                      termsUrl: AppConstants.termsUrl,
                                      privacyUrl: AppConstants.privacyPolicyUrl,
                                    ),
                                    const SizedBox(height: 12),
                                    Center(
                                      child: RichText(
                                        text: TextSpan(
                                          text: 'auth.no_account'.tr(),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color:
                                                    context.sac.textSecondary,
                                              ),
                                          children: [
                                            TextSpan(
                                              text: 'auth.register_link'.tr(),
                                              style: TextStyle(
                                                color: context.sac.link,
                                                fontWeight: FontWeight.w700,
                                              ),
                                              recognizer: TapGestureRecognizer()
                                                ..onTap = () => context
                                                    .push(RouteNames.register),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    // Entrada del teléfono de un menor de 13:
                                    // se vincula escaneando el QR de su tutor.
                                    Center(
                                      child: SacButton.text(
                                        key:
                                            const ValueKey('login_pair_device'),
                                        text: 'device.pair.entry'.tr(),
                                        color: context.sac.textSecondary,
                                        onPressed: isLoading || socialInFlight
                                            ? null
                                            : () => context
                                                .push(RouteNames.devicePair),
                                      ),
                                    ),
                                    // Fase 4: quien fue liberado al cumplir la
                                    // mayoría de edad y no tiene credenciales
                                    // reclama su cuenta con un código.
                                    Center(
                                      child: SacButton.text(
                                        key:
                                            const ValueKey('login_adult_claim'),
                                        text: 'adult_claim.login_entry'.tr(),
                                        color: context.sac.textSecondary,
                                        onPressed: isLoading || socialInFlight
                                            ? null
                                            : () => context
                                                .push(RouteNames.adultClaim),
                                      ),
                                    ),
                                    const SizedBox(height: 32),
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
              },
            ),
          ),
          if (keyboardOpen)
            TextFieldTapRegion(
              child: _LoginKeyboardBar(
                canGoNext: _identifierFocus.hasFocus,
                canSubmit: !_isCoolingDown && !isLoading && !socialInFlight,
                onNext: _focusPassword,
                onSubmit: _submitFromKeyboard,
                onHide: _hideKeyboard,
              ),
            ),
        ],
      ),
    );
  }
}

/// Aviso de una sola vez sobre por qué se cerró la sesión (p. ej. el tutor
/// cambió el acceso del menor). Se descarta con la X o al intentar entrar.
class _LoginNoticeCard extends StatelessWidget {
  const _LoginNoticeCard({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final accent = SacAccent.of(context);
    return SacCard(
      backgroundColor: accent.light,
      borderColor: accent.color.withValues(alpha: 0.3),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      child: Row(
        children: [
          HugeIcon(
            icon: HugeIcons.strokeRoundedInformationCircle,
            size: 20,
            color: accent.color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(color: context.sac.text),
            ),
          ),
          IconButton(
            tooltip: 'common.close'.tr(),
            onPressed: onDismiss,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedCancel01,
              size: 18,
              color: context.sac.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginKeyboardBar extends StatelessWidget {
  const _LoginKeyboardBar({
    required this.canGoNext,
    required this.canSubmit,
    required this.onNext,
    required this.onSubmit,
    required this.onHide,
  });

  final bool canGoNext;
  final bool canSubmit;
  final VoidCallback onNext;
  final VoidCallback onSubmit;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.sac.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.sac.border)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              _LoginKeyboardAction(
                icon: HugeIcons.strokeRoundedArrowDown01,
                label: 'common.next'.tr(),
                enabled: canGoNext,
                onTap: onNext,
              ),
              _LoginKeyboardAction(
                icon: HugeIcons.strokeRoundedSent,
                label: 'auth.keyboard_send'.tr(),
                enabled: canSubmit,
                onTap: onSubmit,
              ),
              const Spacer(),
              _LoginKeyboardAction(
                icon: HugeIcons.strokeRoundedKeyboard,
                label: 'auth.keyboard_hide'.tr(),
                enabled: true,
                onTap: onHide,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginKeyboardAction extends StatelessWidget {
  const _LoginKeyboardAction({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final HugeIconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? AppColors.loginBrandBlue : context.sac.textTertiary;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: ExcludeSemantics(
        child: SacPressable(
          enabled: enabled,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HugeIcon(icon: icon, size: 18, color: color),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
