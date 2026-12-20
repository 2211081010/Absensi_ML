import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/attendance/models/attendance_models.dart';
import '../../features/attendance/presentation/attendance_screen.dart';
import '../../features/auth/presentation/home_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/face_enroll/models/face_enroll_models.dart';
import '../../features/face_enroll/presentation/face_enroll_screen.dart';
import '../security/auth_session_provider.dart';

class AppRoutes {
  const AppRoutes._();

  static const String login = '/login';
  static const String home = '/home';
  static const String enroll = '/enroll';
  static const String attendance = '/attendance';
  static const String history = '/history';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authSessionProvider);

  return GoRouter(
    initialLocation: AppRoutes.login,
    redirect: (context, state) {
      if (!authState.isInitialized) {
        return null;
      }

      final isLoginRoute = state.matchedLocation == AppRoutes.login;
      if (!authState.isAuthenticated && !isLoginRoute) {
        return AppRoutes.login;
      }
      if (authState.isAuthenticated && isLoginRoute) {
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (_, __) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (_, __) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.enroll,
        builder: (_, state) {
          final mode = EnrollMode.fromQuery(state.uri.queryParameters['mode']);
          return FaceEnrollScreen(initialMode: mode);
        },
      ),
      GoRoute(
        path: AppRoutes.attendance,
        builder: (_, state) {
          final type = AttendanceType.fromQuery(state.uri.queryParameters['type']);
          return AttendanceScreen(type: type);
        },
      ),
      GoRoute(
        path: AppRoutes.history,
        builder: (_, __) => const _PlaceholderScreen(
          title: 'Riwayat Kehadiran',
          subtitle: 'Daftar log check-in/check-out akan dibangun pada Task 3.6.',
        ),
      ),
    ],
  );
});

class _PlaceholderScreen extends StatelessWidget {
  const _PlaceholderScreen({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(subtitle, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
