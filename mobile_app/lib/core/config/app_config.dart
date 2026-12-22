import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../security/secure_storage_service.dart';

class AppConfig {
  const AppConfig._();

  static const String appName = 'Absensi Wajah';
  static const String appVersion = '1.0.0';

  /// Default base URL dev; dapat di-override via `--dart-define=API_BASE_URL=...`
  /// maupun secara runtime melalui menu Pengaturan Server.
  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration sendTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 25);

  /// Guard timeout eksplisit agar layar verifikasi tidak pernah stuck/menggantung.
  static const Duration challengeRequestTimeout = Duration(seconds: 12);
  static const Duration verificationRequestTimeout = Duration(seconds: 25);
  static const Duration cameraInitTimeout = Duration(seconds: 10);
  static const Duration cameraCaptureTimeout = Duration(seconds: 8);

  /// Label uji resmi untuk pengumpulan dataset evaluasi Bab 4.
  static const List<String> testLabels = [
    'genuine',
    'genuine_low_light',
    'genuine_glasses',
    'genuine_aging',
    'impostor',
    'spoof_photo',
    'spoof_screen',
    'spoof_video',
  ];

  /// Panduan ringkas setiap skenario `test_label` untuk memandu penguji lapangan.
  static const Map<String, TestLabelGuide> testLabelGuides = {
    'genuine': TestLabelGuide(
      label: 'genuine',
      shortTitle: 'Wajah Asli (Cahaya Normal)',
      subject: 'Pemilik akun asli',
      instruction:
          'Arahkan wajah asli ke kamera di ruangan terang/normal tanpa masker atau kacamata gelap, lalu ikuti instruksi liveness.',
      toggleTip: 'Biarkan Bypass Active Liveness = OFF.',
      isSpoofScenario: false,
    ),
    'genuine_low_light': TestLabelGuide(
      label: 'genuine_low_light',
      shortTitle: 'Wajah Asli (Minim Cahaya)',
      subject: 'Pemilik akun asli',
      instruction:
          'Ambil sampel di ruangan redup/malam hari atau agak membelakangi sumber cahaya, lalu ikuti instruksi liveness.',
      toggleTip: 'Biarkan Bypass Active Liveness = OFF.',
      isSpoofScenario: false,
    ),
    'genuine_glasses': TestLabelGuide(
      label: 'genuine_glasses',
      shortTitle: 'Wajah Asli (Berkacamata)',
      subject: 'Pemilik akun asli memakai kacamata',
      instruction:
          'Gunakan kacamata (baca/bening atau hitam sesuai variasi uji), hadapkan wajah lurus ke kamera, dan ikuti liveness.',
      toggleTip: 'Biarkan Bypass Active Liveness = OFF.',
      isSpoofScenario: false,
    ),
    'genuine_aging': TestLabelGuide(
      label: 'genuine_aging',
      shortTitle: 'Wajah Asli (Perubahan Penampilan / Jeda Waktu)',
      subject: 'Pemilik akun asli',
      instruction:
          'Ambil sampel dengan jeda waktu setelah pendaftaran awal atau saat gaya rambut/kumis/jenggot berbeda, lalu ikuti liveness.',
      toggleTip: 'Biarkan Bypass Active Liveness = OFF.',
      isSpoofScenario: false,
    ),
    'impostor': TestLabelGuide(
      label: 'impostor',
      shortTitle: 'Wajah Orang Lain (Uji Penolakan)',
      subject: 'Orang lain (BUKAN pemilik akun yang sedang login)',
      instruction:
          'Tetap login memakai akun target, lalu minta orang lain mengarahkan wajah aslinya ke kamera dan mengikuti liveness.',
      toggleTip:
          'Biarkan Bypass Active Liveness = OFF (hasil yang diharapkan: REJECT / FACE_MISMATCH).',
      isSpoofScenario: false,
    ),
    'spoof_photo': TestLabelGuide(
      label: 'spoof_photo',
      shortTitle: 'Serangan Foto Cetak Kertas',
      subject: 'Cetakan foto wajah pemilik akun di kertas',
      instruction:
          'Pegang kertas foto wajah pemilik akun tepat di dalam bingkai oval kamera dengan jarak stabil.',
      toggleTip:
          'OFF = uji Hybrid penuh (tekan "Catat Gagal Liveness" bila timeout 15 dtk). ON = kirim langsung ke MiniFASNet (ukur APCER/BPCER).',
      isSpoofScenario: true,
    ),
    'spoof_screen': TestLabelGuide(
      label: 'spoof_screen',
      shortTitle: 'Serangan Foto di Layar HP/Monitor',
      subject: 'Foto statis wajah pemilik akun di layar HP/laptop lain',
      instruction:
          'Tampilkan foto wajah pemilik akun di layar perangkat lain, lalu arahkan ke dalam bingkai oval kamera.',
      toggleTip:
          'OFF = uji Hybrid penuh (tekan "Catat Gagal Liveness" bila timeout 15 dtk). ON = kirim langsung ke MiniFASNet (ukur APCER/BPCER).',
      isSpoofScenario: true,
    ),
    'spoof_video': TestLabelGuide(
      label: 'spoof_video',
      shortTitle: 'Serangan Rekaman Video di Layar',
      subject: 'Video wajah pemilik akun di layar HP/laptop lain',
      instruction:
          'Putar video wajah pemilik akun (mis. sedang berkedip/menoleh) di layar perangkat lain tepat di depan kamera.',
      toggleTip:
          'Uji dengan Bypass OFF (ketahanan Hybrid terhadap video bergerak) maupun Bypass ON (uji murni Passive MiniFASNet).',
      isSpoofScenario: true,
    ),
  };

  static TestLabelGuide? guideForTestLabel(String? label) {
    if (label == null || label.isEmpty) return null;
    return testLabelGuides[label];
  }

  static String normalizeBaseUrl(String rawUrl) {
    var cleaned = rawUrl.trim();
    if (cleaned.isEmpty) {
      throw const FormatException('Alamat server tidak boleh kosong.');
    }

    if (!cleaned.contains('://')) {
      final isLocal = cleaned.startsWith('10.0.2.2') ||
          cleaned.startsWith('127.0.0.1') ||
          cleaned.startsWith('localhost');
      cleaned = '${isLocal ? 'http' : 'https'}://$cleaned';
    }

    cleaned = cleaned.replaceFirst(RegExp(r'/+$'), '');
    if (cleaned.endsWith('/api/v1')) {
      cleaned = cleaned.substring(0, cleaned.length - 7);
    } else if (cleaned.endsWith('/api')) {
      cleaned = cleaned.substring(0, cleaned.length - 4);
    }
    cleaned = cleaned.replaceFirst(RegExp(r'/+$'), '');

    final uri = Uri.tryParse(cleaned);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException(
        'Format URL tidak valid. Contoh: http://10.0.2.2:8000 atau https://absensi.domain.com',
      );
    }

    return cleaned;
  }
}

