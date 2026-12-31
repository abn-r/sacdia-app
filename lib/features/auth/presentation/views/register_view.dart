import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:sacdia_app/core/widgets/sac_pressable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sacdia_app/core/theme/app_colors.dart';
import 'package:sacdia_app/core/theme/app_theme.dart';
import 'package:sacdia_app/core/theme/sac_colors.dart';
import 'package:sacdia_app/core/utils/responsive.dart';
import 'package:sacdia_app/core/utils/validators.dart';
import 'package:sacdia_app/core/widgets/sac_button.dart';
import 'package:sacdia_app/core/widgets/sac_card.dart';
import 'package:sacdia_app/core/widgets/sac_legal_consent.dart';
import 'package:sacdia_app/core/widgets/sac_picker_field.dart';
import 'package:sacdia_app/core/widgets/sac_text_field.dart';
import 'package:sacdia_app/core/widgets/sac_snack_bar.dart';
import 'package:sacdia_app/features/auth/domain/utils/registration_age_gate.dart';
import 'package:sacdia_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:sacdia_app/features/auth/presentation/widgets/auth_sky_wash.dart';
import 'package:sacdia_app/features/auth/presentation/widgets/sac_brand_mark.dart';
import 'package:sacdia_app/features/legal/domain/entities/legal_document.dart';
import 'package:sacdia_app/features/legal/presentation/providers/legal_providers.dart';
import 'package:sacdia_app/core/widgets/sac_date_picker.dart';

/// Versiones y URLs de los documentos legales vigentes, listas para enviar.
typedef _LegalSnapshot = ({
  String termsVersion,
  String privacyVersion,
  String termsUrl,
  String privacyUrl,
});

/// Extrae terms y privacy de [documents]; null si falta alguno (no se puede
/// registrar evidencia sin las dos versiones).
_LegalSnapshot? _legalSnapshot(List<LegalDocument>? documents) {
  if (documents == null) return null;
  LegalDocument? terms;
  LegalDocument? privacy;
  for (final doc in documents) {
    if (doc.documentType == LegalDocumentTypes.terms) terms = doc;
    if (doc.documentType == LegalDocumentTypes.privacy) privacy = doc;
  }
  if (terms == null || privacy == null) return null;
  return (
    termsVersion: terms.version,
    privacyVersion: privacy.version,
    termsUrl: terms.url,
    privacyUrl: privacy.url,
  );
}

/// Llaves de traducción de lo que falta para habilitar «Crear cuenta», en el
/// orden del formulario. El apellido materno es opcional y nunca aparece.
@visibleForTesting
List<String> registerMissingFieldKeys({
  required bool hasName,
  required bool hasPaternalSurname,
  required bool hasBirthday,
  required bool hasValidEmail,
  required bool hasPassword,
  required bool passwordsMatch,
  required bool acceptedLegal,
}) {
  return [
    if (!hasName) 'auth.register.missing_name',
    if (!hasPaternalSurname) 'auth.register.missing_paternal',
    if (!hasBirthday) 'auth.register.missing_birthday',
    if (!hasValidEmail) 'auth.register.missing_email',
    if (!hasPassword)
      'auth.register.missing_password'
    else if (!passwordsMatch)
      'auth.register.missing_password_match',
    if (!acceptedLegal) 'auth.register.missing_terms',
  ];
}

/// Aviso bajo «Crear cuenta» cuando está deshabilitado: dice qué falta.
class _MissingFieldsHint extends StatelessWidget {
  const _MissingFieldsHint({required this.missing});

  final List<String> missing;

  @override
  Widget build(BuildContext context) {
    if (missing.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        'auth.register.missing_hint'.tr(
          namedArgs: {'fields': missing.join(', ')},
        ),
        key: const ValueKey('register_missing_hint'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.sac.textSecondary,
              height: 1.4,
            ),
      ),
    );
  }
}

/// Abre el selector de fecha de nacimiento y devuelve la fecha elegida.
typedef BirthdayPicker = Future<DateTime?> Function(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
});

