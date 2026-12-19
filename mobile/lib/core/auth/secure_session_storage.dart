import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Minimal key-value store, so tests can swap the platform keychain for a map.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class KeychainStore implements SecretStore {
  const KeychainStore([this._s = const FlutterSecureStorage()]);
  final FlutterSecureStorage _s;
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

/// Keeps the Supabase session in the Android Keystore / iOS Keychain instead of
/// plain SharedPreferences. A session saved by older versions is moved over once,
/// so users stay signed in after updating.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({required this.key, required this.prefs, this.store = const KeychainStore()});

  /// Same key supabase_flutter uses by default: `sb-<project ref>-auth-token`.
  factory SecureSessionStorage.forUrl(String supabaseUrl, SharedPreferences prefs) =>
      SecureSessionStorage(key: 'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token', prefs: prefs);

  final String key;
  final SharedPreferences prefs;
  final SecretStore store;

  @override
  Future<void> initialize() async {
    final legacy = prefs.getString(key);
    if (legacy == null) return;
    if (await store.read(key) == null) await store.write(key, legacy);
    await prefs.remove(key);
  }

  @override
  Future<bool> hasAccessToken() async => await store.read(key) != null;

  @override
  Future<String?> accessToken() => store.read(key);

  @override
  Future<void> removePersistedSession() => store.delete(key);

  @override
  Future<void> persistSession(String persistSessionString) => store.write(key, persistSessionString);
}
