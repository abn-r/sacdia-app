import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/l10n/locale_change_rebuilder.dart';

/// Stands for the global table `tr()` reads: nothing subscribes to it.
String _word = 'Hola';

class _ConstText extends StatefulWidget {
  const _ConstText();

  @override
  State<_ConstText> createState() => _ConstTextState();
}

class _ConstTextState extends State<_ConstText> {
  int taps = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => setState(() => taps++),
        child: Text('$_word $taps', textDirection: TextDirection.ltr),
      );
}

Widget _app(Locale locale) => MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('es'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (_, child) => LocaleChangeRebuilder(child: child!),
      home: const _ConstText(),
    );

void main() {
  testWidgets('a const widget follows the language and keeps its state',
      (tester) async {
    _word = 'Hola';
    await tester.pumpWidget(_app(const Locale('es')));
    await tester.tap(find.byType(_ConstText));
    await tester.pump();
    expect(find.text('Hola 1'), findsOneWidget);

    _word = 'Hello';
    await tester.pumpWidget(_app(const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('Hello 1'), findsOneWidget);
  });
}
