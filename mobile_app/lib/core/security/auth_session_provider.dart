import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'secure_storage_service.dart';

class AuthSessionState {
  const AuthSessionState({
    this.token,
    this.isInitialized = false,
  });

  final String? token;
  final bool isInitialized;

  bool get isAuthenticated => token != null && token!.isNotEmpty;
}

class AuthSessionNotifier extends StateNotifier<AuthSessionState> {
  AuthSessionNotifier(this._storage) : super(const AuthSessionState());

  final SecureStorageService _storage;

  Future<void> restore() async {
    final token = await _storage.getAuthToken();
    state = AuthSessionState(token: token, isInitialized: true);
  }

  Future<void> setToken(String token) async {
    await _storage.saveAuthToken(token);
    state = AuthSessionState(token: token, isInitialized: true);
  }

  Future<void> clear() async {
    await _storage.deleteAuthToken();
    state = const AuthSessionState(token: null, isInitialized: true);
  }
}

final authSessionProvider =
    StateNotifierProvider<AuthSessionNotifier, AuthSessionState>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final notifier = AuthSessionNotifier(storage);
  notifier.restore();
  return notifier;
});
