import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/theme_mode_provider.dart';
import '../../../core/widgets/server_settings_sheet.dart';
import '../../../core/widgets/status_badge.dart';
import 'auth_providers.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final semantic = context.semantic;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Sesi Anda akan diakhiri dan Anda harus masuk kembali untuk melakukan absensi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: semantic.error.solid,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(loginControllerProvider.notifier).logout();
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final list = parts.toList(growable: false);
    if (list.isEmpty) return '?';
    if (list.length == 1) return list.first.substring(0, 1).toUpperCase();
    return '${list.first[0]}${list.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(meStatusProvider);
    final themeMode = ref.watch(themeModeProvider);
    final config = ref.watch(appConfigProvider);
    final semantic = context.semantic;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = themeMode == ThemeMode.dark;

    final user = statusAsync.valueOrNull?.user;
    final needsInitialEnroll =
        statusAsync.valueOrNull?.needsInitialEnroll ?? false;

    final (faceLabel, faceTone) = switch (statusAsync.valueOrNull?.faceStatus) {
      'approved' => ('Wajah Aktif', BadgeTone.success),
      'pending_review' => ('Menunggu Tinjauan', BadgeTone.warning),
      'rejected' => ('Wajah Ditolak', BadgeTone.error),
      'unregistered' => ('Belum Terdaftar', BadgeTone.info),
      _ => ('Memuat...', BadgeTone.neutral),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Akun & Pengaturan')),
      body: SafeArea(
        child: ListView(
          padding: AppSpacing.screenPadding,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: colorScheme.primary,
                      child: Text(
                        _initials(user?.name ?? 'Karyawan'),
                        style: TextStyle(
                          color: colorScheme.onPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.name ?? 'Karyawan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (user != null) ...[
                            Text(
                              user.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (user.employeeNumber != null &&
                                user.employeeNumber!.isNotEmpty)
                              Text(
                                user.employeeNumber!,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(fontFamily: 'monospace'),
                              ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          StatusBadge(
                            label: faceLabel,
                            tone: faceTone,
                            showDot: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'Biometrik & Tampilan',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: semantic.textMuted,
                  ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.face_retouching_natural),
                    title: Text(
                      needsInitialEnroll
                          ? 'Daftar Wajah Awal'
                          : 'Perbarui Data Wajah',
                    ),
                    subtitle: Text(
                      needsInitialEnroll
                          ? 'Ambil 3 pose wajah untuk mengaktifkan absensi'
                          : 'Pembaruan mandiri dengan verifikasi kata sandi',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      final mode = needsInitialEnroll ? 'initial' : 're_enroll';
                      context.push('${AppRoutes.enroll}?mode=$mode');
                    },
                  ),
                  const Divider(),
                  SwitchListTile.adaptive(
                    secondary: Icon(
                      isDark
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                    ),
                    title: const Text('Mode Gelap'),
                    subtitle: Text(
                      isDark
                          ? 'Aktif (nyaman di cahaya redup)'
                          : 'Nonaktif (default mode terang)',
                    ),
                    value: isDark,
                    onChanged: (enabled) => ref
                        .read(themeModeProvider.notifier)
                        .setThemeMode(
                          enabled ? ThemeMode.dark : ThemeMode.light,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'Sistem & Koneksi',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: semantic.textMuted,
                  ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: const Text('Pengaturan Server API'),
                    subtitle: Text(
                      config.baseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => ServerSettingsSheet.show(context),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Versi Aplikasi'),
                    subtitle: Text(
                      '${AppConfig.appName} v${AppConfig.appVersion} • FurgeTech',
                    ),
                    trailing: config.isTestModeUnlocked
                        ? const StatusBadge(
                            label: 'Mode Uji',
                            tone: BadgeTone.warning,
                          )
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: semantic.error.fg,
                side: BorderSide(color: semantic.error.border),
              ),
              onPressed: () => _confirmLogout(context, ref),
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Keluar dari Akun'),
            ),
          ],
        ),
      ),
    );
  }
}
