import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/server_settings_sheet.dart';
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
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
                  'Masuk ke Akun Karyawan',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Gunakan email atau NIK serta kata sandi yang terdaftar dari Admin.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 20),
                if (loginState.error != null) ...[
                  StatusBanner(
                    tone: BannerTone.error,
                    title: 'Login Gagal',
                    message: loginState.error!.message,
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  key: const Key('login_identifier_field'),
                  controller: _loginController,
                  enabled: !loginState.isSubmitting,
                  textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Email atau NIK',
                    hintText: 'Contoh: user@perusahaan.test atau EMP001',
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) =>
                      ref.read(loginControllerProvider.notifier).clearError(),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Email atau NIK wajib diisi.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  key: const Key('login_password_field'),
                  controller: _passwordController,
                  enabled: !loginState.isSubmitting,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Kata Sandi',
                    prefixIcon: const Icon(Icons.lock_outline),
                    border: const OutlineInputBorder(),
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
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  onChanged: (_) =>
                      ref.read(loginControllerProvider.notifier).clearError(),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Kata sandi wajib diisi.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  key: const Key('login_submit_button'),
                  label: 'Masuk',
                  icon: Icons.login,
                  isLoading: loginState.isSubmitting,
                  onPressed: _submit,
                ),
                const SizedBox(height: 18),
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
                const SizedBox(height: 28),
                Center(
                  child: GestureDetector(
                    onTap: _handleVersionTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        '${AppConfig.appName} v${AppConfig.appVersion} • FurgeTech',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
