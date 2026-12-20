import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../errors/api_error.dart';
import 'app_buttons.dart';
import 'status_banner.dart';

class ServerSettingsSheet extends ConsumerStatefulWidget {
  const ServerSettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const ServerSettingsSheet(),
    );
  }

  @override
  ConsumerState<ServerSettingsSheet> createState() =>
      _ServerSettingsSheetState();
}

class _ServerSettingsSheetState extends ConsumerState<ServerSettingsSheet> {
  late final TextEditingController _urlController;
  bool _isTesting = false;
  bool _isSaving = false;
  String? _statusMessage;
  BannerTone _statusTone = BannerTone.info;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: ref.read(appConfigProvider).baseUrl,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _statusMessage = null;
    });

    try {
      final normalized = AppConfig.normalizeBaseUrl(_urlController.text);
      final probeDio = Dio(
        BaseOptions(
          baseUrl: normalized,
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
          headers: const {'Accept': 'application/json'},
        ),
      );
      final response = await probeDio.get<Map<String, dynamic>>('/api/v1/ping');
      final ok = response.statusCode == 200 && response.data?['status'] == 'ok';
      if (!mounted) return;
      setState(() {
        _statusTone = ok ? BannerTone.success : BannerTone.warning;
        _statusMessage = ok
            ? 'Koneksi berhasil ke $normalized/api/v1/ping.'
            : 'Server merespons (${response.statusCode}), tetapi payload /ping tidak sesuai.';
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusTone = BannerTone.error;
        _statusMessage = e.message;
      });
    } on DioException catch (e) {
      final apiErr = ApiErrorMapper.fromDioException(e);
      if (!mounted) return;
      setState(() {
        _statusTone = BannerTone.error;
        _statusMessage = apiErr.message;
      });
    } finally {
      if (mounted) {
        setState(() => _isTesting = false);
      }
    }
  }

  Future<void> _saveUrl() async {
    setState(() {
      _isSaving = true;
      _statusMessage = null;
    });

    try {
      await ref
          .read(appConfigProvider.notifier)
          .updateBaseUrl(_urlController.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Server API diperbarui ke ${ref.read(appConfigProvider).baseUrl}',
          ),
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusTone = BannerTone.error;
        _statusMessage = e.message;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _resetUrl() async {
    await ref.read(appConfigProvider.notifier).resetBaseUrl();
    if (!mounted) return;
    final defaultUrl = ref.read(appConfigProvider).baseUrl;
    _urlController.text = defaultUrl;
    setState(() {
      _statusTone = BannerTone.info;
      _statusMessage = 'Alamat server dikembalikan ke default ($defaultUrl).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pengaturan Server API',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Gunakan URL Gateway Laravel (HTTPS untuk domain publik/tunnel, atau IP lokal dev seperti 10.0.2.2:8000 / 127.0.0.1:8000 via adb reverse).',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Base URL Laravel',
                hintText: 'http://10.0.2.2:8000',
                prefixIcon: Icon(Icons.dns_outlined),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('Emulator (10.0.2.2:8000)'),
                  onPressed: () =>
                      _urlController.text = 'http://10.0.2.2:8000',
                ),
                ActionChip(
                  label: const Text('ADB Reverse (127.0.0.1:8000)'),
                  onPressed: () =>
                      _urlController.text = 'http://127.0.0.1:8000',
                ),
              ],
            ),
            if (config.isTestModeUnlocked) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mode Uji Evaluasi Skripsi (test_label)',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref
                        .read(appConfigProvider.notifier)
                        .setTestModeUnlocked(false),
                    child: const Text('Kunci'),
                  ),
                ],
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: config.selectedTestLabel ?? '',
                decoration: const InputDecoration(
                  labelText: 'Label Skenario Uji Default',
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('Tanpa Label (Produksi Normal)'),
                  ),
                  ...AppConfig.testLabels.map(
                    (label) => DropdownMenuItem<String>(
                      value: label,
                      child: Text(label),
                    ),
                  ),
                ],
                onChanged: (val) => ref
                    .read(appConfigProvider.notifier)
                    .setSelectedTestLabel(val),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 14),
              StatusBanner(message: _statusMessage!, tone: _statusTone),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: _isTesting ? 'Menguji...' : 'Tes Koneksi',
                    icon: Icons.wifi_tethering,
                    isLoading: _isTesting,
                    onPressed: _testConnection,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: 'Simpan URL',
                    icon: Icons.save_outlined,
                    isLoading: _isSaving,
                    onPressed: _saveUrl,
                  ),
                ),
              ],
            ),
            if (config.isUsingCustomBaseUrl) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _resetUrl,
                  child: const Text('Reset ke URL Default'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
