import 'package:absensi_wajah/core/security/secure_storage_service.dart';

class InMemoryKeyValueStorage implements KeyValueStorage {
  final Map<String, String> _store = {};

  @override
  Future<void> delete({required String key}) async {
    _store.remove(key);
  }

  @override
  Future<String?> read({required String key}) async {
    return _store[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
    _store[key] = value;
  }
}
