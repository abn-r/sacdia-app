final _clubWord = RegExp(r'^club[e]?\s+(?:(?:de|du|des|do|da)\s+)?(?=\S)',
    caseSensitive: false);

/// Two letters for the tile of a club: the first two of the first word that
/// tells it apart. «Club Panteras» reads «PA», not the «CL» every club shares.
String clubMonogram(String name) {
  final own = name.trim().replaceFirst(_clubWord, '');
  final word = own.split(RegExp(r'\s+')).first;
  if (word.isEmpty) return '·';
  return String.fromCharCodes(word.runes.take(2)).toUpperCase();
}
