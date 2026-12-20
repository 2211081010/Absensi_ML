import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/dio_client.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/security/auth_session_provider.dart';
import '../../../core/security/secure_storage_service.dart';
import '../data/auth_repository.dart';
import '../models/auth_models.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  final storage = ref.watch(secureStorageProvider);
  return AuthRepository(
    dio: dioClient.raw,
    storage: storage,
  );
});

class LoginState {
  const LoginState({
    this.isSubmitting = false,
    this.error,
  });

  final bool isSubmitting;
  final ApiError? error;

  LoginState copyWith({
    bool? isSubmitting,
    ApiError? error,
    bool clearError = false,
  }) {
    return LoginState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class LoginController extends StateNotifier<LoginState> {
  LoginController(this._ref) : super(const LoginState());

  final Ref _ref;

  Future<bool> login({
    required String login,
    required String password,
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final result = await _ref.read(authRepositoryProvider).login(
            login: login,
            password: password,
          );
      await _ref.read(authSessionProvider.notifier).setToken(result.token);
      _ref.invalidate(meStatusProvider);
      state = const LoginState();
      return true;
    } on ApiError catch (e) {
      state = LoginState(isSubmitting: false, error: e);
      return false;
    } catch (_) {
      state = const LoginState(
        isSubmitting: false,
        error: ApiError(
          errorCode: 'UNKNOWN_ERROR',
          message: 'Terjadi kesalahan saat mencoba masuk. Silakan coba lagi.',
        ),
      );
      return false;
    }
  }

  Future<void> logout() async {
    try {
      await _ref.read(authRepositoryProvider).logout();
    } catch (_) {
      // Tetap bersihkan token lokal meski server offline atau token kadaluwarsa.
    } finally {
      await _ref.read(authSessionProvider.notifier).clear();
      _ref.invalidate(meStatusProvider);
      state = const LoginState();
    }
  }

  void clearError() {
    if (state.error != null) {
      state = state.copyWith(clearError: true);
    }
  }
}

final loginControllerProvider =
    StateNotifierProvider<LoginController, LoginState>((ref) {
  return LoginController(ref);
});

final meStatusProvider =
    FutureProvider.autoDispose<MeStatusResponse>((ref) async {
  final authState = ref.watch(authSessionProvider);
  if (!authState.isAuthenticated) {
    throw const ApiError(
      errorCode: 'UNAUTHENTICATED',
      statusCode: 401,
      message: 'Sesi login tidak aktif.',
    );
  }

  try {
    return await ref.read(authRepositoryProvider).fetchMeStatus();
  } on ApiError catch (e) {
    if (e.isUnauthorized) {
      await ref.read(authSessionProvider.notifier).clear();
    }
    rethrow;
  }
});
