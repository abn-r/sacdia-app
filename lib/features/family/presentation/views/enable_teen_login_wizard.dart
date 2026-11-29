import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/config/route_names.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/sac_accent.dart';
import '../../../../core/theme/sac_colors.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/sac_button.dart';
import '../../../../core/widgets/sac_frosted_footer.dart';
import '../../../../core/widgets/sac_list_row.dart';
import '../../../../core/widgets/sac_loading.dart';
import '../../../../core/widgets/sac_snack_bar.dart';
import '../../../../core/widgets/sac_text_field.dart';
import '../../../../core/widgets/sac_top_bar.dart';
import '../../../../core/widgets/sac_value_row.dart';
import '../../../../core/widgets/status_progress/status_progress.dart';
import '../../../auth/presentation/providers/acting_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/dependent.dart';
import '../../domain/entities/supervised_login.dart';
import '../../domain/usecases/enable_supervised_login.dart';
import '../family_error_messages.dart';
import '../providers/family_providers.dart';
import '../widgets/new_password_fields.dart';

/// ¿Puede el asistente activar el acceso propio de [summary]?
///
/// Solo si el servidor marcó que alcanzó la edad mínima y aún no lo tiene
/// (`age_milestone_reached`), no está congelado, el tutor lo es de verdad
/// (consentimiento verificado) y entra por el modo del tutor. El servidor sigue
/// siendo la autoridad (422 `SUPERVISED_LOGIN_AGE_OUT_OF_RANGE` / `NOT_ELIGIBLE`).
bool canEnableTeenLogin(DependentSummary summary) =>
    !summary.frozen &&
    summary.ageMilestoneReached &&
    summary.accessMode == AccessMode.guardianManaged &&
    summary.supervisedLogin == null &&
    summary.guardianship.isVerified;

enum _Step { choose, credentials, result }

/// Asistente "Darle acceso propio" a un menor (FP3-33).
///
/// 1. Qué cambia y cómo entrará (método: usuario o correo) → 2. datos de
/// acceso (contraseña y, con correo, el correo) con la acción final y su
/// consecuencia junto al botón → resultado con el usuario generado. Si el
/// tutor estaba actuando por ese menor, al terminar sale del modo y vuelve a
/// su lista.
class EnableTeenLoginWizard extends ConsumerStatefulWidget {
  const EnableTeenLoginWizard({super.key, required this.dependentId});

  final String dependentId;

  @override
  ConsumerState<EnableTeenLoginWizard> createState() =>
      _EnableTeenLoginWizardState();
}

class _EnableTeenLoginWizardState extends ConsumerState<EnableTeenLoginWizard> {
  final _credentialsKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  _Step _step = _Step.choose;
  SupervisedLoginMethod _method = SupervisedLoginMethod.handle;
  bool _busy = false;
  String? _error;
  EnabledSupervisedLogin? _result;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _go(_Step step) => setState(() {
        _step = step;
        _error = null;
      });

  void _back() {
    if (_busy) return;
    switch (_step) {
      case _Step.choose:
        context.pop();
      case _Step.credentials:
        _go(_Step.choose);
      case _Step.result:
        break;
    }
  }

