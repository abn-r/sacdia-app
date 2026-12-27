import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Rebuilds every widget below it when the app language changes.
///
/// `'key'.tr()` does not subscribe the widget that calls it to the language,
/// so a `const` widget (or any widget whose parent does not rebuild) keeps the
/// previous language on screen until it is recreated. Marking the whole subtree
/// dirty once per language change fixes them all and keeps their state.
///
/// Mount it below `Localizations` (the `builder` of `MaterialApp`): by the time
/// the locale changes here the new translations are already loaded.
class LocaleChangeRebuilder extends StatefulWidget {
  const LocaleChangeRebuilder({super.key, required this.child});

  final Widget child;

  @override
  State<LocaleChangeRebuilder> createState() => _LocaleChangeRebuilderState();
}

class _LocaleChangeRebuilderState extends State<LocaleChangeRebuilder> {
  Locale? _locale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    final previous = _locale;
    _locale = locale;
    if (previous == null || previous == locale) return;

    // Descendants cannot be marked dirty in the middle of a build.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
