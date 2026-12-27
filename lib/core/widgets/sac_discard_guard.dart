import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'sac_dialog.dart';

final Listenable _noFields = Listenable.merge(const []);

/// Asks before leaving a screen that has unsaved changes, whatever way out is
/// used (back button, system gesture). With nothing to lose it does nothing.
class SacDiscardGuard extends StatelessWidget {
  const SacDiscardGuard({
    super.key,
    required this.hasChanges,
    required this.child,
    this.enabled = true,
    this.onDiscard,
    this.fields,
  });

  /// Read when the person tries to leave, so it can compare form fields that
  /// do not rebuild the screen.
  final bool Function() hasChanges;

  /// False keeps the screen from closing at all (a save is running).
  final bool enabled;

  /// Runs right before leaving, after the person chose to lose the changes.
  final VoidCallback? onDiscard;

  /// Form controllers: typing does not rebuild the screen, so the guard
  /// listens to them to know when there is something to lose.
  final Listenable? fields;

  final Widget child;

  Future<void> _onPop(BuildContext context) async {
    if (!enabled) return;
    final navigator = Navigator.of(context);
    if (hasChanges()) {
      final leave = await SacDialog.show(
        context,
        title: 'common.unsaved.title'.tr(),
        content: 'common.unsaved.body'.tr(),
        confirmLabel: 'common.unsaved.leave'.tr(),
        cancelLabel: 'common.unsaved.stay'.tr(),
        confirmIsDestructive: true,
      );
      if (leave != true || !context.mounted) return;
      onDiscard?.call();
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: fields ?? _noFields,
        child: child,
        builder: (context, child) => PopScope(
          canPop: enabled && !hasChanges(),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _onPop(context);
          },
          child: child!,
        ),
      );
}
