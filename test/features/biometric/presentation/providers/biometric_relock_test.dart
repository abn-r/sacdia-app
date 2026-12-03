import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/biometric/domain/entities/biometric_capability.dart';
import 'package:sacdia_app/features/biometric/domain/entities/biometric_settings.dart';
import 'package:sacdia_app/features/biometric/domain/repositories/biometric_repository.dart';
import 'package:sacdia_app/features/biometric/presentation/providers/biometric_provider.dart';

import '../../../../support/riverpod_test_support.dart';

class _FakeRepo implements BiometricRepository {
  _FakeRepo({required this.enabled});
  final bool enabled;
  Completer<bool>? pendingAuth;

  @override
  Future<BiometricCapability> getCapability() async =>
      const BiometricCapability.unsupported();
  @override
  Future<BiometricSettings> readSettings() async =>
      BiometricSettings(enabled: enabled);
  @override
  Future<void> saveSettings(BiometricSettings settings) async {}
  @override
  Future<void> clearSettings() async {}
  @override
  Future<bool> authenticate({required String reason}) {
    pendingAuth = Completer<bool>();
    return pendingAuth!.future;
  }

  @override
  Future<void> stopAuthentication() async {}
}

Future<(ProviderContainer, BiometricNotifier, _FakeRepo)> _setUp({
  bool enabled = true,
  bool unlocked = true,
}) async {
  final repo = _FakeRepo(enabled: enabled);
  final container = createTestContainer(
    overrides: [biometricRepositoryProvider.overrideWithValue(repo)],
  );
  container.listen(biometricProvider, (_, __) {});
  final notifier = container.read(biometricProvider.notifier);
  await Future<void>.delayed(Duration.zero); // hydrate
  if (unlocked) notifier.markUnlocked();
  return (container, notifier, repo);
}

void main() {
  final t0 = DateTime(2026, 1, 1, 12);

  test('re-locks after >= 5 minutes in background', () async {
    final (container, notifier, _) = await _setUp();
    notifier.onAppBackgrounded(now: t0);
    final locked = notifier.onAppResumed(now: t0.add(kBiometricRelockAfter));

    expect(locked, isTrue);
    expect(container.read(biometricProvider).unlocked, isFalse);
  });

  test('does not re-lock for a short trip to background', () async {
    final (container, notifier, _) = await _setUp();
    notifier.onAppBackgrounded(now: t0);
    final locked = notifier.onAppResumed(
      now: t0.add(kBiometricRelockAfter - const Duration(seconds: 1)),
    );

    expect(locked, isFalse);
    expect(container.read(biometricProvider).unlocked, isTrue);
  });

  test('keeps the first background instant (hidden then paused)', () async {
    final (container, notifier, _) = await _setUp();
    notifier.onAppBackgrounded(now: t0);
    notifier.onAppBackgrounded(now: t0.add(const Duration(minutes: 4)));
    notifier.onAppResumed(now: t0.add(const Duration(minutes: 6)));

    expect(container.read(biometricProvider).unlocked, isFalse);
  });

  test('never re-locks when biometric protection is off', () async {
    final (container, notifier, _) = await _setUp(enabled: false);
    notifier.onAppBackgrounded(now: t0);
    final locked = notifier.onAppResumed(now: t0.add(const Duration(hours: 1)));

    expect(locked, isFalse);
    expect(container.read(biometricProvider).unlocked, isTrue);
  });

  test('resume without a prior background event is a no-op', () async {
    final (container, notifier, _) = await _setUp();
    expect(
        notifier.onAppResumed(now: t0.add(const Duration(hours: 1))), isFalse);
    expect(container.read(biometricProvider).unlocked, isTrue);
  });

  test('system prompt backgrounding the app does not re-lock', () async {
    final (container, notifier, repo) = await _setUp(unlocked: false);

    final auth = notifier.authenticate(reason: 'x');
    // local_auth sends the app to background while the prompt is up.
    notifier.onAppBackgrounded(now: t0);
    repo.pendingAuth!.complete(true);
    expect(await auth, isTrue);
    // Resume arrives after the prompt, long after the "pause".
    final locked =
        notifier.onAppResumed(now: t0.add(const Duration(minutes: 10)));

    expect(locked, isFalse);
    expect(container.read(biometricProvider).unlocked, isTrue);
  });

  test('a real background after the prompt re-locks again', () async {
    final (container, notifier, repo) = await _setUp(unlocked: false);
    final auth = notifier.authenticate(reason: 'x');
    repo.pendingAuth!.complete(true);
    await auth;

    notifier.onAppBackgrounded(now: t0);
    notifier.onAppResumed(now: t0.add(const Duration(minutes: 6)));

    expect(container.read(biometricProvider).unlocked, isFalse);
  });
}