/// Vista de registro.
///
/// Misma atmósfera que login (cielo azul, CTA cápsula) sin marca ni
/// logos flotantes. [SacTextField] y el acomodo del formulario no cambian.
class RegisterView extends ConsumerStatefulWidget {
  const RegisterView({super.key, @visibleForTesting this.birthdayPicker});

  /// Sustituye el selector de fecha del sistema (solo pruebas).
  final BirthdayPicker? birthdayPicker;

  @override
  ConsumerState<RegisterView> createState() => _RegisterViewState();
}

class _RegisterViewState extends ConsumerState<RegisterView> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _paternalController = TextEditingController();
  final _maternalController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isButtonEnabled = false;
  bool _acceptedLegal = false;

  /// Fecha de nacimiento: obligatoria. Solo se envía al backend para el filtro
  /// de edad mínima; no se guarda.
  DateTime? _birthday;
  bool _showBirthdayError = false;

  /// El servidor rechazó el registro por edad (422). Queda activo mientras
  /// viva la pantalla: cambiar la fecha no lo levanta (el servidor recuerda el
  /// correo).
  bool _blockedByServer = false;

  /// Registro en curso. Es local: `signUp` no pasa el auth a AsyncLoading.
  bool _submitting = false;

  /// Error del último intento. Se copia aquí y se limpia del auth global:
  /// si no, el login lo mostraba al volver.
  String? _serverError;

  /// Último correo visto, para distinguir un cambio de texto de un simple
  /// movimiento del cursor (el listener del controlador dispara en ambos).
  String _lastEmail = '';

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_clearServerErrorOnEmailChange);
    _nameController.addListener(_validateFields);
    _paternalController.addListener(_validateFields);
    _maternalController.addListener(_validateFields);
    _emailController.addListener(_validateFields);
    _passwordController.addListener(_validateFields);
    _confirmPasswordController.addListener(_validateFields);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _paternalController.dispose();
    _maternalController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// El aviso del servidor (p. ej. «correo ya registrado») habla del correo
  /// que se envió: al cambiarlo deja de aplicar.
  void _clearServerErrorOnEmailChange() {
    final email = _emailController.text;
    if (email == _lastEmail) return;
    _lastEmail = email;
    if (_serverError != null) setState(() => _serverError = null);
  }

  bool get _isEmailValid => RegExp(r'^[\w\-.]+@([\w\-]+\.)+[\w\-]{2,}$')
      .hasMatch(_emailController.text.trim());

  bool get _passwordsMatch =>
      _passwordController.text.isNotEmpty &&
      _confirmPasswordController.text.isNotEmpty &&
      _passwordController.text == _confirmPasswordController.text;

  void _validateFields() {
    // El apellido materno es opcional.
    final allFilled = _nameController.text.isNotEmpty &&
        _paternalController.text.isNotEmpty &&
        _emailController.text.isNotEmpty &&
        _passwordController.text.isNotEmpty &&
        _confirmPasswordController.text.isNotEmpty;

    setState(() {
      _isButtonEnabled =
          allFilled && _isEmailValid && _passwordsMatch && _birthday != null;
    });
  }

  /// Qué falta para habilitar «Crear cuenta», ya traducido y en el orden del
  /// formulario. Vacío cuando el botón está habilitado.
  List<String> _missingFields(_LegalSnapshot? legal) {
    return registerMissingFieldKeys(
      hasName: _nameController.text.trim().isNotEmpty,
      hasPaternalSurname: _paternalController.text.trim().isNotEmpty,
      hasBirthday: _birthday != null,
      hasValidEmail: _isEmailValid,
      hasPassword: _passwordController.text.isNotEmpty,
      passwordsMatch: _passwordsMatch,
      acceptedLegal: _acceptedLegal && legal != null,
    ).map((key) => key.tr()).toList();
  }

  bool get _ageGateActive => _blockedByServer;

  /// 13-17: la cuenta nacerá en modo supervisado (necesitará un tutor).
  bool get _showMinorNotice {
    final birthday = _birthday;
    if (birthday == null || _ageGateActive) return false;
    return isSupervisedRegistrationAge(birthday, DateTime.now());
  }

  Future<void> _pickBirthday() async {
    if (_ageGateActive) return;
    final now = DateTime.now();
    final picker = widget.birthdayPicker ??
        (
          BuildContext context, {
          required DateTime initialDate,
          required DateTime firstDate,
          required DateTime lastDate,
        }) =>
            showSacDatePicker(
              context: context,
              initialDate: initialDate,
              firstDate: firstDate,
              lastDate: lastDate,
              initialDatePickerMode:
                  _birthday == null ? DatePickerMode.year : DatePickerMode.day,
            );
    final picked = await picker(
      context,
      firstDate: DateTime(now.year - 110, now.month, now.day),
      lastDate: now,
      initialDate: _birthday ?? DateTime(now.year - 18, now.month, now.day),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _birthday = picked;
      _showBirthdayError = false;
    });
    _validateFields();
  }

  String? _validateConfirmPassword(String? value) {
    return Validators.validatePasswordMatch(
      _passwordController.text,
      value,
    );
  }

  bool _canSubmit(_LegalSnapshot? legal) =>
      _isButtonEnabled && _acceptedLegal && legal != null && !_ageGateActive;

  Future<void> _signUp() async {
    final birthday = _birthday;
    if (birthday == null) {
      setState(() => _showBirthdayError = true);
      return;
    }

    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    // Echo the versions the user actually saw (GET /legal/current), never
    // app-side constants.
    final legal = _legalSnapshot(
      ref.read(currentLegalDocumentsProvider).value,
    );
    if (legal == null || !_acceptedLegal || _submitting) return;

    setState(() {
      _submitting = true;
      _serverError = null;
    });
    final bool success;
    try {
      success = await ref.read(authNotifierProvider.notifier).signUp(
            email: _emailController.text.trim(),
            password: _passwordController.text.trim(),
            name: _nameController.text.trim(),
            paternalSurname: _paternalController.text.trim(),
            // Opcional: vacío = el servidor no recibe el campo.
            maternalSurname: _maternalController.text.trim(),
            acceptedTermsVersion: legal.termsVersion,
            acceptedPrivacyVersion: legal.privacyVersion,
            birthday: formatBirthdayIso(birthday),
          );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
    if (!mounted) return;

    if (!success) {
      final error = ref.read(authNotifierProvider).error;
      ref.read(authNotifierProvider.notifier).clearError();
      if (error is RegistrationAgeBelowMinimum) {
        setState(() => _blockedByServer = true);
        return;
      }
      setState(
          () => _serverError = error?.toString() ?? 'auth.register_error'.tr());
    }

    if (success) {
      context.pop();
      SacSnackBar.show(context, 'auth.register_success'.tr(), isSuccess: true);
      return;
    }
    // On any failure re-fetch the current documents: a LEGAL_VERSION_MISMATCH
    // means they changed while the form was open. The ref.listen in build()
    // clears the checkbox when the versions differ.
    ref.invalidate(currentLegalDocumentsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = _submitting;

    // Reset the consent when the backend publishes different versions than
    // the ones the user checked.
    ref.listen<AsyncValue<List<LegalDocument>>>(currentLegalDocumentsProvider,
        (previous, next) {
      final before = _legalSnapshot(previous?.value);
      final after = _legalSnapshot(next.value);
      if (_acceptedLegal &&
          before != null &&
          after != null &&
          (before.termsVersion != after.termsVersion ||
              before.privacyVersion != after.privacyVersion)) {
        setState(() => _acceptedLegal = false);
      }
    });
    final legalAsync = ref.watch(currentLegalDocumentsProvider);
    final legal = _legalSnapshot(legalAsync.value);
    final legalLoadFailed = legal == null && !legalAsync.isLoading;

    final errorMessage = _serverError;
    final birthdayLabel = _birthday == null
        ? null
        : DateFormat.yMMMMd(Localizations.localeOf(context).toString())
            .format(_birthday!);

    // Responsive title: smaller on very small phones
    final isSmallPhone = Responsive.isSmallPhone(context);
    final titleStyle = isSmallPhone
        ? Theme.of(context).textTheme.headlineLarge
        : Theme.of(context).textTheme.displayMedium;

    return Scaffold(
      backgroundColor: context.sac.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AuthSkyWash(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: Responsive.formPadding(context),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: Responsive.maxFormWidth,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                SacPressable(
                                  listenOnly: true,
                                  child: IconButton(
                                    enableFeedback: false,
                                    onPressed: () => context.pop(),
                                    icon: HugeIcon(
                                      icon: HugeIcons.strokeRoundedArrowLeft01,
                                      color: context.sac.text,
                                    ),
                                    style: IconButton.styleFrom(
                                      backgroundColor: context.sac.surface
                                          .withValues(alpha: 0.86),
                                      minimumSize: const Size(44, 44),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    'auth.register_title'.tr(),
                                    style: titleStyle?.copyWith(
                                      letterSpacing: -0.6,
                                      height: 1.05,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          const SacBrandHairline(),
                          const SizedBox(height: 24),

                          // Name fields
                          SacTextField(
                            controller: _nameController,
                            label: 'auth.name_label'.tr(),
                            hint: 'auth.name_hint'.tr(),
                            keyboardType: TextInputType.name,
                            prefixIcon: HugeIcons.strokeRoundedUser,
                            validator: Validators.validateName,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 16),

                          // Surnames: stacked so the «(opcional)» label of the
                          // maternal one never misaligns a half-width row.
                          SacTextField(
                            controller: _paternalController,
                            label: 'auth.paternal_surname_label'.tr(),
                            hint: 'auth.paternal_surname_hint'.tr(),
                            keyboardType: TextInputType.name,
                            validator: (v) => Validators.validateRequired(
                                v, 'auth.paternal_surname_field_name'.tr()),
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 16),
                          SacTextField(
                            controller: _maternalController,
                            label: 'auth.maternal_surname_label'.tr(),
                            hint: 'auth.maternal_surname_hint'.tr(),
                            keyboardType: TextInputType.name,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 16),

                          // Fecha de nacimiento (obligatoria, FP-65)
                          SacPickerField(
                            label: 'auth.register.birthday_label'.tr(),
                            hint: 'auth.register.birthday_hint'.tr(),
                            icon: HugeIcons.strokeRoundedCalendar03,
                            selectedName: birthdayLabel,
                            errorText: _showBirthdayError
                                ? 'auth.register.birthday_required'.tr()
                                : null,
                            // Bloqueado por edad: la fecha ya no se puede
                            // cambiar (no levantaría el bloqueo).
                            enabled: !isLoading && !_ageGateActive,
                            onTap: _pickBirthday,
                          ),
                          if (_showMinorNotice) ...[
                            const SizedBox(height: 8),
                            Text(
                              'auth.register.minor_notice'.tr(),
                              key: const ValueKey('register_minor_notice'),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: context.sac.textSecondary,
                                    height: 1.4,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 16),

                          if (_ageGateActive)
                            _AgeGatePanel(
                              onBack: () => context.pop(),
                            )
                          else ...[
                            // Email
                            SacTextField(
                              controller: _emailController,
                              autofillHints: const [AutofillHints.email],
                              label: 'auth.email_label'.tr(),
                              hint: 'auth.email_hint'.tr(),
                              keyboardType: TextInputType.emailAddress,
                              prefixIcon: HugeIcons.strokeRoundedMail01,
                              validator: Validators.validateEmail,
                              textInputAction: TextInputAction.next,
                            ),
                            const SizedBox(height: 16),

                            // Password
                            SacTextField(
                              controller: _passwordController,
                              autofillHints: const [AutofillHints.newPassword],
                              label: 'auth.password_label'.tr(),
                              helperText: 'auth.password_hint'.tr(),
                              obscureText: true,
                              prefixIcon: HugeIcons.strokeRoundedLockKey,
                              validator: Validators.validatePassword,
                              textInputAction: TextInputAction.next,
                              onChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 8),

                            // Password strength indicator
                            _PasswordStrengthIndicator(
                              password: _passwordController.text,
                            ),
                            const SizedBox(height: 16),

                            // Confirm password
                            SacTextField(
                              controller: _confirmPasswordController,
                              autofillHints: const [AutofillHints.newPassword],
                              label: 'auth.confirm_password_label'.tr(),
                              hint: 'auth.confirm_password_hint'.tr(),
                              obscureText: true,
                              prefixIcon: HugeIcons.strokeRoundedLockKey,
                              validator: _validateConfirmPassword,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) =>
                                  _canSubmit(legal) ? _signUp() : null,
                            ),
                            const SizedBox(height: 16),

                            // Legal consent (evidence of acceptance)
                            if (legal != null)
                              SacLegalConsentCheckbox(
                                value: _acceptedLegal,
                                enabled: !isLoading,
                                termsUrl: legal.termsUrl,
                                privacyUrl: legal.privacyUrl,
                                onChanged: (value) =>
                                    setState(() => _acceptedLegal = value),
                              )
                            else if (legalLoadFailed)
                              _LegalLoadError(
                                onRetry: () => ref
                                    .invalidate(currentLegalDocumentsProvider),
                              )
                            else
                              const SizedBox(height: 48),
                            const SizedBox(height: 24),

                            // Error message
                            if (errorMessage != null) ...[
                              SacCard(
                                backgroundColor: context.sac.errorContainer,
                                borderColor: context.sac.onErrorContainer
                                    .withValues(alpha: 0.3),
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    HugeIcon(
                                      icon: HugeIcons.strokeRoundedAlert02,
                                      size: 20,
                                      color: context.sac.onErrorContainer,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        errorMessage,
                                        style: TextStyle(
                                          color: context.sac.onErrorContainer,
                                          fontSize: SacFontSize.titleSmall,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],

                            // Register button
                            SacButton(
                              text: 'auth.register_button'.tr(),
                              variant: SacButtonVariant.primary,
                              size: SacButtonSize.large,
                              fullWidth: true,
                              backgroundColor: AppColors.loginBrandBlue,
                              borderRadius: AppTheme.radiusFull,
                              isLoading: isLoading,
                              isEnabled: _canSubmit(legal),
                              onPressed: _canSubmit(legal) ? _signUp : null,
                            ),
                            if (!_canSubmit(legal) && !isLoading)
                              _MissingFieldsHint(
                                missing: _missingFields(legal),
                              ),
                          ],
                          const SizedBox(height: 24),

                          Center(
                            child: RichText(
                              text: TextSpan(
                                text: 'auth.have_account'.tr(),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: context.sac.textSecondary,
                                    ),
                                children: [
                                  TextSpan(
                                    text: 'auth.login_link'.tr(),
                                    style: TextStyle(
                                      color: context.sac.link,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    recognizer: TapGestureRecognizer()
                                      ..onTap = () => context.pop(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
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

/// Pantalla de bloqueo de registro por edad (FP-65).
///
/// Se muestra solo cuando el servidor responde 422
/// `AUTH_REGISTRATION_AGE_BELOW_MINIMUM`; no ofrece corregir la fecha.
class _AgeGatePanel extends StatelessWidget {
  final VoidCallback onBack;

  const _AgeGatePanel({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('register_age_gate'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SacCard(
          backgroundColor: context.sac.warningContainer,
          borderColor: context.sac.onWarningContainer.withValues(alpha: 0.3),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedUserGroup,
                    size: 22,
                    color: context.sac.onWarningContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'auth.register.age_gate.title'.tr(),
                      style: TextStyle(
                        color: context.sac.onWarningContainer,
                        fontSize: SacFontSize.titleMedium,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'auth.register.age_gate.message'.tr(),
                style: TextStyle(
                  color: context.sac.onWarningContainer,
                  fontSize: SacFontSize.titleMedium,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'auth.register.age_gate.hint'.tr(),
                style: TextStyle(
                  color: context.sac.onWarningContainer,
                  fontSize: SacFontSize.bodyMedium,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SacButton.ghost(
          text: 'auth.register.age_gate.back'.tr(),
          textColor: context.sac.link,
          onPressed: onBack,
        ),
      ],
    );
  }
}

/// Error al cargar los documentos legales vigentes, con reintento. Mientras
/// dure, el registro queda deshabilitado.
class _LegalLoadError extends StatelessWidget {
  final VoidCallback onRetry;

  const _LegalLoadError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        HugeIcon(
          icon: HugeIcons.strokeRoundedAlert02,
          size: 20,
          color: context.sac.onErrorContainer,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'auth.legal.load_error'.tr(),
            style: TextStyle(
                color: context.sac.onErrorContainer,
                fontSize: SacFontSize.titleSmall),
          ),
        ),
        SacButton.ghost(
          text: 'auth.legal.retry'.tr(),
          textColor: context.sac.link,
          onPressed: onRetry,
        ),
      ],
    );
  }
}

/// Indicador de fortaleza de contraseña con 4 segmentos.
///
/// Criterios: longitud >= 6, mayúsculas, números, caracteres especiales.
/// Colores: rojo (débil) → ámbar (media) → esmeralda (fuerte).
class _PasswordStrengthIndicator extends StatelessWidget {
  final String password;

  const _PasswordStrengthIndicator({required this.password});

  int get _strength {
    if (password.isEmpty) return 0;
    final rulesMet = [
      password.length >= Validators.newPasswordMinLength,
      password.contains(RegExp(r'[A-Z]')) &&
          password.contains(RegExp(r'[a-z]')),
      password.contains(RegExp(r'[0-9]')),
      password.contains(Validators.newPasswordSymbol),
    ].where((met) => met).length;
    // Nunca «Buena» mientras el formulario todavía rechaza la contraseña.
    if (rulesMet < 4) return rulesMet < 3 ? 1 : 2;
    return password.length >= 16 ? 4 : 3;
  }

  String get _label {
    switch (_strength) {
      case 0:
        return '';
      case 1:
        return 'auth.password_strength_very_weak'.tr();
      case 2:
        return 'auth.password_strength_weak'.tr();
      case 3:
        return 'auth.password_strength_good'.tr();
      case 4:
        return 'auth.password_strength_strong'.tr();
      default:
        return '';
    }
  }

  Color _segmentColor(int index, BuildContext context) {
    if (index >= _strength) return context.sac.borderLight;
    switch (_strength) {
      case 1:
        return AppColors.error;
      case 2:
        return AppColors.accent;
      case 3:
        return AppColors.accent;
      case 4:
        return AppColors.secondary;
      default:
        return context.sac.borderLight;
    }
  }

  Color _labelColor(BuildContext context) {
    return switch (_strength) {
      1 => context.sac.onErrorContainer,
      2 || 3 => context.sac.onWarningContainer,
      4 => context.sac.onSuccessContainer,
      _ => context.sac.textTertiary,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: List.generate(4, (index) {
            return Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 4,
                margin: EdgeInsets.only(right: index < 3 ? 4 : 0),
                decoration: BoxDecoration(
                  color: _segmentColor(index, context),
                  borderRadius: BorderRadius.circular(AppTheme.radiusHairline),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 6),
        Text(
          _label,
          style: TextStyle(
            fontSize: SacFontSize.bodySmall,
            fontWeight: FontWeight.w500,
            color: _labelColor(context),
          ),
        ),
      ],
    );
  }
}