  Future<void> _activate() async {
    if (_busy) return;
    if (_credentialsKey.currentState?.validate() != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(familyActionsProvider).enableSupervisedLogin(
          EnableSupervisedLoginParams(
            dependentId: widget.dependentId,
            method: _method,
            password: _password.text.trim(),
            email: _method == SupervisedLoginMethod.email
                ? _email.text.trim()
                : null,
          ),
        );
    if (!mounted) return;

    result.fold(
      (failure) {
        // Un correo ocupado, una contraseña rechazada o cualquier otro
        // rechazo se explican en el mismo paso, junto al botón.
        setState(() {
          _busy = false;
          _error = familyErrorMessage(failure);
        });
      },
      (enabled) {
        // La contraseña ya no hace falta en memoria.
        _password.clear();
        _confirm.clear();
        setState(() {
          _busy = false;
          _result = enabled;
          _step = _Step.result;
        });
      },
    );
  }

  Future<void> _finish() async {
    // Activar el acceso termina "actuar por" este menor en el servidor: la app
    // sale del modo antes de volver a la lista, o la próxima petición con el
    // encabezado recibiría 403 ACTING_FOR_FORBIDDEN.
    final acting = ref.read(actingDependentProvider);
    if (acting?.userId == widget.dependentId) {
      await ref.read(authNotifierProvider.notifier).switchProfile(null);
      if (!mounted) return;
    }
    context.go(RouteNames.family);
  }

  Future<void> _copyHandle(String handle) async {
    await Clipboard.setData(ClipboardData(text: handle));
    if (!mounted) return;
    SacSnackBar.show(context, 'family.teen.wizard.copied'.tr());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final detail = ref.watch(dependentDetailProvider(widget.dependentId));

    return PopScope(
      // Tras activar, el único camino es "Listo": volver atrás repetiría un
      // paso que ya no existe. En el paso 2 el sistema vuelve al paso 1.
      canPop: _step == _Step.choose,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == _Step.credentials) _back();
      },
      child: detail.when(
        // Activar el acceso invalida el detalle: sin esto el spinner taparía
        // la pantalla de resultado mientras se vuelve a leer.
        skipLoadingOnReload: true,
        loading: () => _frame(
          context,
          title: 'family.access.title'.tr(),
          body: const Center(child: SacLoading()),
        ),
        error: (error, _) => _frame(
          context,
          title: 'family.access.title'.tr(),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                familyErrorMessage(error),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: SacFontSize.titleMedium,
                  color: c.textSecondary,
                ),
              ),
            ),
          ),
        ),
        data: (data) {
          final name = data.summary.firstName;
          final title =
              'family.teen.wizard.title'.tr(namedArgs: {'name': name});
          // Un menor sin edad mínima o que ya tiene acceso no pasa de aquí
          // (salvo que estemos en el resultado de haberlo activado).
          if (_step != _Step.result && !canEnableTeenLogin(data.summary)) {
            return _frame(
              context,
              title: title,
              body: _NotEligible(name: name),
            );
          }
          return switch (_step) {
            _Step.choose => _frame(
                context,
                title: title,
                subtitle: _stepLabel(1),
                body: _ChooseStep(
                  name: name,
                  method: _method,
                  onChanged: (m) => setState(() => _method = m),
                ),
                footer: SacFrostedFooter(
                  child: SacButton.primary(
                    key: const ValueKey('wizard_next'),
                    text: 'common.next'.tr(),
                    onPressed: () => _go(_Step.credentials),
                  ),
                ),
              ),
            _Step.credentials => _frame(
                context,
                title: title,
                subtitle: _stepLabel(2),
                onBack: _back,
                body: _CredentialsStep(
                  name: name,
                  formKey: _credentialsKey,
                  method: _method,
                  email: _email,
                  password: _password,
                  confirm: _confirm,
                  error: _error,
                  onSubmit: _activate,
                ),
                footer: SacFrostedFooter(
                  note: 'family.teen.wizard.activate_note'
                      .tr(namedArgs: {'name': name}),
                  child: SacButton.primary(
                    key: const ValueKey('wizard_activate'),
                    text: 'family.teen.wizard.activate'.tr(),
                    icon: HugeIcons.strokeRoundedTick02,
                    isLoading: _busy,
                    onPressed: _busy ? null : _activate,
                  ),
                ),
              ),
            _Step.result => _frame(
                context,
                title: title,
                showBack: false,
                body: _ResultStep(
                  name: name,
                  result: _result!,
                  onCopy: _copyHandle,
                ),
                footer: SacFrostedFooter(
                  child: SacButton.primary(
                    key: const ValueKey('wizard_done'),
                    text: 'family.teen.wizard.done'.tr(),
                    onPressed: _finish,
                  ),
                ),
              ),
          };
        },
      ),
    );
  }

  String _stepLabel(int current) => 'family.teen.wizard.step_of'.tr(
        namedArgs: {'current': '$current', 'total': '2'},
      );

  Widget _frame(
    BuildContext context, {
    required String title,
    required Widget body,
    String? subtitle,
    Widget? footer,
    VoidCallback? onBack,
    bool showBack = true,
  }) {
    final c = context.sac;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SacTopBar(
        title: title,
        subtitle: subtitle,
        onBack: onBack,
        automaticallyImplyLeading: showBack,
        backgroundColor: c.background,
        foregroundColor: c.text,
      ),
      body: body,
      bottomNavigationBar: footer,
    );
  }
}