class TestLabelGuide {
  const TestLabelGuide({
    required this.label,
    required this.shortTitle,
    required this.subject,
    required this.instruction,
    required this.toggleTip,
    required this.isSpoofScenario,
  });

  final String label;
  final String shortTitle;
  final String subject;
  final String instruction;
  final String toggleTip;
  final bool isSpoofScenario;

  String get dropdownLabel => '$label — $shortTitle';
}

class AppConfigState {
  const AppConfigState({
    required this.baseUrl,
    this.isUsingCustomBaseUrl = false,
    this.isTestModeUnlocked = false,
    this.selectedTestLabel,
    this.evaluationProbeOnly = true,
    this.bypassActiveLivenessForFasTest = false,
    this.isLoaded = false,
  });

  final String baseUrl;
  final bool isUsingCustomBaseUrl;
  final bool isTestModeUnlocked;
  final String? selectedTestLabel;
  final bool evaluationProbeOnly;
  final bool bypassActiveLivenessForFasTest;
  final bool isLoaded;

  bool get isEvaluationProbeActive =>
      isTestModeUnlocked &&
      selectedTestLabel != null &&
      selectedTestLabel!.isNotEmpty &&
      evaluationProbeOnly;

  bool get isPassiveFasBypassActive =>
      isEvaluationProbeActive && bypassActiveLivenessForFasTest;

