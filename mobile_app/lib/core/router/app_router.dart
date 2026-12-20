import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/app_config.dart';
import '../security/auth_session_provider.dart';
import '../widgets/server_settings_sheet.dart';
import '../widgets/status_banner.dart';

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
        builder: (_, __) => const _CoreBootstrapLoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (_, __) => const _PlaceholderScreen(
          title: 'Beranda Karyawan',
          subtitle: 'Status harian & jadwal kerja akan dibangun pada Task 3.3.',
        ),
      ),
      GoRoute(
        path: AppRoutes.enroll,
        builder: (_, __) => const _PlaceholderScreen(
          title: 'Pendaftaran & Pembaruan Wajah',
          subtitle: 'Alur INITIAL & RE_ENROLL akan dibangun pada Task 3.4.',
        ),
      ),
      GoRoute(
        path: AppRoutes.attendance,
        builder: (_, __) => const _PlaceholderScreen(
          title: 'Absensi Wajah & Liveness',
          subtitle: 'Pipeline kamera & submit absensi akan dibangun pada Task 3.5.',
        ),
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

class _CoreBootstrapLoginScreen extends ConsumerStatefulWidget {
  const _CoreBootstrapLoginScreen();

  @override
  ConsumerState<_CoreBootstrapLoginScreen> createState() =>
      _CoreBootstrapLoginScreenState();
}

class _CoreBootstrapLoginScreenState
    extends ConsumerState<_CoreBootstrapLoginScreen> {
  int _versionTapCount = 0;

  void _handleVersionTap() {
    _versionTapCount++;
    if (_versionTapCount >= 5) {
      _versionTapCount = 0;
      final current = ref.read(appConfigProvider).isTestModeUnlocked;
      ref.read(appConfigProvider.notifier).setTestModeUnlocked(!current);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !current
                ? 'Mode Uji Skripsi (test_label) diaktifkan.'
                : 'Mode Uji Skripsi dikunci.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName),
        actions: [
          IconButton(
            tooltip: 'Pengaturan Server',
            icon: const Icon(Icons.settings_ethernet),
            onPressed: () => ServerSettingsSheet.show(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.face_retouching_natural,
                  size: 36,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Portal Absensi Pengenalan Wajah',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Fondasi aplikasi mobile (core API, keamanan token, konfigurasi server dinamis, dan loose pre-crop) siap. Form login lengkap akan dihubungkan pada Task 3.3.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 16),
              StatusBanner(
                tone: BannerTone.info,
                title: 'Server API Aktif',
                message: config.baseUrl,
                actionLabel: 'Ubah / Tes Koneksi Server',
                onAction: () => ServerSettingsSheet.show(context),
              ),
              if (config.isTestModeUnlocked) ...[
                const SizedBox(height: 10),
                StatusBanner(
                  tone: BannerTone.warning,
                  title: 'Mode Uji Skripsi Aktif',
                  message:
                      'Label aktif: ${config.selectedTestLabel ?? "Belum dipilih"}',
                ),
              ],
              const Spacer(),
              Center(
                child: GestureDetector(
                  onTap: _handleVersionTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${AppConfig.appName} v${AppConfig.appVersion} • FurgeTech',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
