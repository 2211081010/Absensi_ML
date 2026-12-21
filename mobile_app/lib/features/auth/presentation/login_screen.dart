import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/theme_mode_provider.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/server_settings_sheet.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/status_banner.dart';
import 'auth_providers.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  int _versionTapCount = 0;

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleVersionTap() {
    _versionTapCount++;
    if (_versionTapCount >= 5) {
      _versionTapCount = 0;
      final nextUnlocked = !ref.read(appConfigProvider).isTestModeUnlocked;
      ref.read(appConfigProvider.notifier).setTestModeUnlocked(nextUnlocked);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            content: Text(
              nextUnlocked
                  ? 'Mode Pengujian & Pengaturan Server diaktifkan.'
                  : 'Mode Pengujian disembunyikan (tampilan normal).',
            ),
          ),
        );
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    await ref.read(loginControllerProvider.notifier).login(
          login: _loginController.text,
          password: _passwordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final loginState = ref.watch(loginControllerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;
    final semantic = context.semantic;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.md,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - (AppSpacing.md * 2),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          StatusBadge(
                            label: AppConfig.appName,
                            icon: Icons.verified_user_outlined,
                            tone: BadgeTone.neutral,
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip:
                                isDark ? 'Mode Terang' : 'Mode Gelap',
                            icon: Icon(
                              isDark
                                  ? Icons.light_mode_outlined
                                  : Icons.dark_mode_outlined,
                            ),
                            onPressed: () =>
                                ref.read(themeModeProvider.notifier).toggle(),
                          ),
                          if (config.isTestModeUnlocked)
                            IconButton(
                              key: const Key('login_server_settings_icon'),
                              tooltip: 'Pengaturan Server',
                              icon: const Icon(Icons.settings_ethernet),
                              onPressed: () => ServerSettingsSheet.show(context),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Icon(
                            Icons.face_retouching_natural,
                            size: 32,
                            color: colorScheme.onPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Masuk ke Akun Karyawan',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Gunakan email atau NIK serta kata sandi yang diberikan Admin.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: semantic.textSecondary,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Form(
                            key: _formKey,
                            child: AutofillGroup(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (loginState.error != null) ...[
                                    StatusBanner(
                                      tone: BannerTone.error,
                                      title: 'Login Gagal',
                                      message: loginState.error!.message,
                                      compact: true,
                                    ),
                                    const SizedBox(height: AppSpacing.lg),
                                  ],
                                  TextFormField(
                                    key: const Key('login_identifier_field'),
                                    controller: _loginController,
                                    enabled: !loginState.isSubmitting,
                                    textInputAction: TextInputAction.next,
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [
                                      AutofillHints.username,
                                      AutofillHints.email,
                                    ],
                                    autocorrect: false,
                                    decoration: const InputDecoration(
                                      labelText: 'Email atau NIK',
                                      hintText: 'user@perusahaan.test / EMP001',
                                      prefixIcon: Icon(Icons.person_outline),
                                    ),
                                    onChanged: (_) => ref
                                        .read(loginControllerProvider.notifier)
                                        .clearError(),
                                    validator: (value) {
                                      if (value == null ||
                                          value.trim().isEmpty) {
                                        return 'Email atau NIK wajib diisi.';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  TextFormField(
                                    key: const Key('login_password_field'),
                                    controller: _passwordController,
                                    enabled: !loginState.isSubmitting,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [
                                      AutofillHints.password,
                                    ],
                                    onFieldSubmitted: (_) => _submit(),
                                    decoration: InputDecoration(
                                      labelText: 'Kata Sandi',
                                      prefixIcon:
                                          const Icon(Icons.lock_outline),
                                      suffixIcon: IconButton(
                                        tooltip: _obscurePassword
                                            ? 'Tampilkan kata sandi'
                                            : 'Sembunyikan kata sandi',
                                        icon: Icon(
                                          _obscurePassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _obscurePassword =
                                                !_obscurePassword;
                                          });
                                        },
                                      ),
                                    ),
                                    onChanged: (_) => ref
                                        .read(loginControllerProvider.notifier)
                                        .clearError(),
                                    validator: (value) {
                                      if (value == null || value.isEmpty) {
                                        return 'Kata sandi wajib diisi.';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: AppSpacing.xl),
                                  PrimaryButton(
                                    key: const Key('login_submit_button'),
                                    label: 'Masuk',
                                    icon: Icons.login,
                                    isLoading: loginState.isSubmitting,
                                    onPressed: _submit,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (config.isTestModeUnlocked) ...[
                        const SizedBox(height: AppSpacing.md),
                        StatusBanner(
                          tone: BannerTone.warning,
                          compact: true,
                          title: 'Mode Uji Skripsi Aktif',
                          message:
                              'Label aktif: ${config.selectedTestLabel ?? "Belum dipilih"}',
                          actionLabel: 'Atur',
                          onAction: () => ServerSettingsSheet.show(context),
                        ),
                      ],
                      const Spacer(),
                      const SizedBox(height: AppSpacing.xl),
                      if (config.isTestModeUnlocked) ...[
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: const Key('login_server_url_box'),
                            borderRadius: AppRadius.control,
                            onTap: () => ServerSettingsSheet.show(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: semantic.surface,
                                borderRadius: AppRadius.control,
                                border: Border.all(color: semantic.border),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.dns_outlined,
                                    size: 16,
                                    color: semantic.textMuted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      config.baseUrl,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: semantic.textSecondary,
                                            fontFamily: 'monospace',
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Ubah',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: semantic.textPrimary,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      Center(
                        child: GestureDetector(
                          key: const Key('login_version_tap_target'),
                          onTap: _handleVersionTap,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              '${AppConfig.appName} v${AppConfig.appVersion} • FurgeTech',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
