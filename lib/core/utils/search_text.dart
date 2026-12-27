/// Local text search that ignores case, accents and extra spaces.
///
/// "lucia vargas" finds "Lucía  Vargas" and "panoleta" finds "Pañoleta".
library;

const Map<String, String> _folded = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ñ': 'n', 'ç': 'c', 'ý': 'y', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
};

final RegExp _combiningMarks = RegExp(r'[\u0300-\u036f]');
final RegExp _spaces = RegExp(r'\s+');

/// [text] in lower case, without accents and with single spaces.
String foldSearchText(String text) {
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_folded[char] ?? char);
  }
  return buffer
      .toString()
      .replaceAll(_combiningMarks, '')
      .replaceAll(_spaces, ' ')
      .trim();
}

/// Whether [text] contains [query]. An empty query matches everything.
bool matchesSearch(String? text, String query) {
  final needle = foldSearchText(query);
  if (needle.isEmpty) return true;
  return foldSearchText(text ?? '').contains(needle);
}

/// Alphabetical order that keeps accented letters next to the plain ones
/// ("Águilas" before "Leones").
int compareSearchText(String a, String b) =>
    foldSearchText(a).compareTo(foldSearchText(b));