class _NotEligible extends StatelessWidget {
  const _NotEligible({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'family.teen.wizard.not_eligible'.tr(namedArgs: {'name': name}),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: SacFontSize.titleMedium,
                color: context.sac.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            SacButton.outline(
              text: 'common.back'.tr(),
              onPressed: () => context.pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wraps a panel with the screen's side margins.
class _PanelSlot extends StatelessWidget {
  const _PanelSlot({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: child,
      );
}

/// Step 1: what changes (the one irreversible thing first), how they will
/// sign in (the only decision) and what the guardian keeps.
class _ChooseStep extends StatelessWidget {
  const _ChooseStep({
    required this.name,
    required this.method,
    required this.onChanged,
  });

  final String name;
  final SupervisedLoginMethod method;
  final ValueChanged<SupervisedLoginMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final stopTitle =
        'family.teen.wizard.stop_title'.tr(namedArgs: {'name': name});
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 32),
      children: [
        _PanelSlot(
          child: SacStatePanel(
            key: const ValueKey('wizard_stop_panel'),
            style: SacStatusStyle(
              kind: SacStatusKind.pending,
              container: c.warningContainer,
              onContainer: c.onWarningContainer,
              solid: c.warning,
              icon: HugeIcons.strokeRoundedAlert02,
              label: stopTitle,
            ),
            title: stopTitle,
            message: 'family.teen.wizard.stop_message'.tr(),
          ),
        ),
        SacGroupedSection(
          label:
              'family.teen.wizard.method_title'.tr(namedArgs: {'name': name}),
          action: const SizedBox.shrink(),
          dividerIndent: 56,
          children: [
            _MethodRow(
              key: const ValueKey('method_handle'),
              selected: method == SupervisedLoginMethod.handle,
              title: 'family.teen.wizard.method_handle'.tr(),
              hint: 'family.teen.wizard.method_handle_hint'.tr(),
              onTap: () => onChanged(SupervisedLoginMethod.handle),
            ),
            _MethodRow(
              key: const ValueKey('method_email'),
              selected: method == SupervisedLoginMethod.email,
              title: 'family.teen.wizard.method_email'.tr(),
              hint: 'family.teen.wizard.method_email_hint'.tr(),
              onTap: () => onChanged(SupervisedLoginMethod.email),
            ),
          ],
        ),
        SacGroupedSection(
          label: 'family.teen.wizard.guardian_group'.tr(),
          action: const SizedBox.shrink(),
          children: [
            SacListRow(
              key: const ValueKey('wizard_keep_summary'),
              leading: const SacListRowIcon(
                HugeIcons.strokeRoundedChartLineData01,
              ),
              title: 'family.teen.wizard.keep_summary_title'.tr(),
              subtitle: 'family.teen.wizard.keep_summary_hint'.tr(),
            ),
            SacListRow(
              key: const ValueKey('wizard_keep_control'),
              leading: const SacListRowIcon(HugeIcons.strokeRoundedKey01),
              title: 'family.teen.wizard.keep_control_title'.tr(),
              subtitle: 'family.teen.wizard.keep_control_hint'.tr(),
            ),
          ],
        ),
      ],
    );
  }
}

/// A selectable row: radio circle on the left, filled with the accent when
/// it is the chosen method.
class _MethodRow extends StatelessWidget {
  const _MethodRow({
    super.key,
    required this.selected,
    required this.title,
    required this.hint,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    final accent = SacAccent.of(context);
    return SacListRow(
      leading: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              width: selected ? 7 : 2,
              color: selected ? accent.color : c.textTertiary,
            ),
          ),
        ),
      ),
      title: title,
      subtitle: hint,
      onTap: onTap,
      showChevron: false,
    );
  }
}

/// Step 2: the access data. The footer holds the final action.
class _CredentialsStep extends StatelessWidget {
  const _CredentialsStep({
    required this.name,
    required this.formKey,
    required this.method,
    required this.email,
    required this.password,
    required this.confirm,
    required this.error,
    required this.onSubmit,
  });

