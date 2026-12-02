import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guard: a provider of the profile registry is never read with `.value`,
/// `.hasValue` or `.requireValue`.
///
/// The profile purge reloads those providers (`invalidate(asReload: true)`)
/// and Riverpod 3 keeps the previous value through every reload: `.value`
/// returns the previous profile's data until the new one arrives. Read them
/// with `currentValue` (`lib/core/utils/extensions.dart`), which is `null`
/// while a reload carries the previous value.

/// Variable names of the purged providers, taken from the registry sources so
/// a new entry is covered without touching this test.
Set<String> _purgedProviderNames() {
  final registry =
      File('lib/core/providers/profile_scope_registry.dart').readAsStringSync();
  final names = <String>{};
  for (final map in const [
    'profileScopedKeepAliveEntries',
    'profileScopedStateEntries',
  ]) {
    final start = registry.indexOf('$map = {');
    if (start < 0) throw StateError('$map not found in the registry');
    final body = registry.substring(start, registry.indexOf('\n};', start));
    names.addAll(
      RegExp(r"'\w+':\s*(\w+),").allMatches(body).map((m) => m.group(1)!),
    );
  }

  final bootstrap =
      File('lib/core/providers/app_bootstrap_provider.dart').readAsStringSync();
  final start = bootstrap.indexOf('userSpecificProviders = [');
  if (start < 0) throw StateError('userSpecificProviders not found');
  final body = bootstrap.substring(start, bootstrap.indexOf('];', start));
  names.addAll(
    RegExp(r'^\s+(\w+),', multiLine: true)
        .allMatches(body)
        .map((m) => m.group(1)!),
  );
  return names;
}

/// Marks a read that already rules out the previous profile (it checks
/// `isReloading` or the owner). It goes on the line above the read, with the
/// reason.
const _checkedMarker = 'previous-value-checked:';

/// `path:line: snippet` for each previous-value read of [names] in [source].
List<String> _previousValueReads(
  String path,
  String source,
  Set<String> names,
) {
  final alternatives = names.join('|');
  final reads = <String>[];
  final lines = source.split('\n');
  bool checked(int line) =>
      lines[line - 1].contains(_checkedMarker) ||
      (line > 1 && lines[line - 2].contains(_checkedMarker));
  int lineOf(int offset) =>
      '\n'.allMatches(source.substring(0, offset)).length + 1;

  // ref.watch(p).value, ref.read(p(arg)).value, across line breaks.
  final direct = RegExp(
    '\\b($alternatives)\\b(\\([^()]*\\))?\\)\\s*\\.\\s*'
    '(value|hasValue|requireValue)\\b',
  );
  for (final m in direct.allMatches(source)) {
    if (checked(lineOf(m.start))) continue;
    reads.add('$path:${lineOf(m.start)}: ${m.group(1)}.${m.group(3)}');
  }

  // final x = ref.watch(p); ... x.value
  final assigned = RegExp(
    '(?:final|var)\\s+(\\w+)\\s*=\\s*ref\\.(?:watch|read)\\(\\s*'
    '(?:$alternatives)\\b',
  );
  for (final variable in assigned.allMatches(source).map((m) => m.group(1)!)) {
    final use = RegExp(
      '\\b${RegExp.escape(variable)}\\s*\\.\\s*(value|hasValue|requireValue)\\b',
    );
    for (final m in use.allMatches(source)) {
      if (checked(lineOf(m.start))) continue;
      reads.add('$path:${lineOf(m.start)}: $variable.${m.group(1)}');
    }
  }
  return reads;
}

void main() {
  final names = _purgedProviderNames();

  test('the registry names are found', () {
    expect(names, containsAll(['clubContextProvider', 'userHonorsProvider']));
    expect(names.length, greaterThan(40));
  });

  test('no purged provider is read with .value / .hasValue / .requireValue',
      () {
    final reads = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('profile_scope_registry.dart')) continue;
      reads.addAll(
        _previousValueReads(entity.path, entity.readAsStringSync(), names),
      );
    }
    expect(
      reads,
      isEmpty,
      reason: 'These reads return the previous profile while the purge '
          'reloads the provider. Use `currentValue` '
          '(lib/core/utils/extensions.dart).',
    );
  });

  test(
      'the guard catches both read shapes, accepts currentValue and a '
      'marked read', () {
    const source = '''
final a = ref.watch(clubContextProvider).value;
final b = ref.read(userHonorProgressProvider(7))
    .hasValue;
final ctxAsync = ref.watch(clubContextProvider);
final c = ctxAsync.value;
final d = ref.watch(clubContextProvider).currentValue;
final e = ctxAsync.currentValue;
// previous-value-checked: the owner is compared below.
final f = ctxAsync.value;
''';
    final reads = _previousValueReads('x.dart', source, names);
    expect(reads, [
      'x.dart:1: clubContextProvider.value',
      'x.dart:2: userHonorProgressProvider.hasValue',
      'x.dart:5: ctxAsync.value',
    ]);
  });
}
