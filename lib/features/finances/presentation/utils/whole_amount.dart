/// Reads an amount written in whole pesos, or null when it is not one.
///
/// Finances are stored without cents. An amount with cents is rejected, never
/// cut, so what gets saved is always what the user wrote. Commas are accepted
/// only as thousands separators ("1,250"), as in a pasted amount.
int? parseWholeAmount(String text) {
  final clean = text.trim();
  final isWhole =
      RegExp(r'^(\d+|\d{1,3}(,\d{3})+)(\.0{1,2})?$').hasMatch(clean);
  if (!isWhole) return null;
  return int.tryParse(clean.split('.').first.replaceAll(',', ''));
}