  final String name;
  final GlobalKey<FormState> formKey;
  final SupervisedLoginMethod method;
  final TextEditingController email;
  final TextEditingController password;
  final TextEditingController confirm;
  final String? error;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (method == SupervisedLoginMethod.email) ...[
            SacTextField(
              controller: email,
              label: 'auth.email_label'.tr(),
              hint:
                  'family.teen.wizard.email_hint'.tr(namedArgs: {'name': name}),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              prefixIcon: HugeIcons.strokeRoundedMail01,
              validator: Validators.validateEmail,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
          ],
          NewPasswordFields(
            passwordController: password,
            confirmController: confirm,
            onSubmitted: onSubmit,
          ),
          const SizedBox(height: 12),
          Text(
            'family.teen.wizard.password_note'.tr(namedArgs: {'name': name}),
            style: TextStyle(
              fontSize: SacFontSize.bodyMedium,
              height: 1.4,
              color: c.textSecondary,
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            _InlineError(message: error!),
          ],
        ],
      ),
    );
  }
}

/// The result: what to hand over and what comes next.
class _ResultStep extends StatelessWidget {
  const _ResultStep({
    required this.name,
    required this.result,
    required this.onCopy,
  });

  final String name;
  final EnabledSupervisedLogin result;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final login = result.supervisedLogin;
    final isHandle = login.method == SupervisedLoginMethod.handle;
    final identifier = (isHandle ? login.loginHandle : login.email) ?? '—';
    final title = 'family.teen.wizard.result_title'.tr();
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 32),
      children: [
        _PanelSlot(
          child: SacStatePanel(
            key: const ValueKey('wizard_result_panel'),
            style: SacStatusStyle.of(
              context,
              SacStatusKind.validated,
              label: title,
            ),
            title: title,
            message: (isHandle
                    ? 'family.teen.wizard.result_message_handle'
                    : 'family.teen.wizard.result_message_email')
                .tr(namedArgs: {'name': name}),
          ),
        ),
        SacGroupedSection(
          label: 'family.teen.wizard.result_enter_group'.tr(),
          action: const SizedBox.shrink(),
          dividerIndent: 16,
          children: [
            _IdentifierRow(
              key: const ValueKey('wizard_result_identifier'),
              label: (isHandle
                      ? 'family.teen.wizard.result_handle_label'
                      : 'family.teen.wizard.result_email_label')
                  .tr(),
              value: identifier,
              onCopy: isHandle && login.loginHandle != null
                  ? () => onCopy(login.loginHandle!)
                  : null,
            ),
            SacValueRow(
              label: 'family.teen.wizard.result_password_label'.tr(),
              value: 'family.teen.wizard.result_password_value'.tr(),
            ),
            if (result.devicesRevoked > 0)
              SacValueRow(
                label: 'family.teen.wizard.result_devices_label'.tr(),
                value: '${result.devicesRevoked}',
              ),
          ],
        ),
        SacGroupedSection(
          label: 'family.teen.wizard.next_group'.tr(),
          action: const SizedBox.shrink(),
          children: [
            SacListRow(
              key: const ValueKey('wizard_next_share'),
              leading: const SacListRowIcon(HugeIcons.strokeRoundedShare08),
              title: 'family.teen.wizard.next_share_title'.tr(),
              subtitle: 'family.teen.wizard.next_share_hint'.tr(),
            ),
            SacListRow(
              key: const ValueKey('wizard_next_manage'),
              leading: const SacListRowIcon(HugeIcons.strokeRoundedUserGroup),
              title: 'family.teen.wizard.next_manage_title'.tr(),
              subtitle: 'family.teen.wizard.next_manage_hint'
                  .tr(namedArgs: {'name': name}),
            ),
          ],
        ),
      ],
    );
  }
}

/// A [SacValueRow] whose value can be copied (the generated username).
class _IdentifierRow extends StatelessWidget {
  const _IdentifierRow({
    super.key,
    required this.label,
    required this.value,
    this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final c = context.sac;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, onCopy == null ? 14 : 4, 4, 4),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: SacFontSize.titleMedium,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: SacFontSize.titleMedium,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
          ),
          if (onCopy != null)
            IconButton(
              key: const ValueKey('wizard_copy'),
              tooltip: 'family.teen.wizard.copy'.tr(),
              onPressed: onCopy,
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedCopy01,
                size: 20,
                color: SacAccent.of(context).color,
              ),
            )
          else
            const SizedBox(height: 40, width: 12),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      key: const ValueKey('wizard_error'),
      style: TextStyle(
        fontSize: SacFontSize.titleMedium,
        color: context.sac.error,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