  AppConfigState copyWith({
    String? baseUrl,
    bool? isUsingCustomBaseUrl,
    bool? isTestModeUnlocked,
    String? selectedTestLabel,
    bool clearSelectedTestLabel = false,
    bool? evaluationProbeOnly,
    bool? bypassActiveLivenessForFasTest,
    bool? isLoaded,
  }) {
    return AppConfigState(
      baseUrl: baseUrl ?? this.baseUrl,
      isUsingCustomBaseUrl: isUsingCustomBaseUrl ?? this.isUsingCustomBaseUrl,
      isTestModeUnlocked: isTestModeUnlocked ?? this.isTestModeUnlocked,
      selectedTestLabel: clearSelectedTestLabel
          ? null
          : (selectedTestLabel ?? this.selectedTestLabel),
      evaluationProbeOnly: evaluationProbeOnly ?? this.evaluationProbeOnly,
      bypassActiveLivenessForFasTest:
          bypassActiveLivenessForFasTest ?? this.bypassActiveLivenessForFasTest,
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }
}

class AppConfigNotifier extends StateNotifier<AppConfigState> {
  AppConfigNotifier(this._storage)
      : super(
          AppConfigState(
            baseUrl: AppConfig.normalizeBaseUrl(AppConfig.defaultBaseUrl),
          ),
        );

  final SecureStorageService _storage;

  Future<void> load() async {
    final savedUrl = await _storage.getCustomBaseUrl();
    final testMode = await _storage.isTestModeEnabled();

    var resolvedUrl = AppConfig.normalizeBaseUrl(AppConfig.defaultBaseUrl);
    var usingCustom = false;

    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      try {
        resolvedUrl = AppConfig.normalizeBaseUrl(savedUrl);
        usingCustom = true;
      } catch (_) {
        await _storage.deleteCustomBaseUrl();
      }
    }

    state = state.copyWith(
      baseUrl: resolvedUrl,
      isUsingCustomBaseUrl: usingCustom,
      isTestModeUnlocked: testMode,
      isLoaded: true,
    );
  }

  /// Mengubah alamat server runtime; otomatis menghapus token lama bila host berubah.
  Future<void> updateBaseUrl(String rawUrl) async {
    final normalized = AppConfig.normalizeBaseUrl(rawUrl);
    if (normalized != state.baseUrl) {
      await _storage.deleteAuthToken();
    }
    await _storage.saveCustomBaseUrl(normalized);
    state = state.copyWith(
      baseUrl: normalized,
      isUsingCustomBaseUrl: true,
    );
  }

  Future<void> resetBaseUrl() async {
    final fallback = AppConfig.normalizeBaseUrl(AppConfig.defaultBaseUrl);
    if (fallback != state.baseUrl) {
      await _storage.deleteAuthToken();
    }
    await _storage.deleteCustomBaseUrl();
    state = state.copyWith(
      baseUrl: fallback,
      isUsingCustomBaseUrl: false,
    );
  }

  /// Men-toggle Mode Pengujian (Tap 5x versi). Saat dikunci kembali, baseUrl tetap dipertahankan.
  Future<void> setTestModeUnlocked(bool unlocked) async {
    await _storage.setTestModeEnabled(unlocked);
    state = state.copyWith(
      isTestModeUnlocked: unlocked,
      clearSelectedTestLabel: !unlocked,
      evaluationProbeOnly: unlocked ? state.evaluationProbeOnly : true,
      bypassActiveLivenessForFasTest:
          unlocked ? state.bypassActiveLivenessForFasTest : false,
    );
  }

  void setSelectedTestLabel(String? label) {
    if (label == null || label.isEmpty) {
      state = state.copyWith(
        clearSelectedTestLabel: true,
        bypassActiveLivenessForFasTest: false,
      );
      return;
    }
    if (AppConfig.testLabels.contains(label)) {
      state = state.copyWith(selectedTestLabel: label);
    }
  }

  void setEvaluationProbeOnly(bool enabled) {
    state = state.copyWith(
      evaluationProbeOnly: enabled,
      bypassActiveLivenessForFasTest:
          enabled ? state.bypassActiveLivenessForFasTest : false,
    );
  }

  void setBypassActiveLivenessForFasTest(bool enabled) {
    if (!state.evaluationProbeOnly) return;
    state = state.copyWith(bypassActiveLivenessForFasTest: enabled);
  }
}

final appConfigProvider =
    StateNotifierProvider<AppConfigNotifier, AppConfigState>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final notifier = AppConfigNotifier(storage);
  notifier.load();
  return notifier;
});
