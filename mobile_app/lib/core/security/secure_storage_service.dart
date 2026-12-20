import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Abstraksi penyimpanan key-value aman agar mudah di-mock pada unit test.
abstract class KeyValueStorage {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

class FlutterKeyValueStorage implements KeyValueStorage {
  FlutterKeyValueStorage([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

class SecureStorageService {
  SecureStorageService({
    KeyValueStorage? storage,
    Uuid? uuid,
  })  : _storage = storage ?? FlutterKeyValueStorage(),
        _uuid = uuid ?? const Uuid();

  static const String _keyAuthToken = 'auth_token';
  static const String _keyDeviceId = 'device_id';
  static const String _keyCustomBaseUrl = 'custom_base_url';
  static const String _keyTestModeEnabled = 'test_mode_enabled';
  static const String _keyThemeMode = 'theme_mode';

  final KeyValueStorage _storage;
  final Uuid _uuid;

  Future<String?> getAuthToken() => _storage.read(key: _keyAuthToken);

  Future<void> saveAuthToken(String token) =>
      _storage.write(key: _keyAuthToken, value: token);

  Future<void> deleteAuthToken() => _storage.delete(key: _keyAuthToken);

  Future<String> getOrCreateDeviceId() async {
    final existing = await _storage.read(key: _keyDeviceId);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing;
    }

    final generated = _uuid.v4();
    await _storage.write(key: _keyDeviceId, value: generated);
    return generated;
  }

  Future<String?> getCustomBaseUrl() => _storage.read(key: _keyCustomBaseUrl);

  Future<void> saveCustomBaseUrl(String url) =>
      _storage.write(key: _keyCustomBaseUrl, value: url);

  Future<void> deleteCustomBaseUrl() =>
      _storage.delete(key: _keyCustomBaseUrl);

  Future<bool> isTestModeEnabled() async {
    final raw = await _storage.read(key: _keyTestModeEnabled);
    return raw == 'true';
  }

  Future<void> setTestModeEnabled(bool enabled) => _storage.write(
        key: _keyTestModeEnabled,
        value: enabled ? 'true' : 'false',
      );

  Future<String?> getThemeMode() => _storage.read(key: _keyThemeMode);

  Future<void> saveThemeMode(String mode) =>
      _storage.write(key: _keyThemeMode, value: mode);
}

final secureStorageProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService();
});
