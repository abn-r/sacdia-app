import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sacdia_app/core/storage/install_marker.dart';
import 'package:sacdia_app/core/storage/secure_storage.dart';

class _FakeSecureStorage implements SecureStorage {
  final Map<String, String> data = {};
  int deleteAllCalls = 0;
  bool failDeleteAll = false;

  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<bool> contains(String key) async => data.containsKey(key);
  @override
  Future<void> delete(String key) async => data.remove(key);
  @override
  Future<void> deleteAll() async {
    deleteAllCalls++;
    if (failDeleteAll) throw StateError('keychain unavailable');
    data.clear();
  }

  @override
  Future<Map<String, String>> readAll() async => Map.of(data);
}

void main() {
  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  test('fresh install: wipes secure storage and writes the marker', () async {
    final prefs = await prefsWith({});
    final secure = _FakeSecureStorage()..data['auth-token'] = 'stale';

    final cleaned = await ensureFreshInstallCleanup(
      prefs: prefs,
      secureStorage: secure,
    );

    expect(cleaned, isTrue);
    expect(secure.data, isEmpty);
    expect(prefs.getBool(kAppInstallMarkerKey), isTrue);
  });

  test('second launch: marker present, secure storage untouched', () async {
    final prefs = await prefsWith({kAppInstallMarkerKey: true});
    final secure = _FakeSecureStorage()..data['auth-token'] = 'live';

    final cleaned = await ensureFreshInstallCleanup(
      prefs: prefs,
      secureStorage: secure,
    );

    expect(cleaned, isFalse);
    expect(secure.deleteAllCalls, 0);
    expect(secure.data['auth-token'], 'live');
  });

  test('upgrade from a build without the marker keeps the session', () async {
    final prefs = await prefsWith({'welcome_carousel_seen_v7': true});
    final secure = _FakeSecureStorage()..data['auth-token'] = 'live';

    final cleaned = await ensureFreshInstallCleanup(
      prefs: prefs,
      secureStorage: secure,
    );

    expect(cleaned, isFalse);
    expect(secure.data['auth-token'], 'live');
    expect(prefs.getBool(kAppInstallMarkerKey), isTrue);
  });

  test('failed wipe does not write the marker (retries next launch)', () async {
    final prefs = await prefsWith({});
    final secure = _FakeSecureStorage()..failDeleteAll = true;

    final cleaned = await ensureFreshInstallCleanup(
      prefs: prefs,
      secureStorage: secure,
    );

    expect(cleaned, isFalse);
    expect(prefs.containsKey(kAppInstallMarkerKey), isFalse);
  });

  test('logout-style removal of known keys leaves the marker intact', () async {
    final prefs =
        await prefsWith({kAppInstallMarkerKey: true, 'auth-token': 'x'});
    await prefs.remove('auth-token');
    expect(prefs.getBool(kAppInstallMarkerKey), isTrue);
  });
}
