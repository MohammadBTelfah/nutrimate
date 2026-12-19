import 'package:flutter_test/flutter_test.dart';
import 'package:nutrimate/core/auth/secure_session_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MapStore implements SecretStore {
  final m = <String, String>{};
  @override
  Future<String?> read(String key) async => m[key];
  @override
  Future<void> write(String key, String value) async => m[key] = value;
  @override
  Future<void> delete(String key) async => m.remove(key);
}

void main() {
  const key = 'sb-abc-auth-token';

  test('key matches supabase_flutter default', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SecureSessionStorage.forUrl('https://abc.supabase.co', await SharedPreferences.getInstance());
    expect(s.key, key);
  });

  test('moves an old plain-prefs session into the secure store once', () async {
    SharedPreferences.setMockInitialValues({key: '{"session":1}'});
    final prefs = await SharedPreferences.getInstance();
    final store = MapStore();
    final s = SecureSessionStorage(key: key, prefs: prefs, store: store);
    await s.initialize();
    expect(store.m[key], '{"session":1}');
    expect(prefs.getString(key), isNull, reason: 'no plain copy left behind');
    expect(await s.hasAccessToken(), isTrue);
  });

  test('saves and clears only in the secure store', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = MapStore();
    final s = SecureSessionStorage(key: key, prefs: prefs, store: store);
    await s.initialize();
    await s.persistSession('{"session":2}');
    expect(await s.accessToken(), '{"session":2}');
    expect(prefs.getKeys(), isEmpty);
    await s.removePersistedSession();
    expect(await s.hasAccessToken(), isFalse);
  });
}
