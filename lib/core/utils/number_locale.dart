import 'package:flutter/widgets.dart';

/// Locale for numbers. Spanish uses the Mexican format ("1,240.5"), like money
/// (`SacMoney`): with the generic one "46,9" and "1.240" read wrong in Mexico.
/// Other languages keep their own.
String? numberLocaleOf(BuildContext context) {
  final locale = Localizations.maybeLocaleOf(context);
  if (locale == null) return null;
  return locale.languageCode == 'es' ? 'es_MX' : locale.toLanguageTag();
}
