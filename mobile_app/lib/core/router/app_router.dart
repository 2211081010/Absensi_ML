import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/attendance/models/attendance_models.dart';
import '../../features/attendance/presentation/attendance_screen.dart';
import '../../features/auth/presentation/account_screen.dart';
import '../../features/auth/presentation/home_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/face_enroll/models/face_enroll_models.dart';
import '../../features/face_enroll/presentation/face_enroll_screen.dart';
import '../../features/history/presentation/history_screen.dart';
import '../security/auth_session_provider.dart';
import '../widgets/main_shell_screen.dart';
import '../widgets/splash_screen.dart';

class AppRoutes {
  const AppRoutes._();

  static const String splash = '/splash';
  static const String login = '/login';
  static const String home = '/home';
  static const String history = '/history';
  static const String account = '/account';
  static const String enroll = '/enroll';
  static const String attendance = '/attendance';
}

CustomTransitionPage<void> _fadePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 220),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    },
  );
}

CustomTransitionPage<void> _slideUpPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authSessionProvider);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    redirect: (context, state) {
      final loc = state.matchedLocation;

      if (!authState.isInitialized) {
        return loc == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (!authState.isAuthenticated) {
        return loc == AppRoutes.login ? null : AppRoutes.login;
      }

      if (loc == AppRoutes.login || loc == AppRoutes.splash) {
        return AppRoutes.home;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (_, state) => _fadePage(state, const SplashScreen()),
      ),
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (_, state) => _fadePage(state, const LoginScreen()),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (_, __) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.history,
                builder: (_, __) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.account,
                builder: (_, __) => const AccountScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.enroll,
        pageBuilder: (_, state) {
          final mode = EnrollMode.fromQuery(state.uri.queryParameters['mode']);
          return _slideUpPage(state, FaceEnrollScreen(initialMode: mode));
        },
      ),
      GoRoute(
        path: AppRoutes.attendance,
        pageBuilder: (_, state) {
          final type =
              AttendanceType.fromQuery(state.uri.queryParameters['type']);
          return _slideUpPage(state, AttendanceScreen(type: type));
        },
      ),
    ],
  );
});
