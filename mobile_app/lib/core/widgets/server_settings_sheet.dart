import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../errors/api_error.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_buttons.dart';
import 'status_badge.dart';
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
  int? _lastLatencyMs;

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
      _lastLatencyMs = null;
    });

    final stopwatch = Stopwatch()..start();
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
      stopwatch.stop();
      final ok = response.statusCode == 200 && response.data?['status'] == 'ok';
      if (!mounted) return;
      setState(() {
        _lastLatencyMs = stopwatch.elapsedMilliseconds;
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
      _lastLatencyMs = null;
      _statusTone = BannerTone.info;
      _statusMessage = 'Alamat server dikembalikan ke default ($defaultUrl).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final semantic = context.semantic;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xs,
        AppSpacing.xl,
        bottomInset + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: semantic.surfaceSubtle,
                    borderRadius: AppRadius.control,
                    border: Border.all(color: semantic.border),
                  ),
                  child: const Icon(Icons.dns_outlined, size: 20),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pengaturan Server API',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'Gateway Laravel untuk autentikasi & biometrik',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (_lastLatencyMs != null)
                  StatusBadge(
                    label: '${_lastLatencyMs}ms',
                    tone: _statusTone == BannerTone.success
                        ? BadgeTone.success
                        : BadgeTone.warning,
                    showDot: true,
                    monospace: true,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Gunakan URL HTTPS untuk domain publik/tunnel, atau IP lokal dev (10.0.2.2:8000 / 127.0.0.1:8000 via adb reverse).',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: semantic.textSecondary,
                  ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Base URL Laravel',
                hintText: 'http://10.0.2.2:8000',
                prefixIcon: Icon(Icons.link),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.phone_android, size: 15),
                  label: const Text('Emulator (10.0.2.2:8000)'),
                  onPressed: () =>
                      _urlController.text = 'http://10.0.2.2:8000',
                ),
                ActionChip(
                  avatar: const Icon(Icons.usb, size: 15),
                  label: const Text('ADB Reverse (127.0.0.1:8000)'),
                  onPressed: () =>
                      _urlController.text = 'http://127.0.0.1:8000',
                ),
              ],
            ),
            if (config.isTestModeUnlocked) ...[
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: semantic.warning.bg.withValues(alpha: 0.6),
                  borderRadius: AppRadius.control,
                  border: Border.all(color: semantic.warning.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.science_outlined,
                          size: 18,
                          color: semantic.warning.fg,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Mode Uji Evaluasi Skripsi (test_label)',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  color: semantic.warning.fg,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: semantic.warning.fg,
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => ref
                              .read(appConfigProvider.notifier)
                              .setTestModeUnlocked(false),
                          child: const Text('Kunci'),
                        ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const Key('show_all_test_label_guides_button'),
                        style: TextButton.styleFrom(
                          foregroundColor: semantic.warning.fg,
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _showAllTestGuidesDialog(context),
                        icon: const Icon(Icons.help_outline, size: 15),
                        label: const Text(
                          'Panduan 8 Label Uji',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    DropdownButtonFormField<String>(
                      key: const Key('test_label_dropdown'),
                      isExpanded: true,
                      initialValue: config.selectedTestLabel ?? '',
                      decoration: const InputDecoration(
                        labelText: 'Label Skenario Uji Default',
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text(
                            'Tanpa Label (Produksi Normal)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...AppConfig.testLabels.map((label) {
                          final guide = AppConfig.guideForTestLabel(label);
                          return DropdownMenuItem<String>(
                            value: label,
                            child: Text(
                              guide?.dropdownLabel ?? label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                      ],
                      onChanged: (val) => ref
                          .read(appConfigProvider.notifier)
                          .setSelectedTestLabel(val),
                    ),
                    if (config.selectedTestLabel != null &&
                        config.selectedTestLabel!.isNotEmpty) ...[
                      if (AppConfig.guideForTestLabel(
                            config.selectedTestLabel,
                          )
                          case final selectedGuide?) ...[
                        const SizedBox(height: AppSpacing.sm),
                        _TestLabelGuideCard(
                          key: const Key('test_label_guide_card'),
                          guide: selectedGuide,
                          bypassEnabled: config.bypassActiveLivenessForFasTest,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xs),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'Simpan sebagai sampel evaluasi saja',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Tidak mengubah absen harian & bisa diulang berkali-kali (butuh EVALUATION_MODE_ENABLED=true di server).',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        value: config.evaluationProbeOnly,
                        onChanged: (val) => ref
                            .read(appConfigProvider.notifier)
                            .setEvaluationProbeOnly(val),
                      ),
                      if (config.evaluationProbeOnly)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Bypass Active Liveness (uji Passive MiniFASNet)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Khusus foto cetak / layar statis agar frame terkirim ke MiniFASNet untuk ukur APCER/BPCER.',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          value: config.bypassActiveLivenessForFasTest,
                          onChanged: (val) => ref
                              .read(appConfigProvider.notifier)
                              .setBypassActiveLivenessForFasTest(val),
                        ),
                    ],
                  ],
                ),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              StatusBanner(
                message: _statusMessage!,
                tone: _statusTone,
                compact: true,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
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
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: TextButton.icon(
                  onPressed: _resetUrl,
                  icon: const Icon(Icons.restore, size: 16),
                  label: const Text('Reset ke URL Default'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showAllTestGuidesDialog(BuildContext context) {
    final semantic = context.semantic;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('all_test_label_guides_dialog'),
        title: const Text('Panduan Pengambilan Sampel Uji'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final label in AppConfig.testLabels)
                  if (AppConfig.guideForTestLabel(label) case final guide?)
                    Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: semantic.surfaceSubtle,
                        borderRadius: AppRadius.control,
                        border: Border.all(color: semantic.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            guide.dropdownLabel,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Subjek: ${guide.subject}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: semantic.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            guide.instruction,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}

class _TestLabelGuideCard extends StatelessWidget {
  const _TestLabelGuideCard({
    super.key,
    required this.guide,
    required this.bypassEnabled,
  });

  final TestLabelGuide guide;
  final bool bypassEnabled;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final showBypassMismatch = !guide.isSpoofScenario && bypassEnabled;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: semantic.surface,
        borderRadius: AppRadius.control,
        border: Border.all(color: semantic.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.assignment_outlined,
                size: 16,
                color: semantic.warning.fg,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  guide.shortTitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Siapa/Media yang difoto: ${guide.subject}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: semantic.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Yang harus dilakukan: ${guide.instruction}',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            'Pengaturan sakelar: ${guide.toggleTip}',
            style: TextStyle(
              fontSize: 11.5,
              color: semantic.textSecondary,
            ),
          ),
          if (showBypassMismatch) ...[
            const SizedBox(height: 6),
            Container(
              key: const Key('bypass_mismatch_warning'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: semantic.error.bg,
                borderRadius: AppRadius.control,
                border: Border.all(color: semantic.error.border),
              ),
              child: Text(
                'Perhatian: Bypass Active Liveness sedang ON. Matikan sakelar di bawah agar pengujian ${guide.label} mengikuti liveness normal.',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: semantic.error.fg,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
