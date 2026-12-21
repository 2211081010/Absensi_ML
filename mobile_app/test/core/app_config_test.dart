import 'package:absensi_wajah/core/config/app_config.dart';
import 'package:absensi_wajah/core/security/secure_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/in_memory_storage.dart';

void main() {
  group('AppConfig & AppConfigNotifier', () {
    test('normalizes URLs by trimming trailing slashes and /api/v1', () {
      expect(
        AppConfig.normalizeBaseUrl('https://absensi.example.com/api/v1/'),
        'https://absensi.example.com',
      );
      expect(
        AppConfig.normalizeBaseUrl('10.0.2.2:8000/'),
        'http://10.0.2.2:8000',
      );
      expect(
        AppConfig.normalizeBaseUrl('api.furgetech.id'),
        'https://api.furgetech.id',
      );
      expect(
        () => AppConfig.normalizeBaseUrl('   '),
        throwsFormatException,
      );
    });

    test('persists custom baseUrl and clears auth token when server changes',
        () async {
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      await storage.saveAuthToken('old-sanctum-token');

      final notifier = AppConfigNotifier(storage);
      await notifier.load();
      expect(notifier.state.baseUrl, 'http://10.0.2.2:8000');

      await notifier.updateBaseUrl('https://staging.furgetech.id/api/v1');

      expect(notifier.state.baseUrl, 'https://staging.furgetech.id');
      expect(notifier.state.isUsingCustomBaseUrl, isTrue);
      expect(await storage.getAuthToken(), isNull);
      expect(await storage.getCustomBaseUrl(), 'https://staging.furgetech.id');

      await notifier.resetBaseUrl();
      expect(notifier.state.baseUrl, 'http://10.0.2.2:8000');
      expect(notifier.state.isUsingCustomBaseUrl, isFalse);
    });

    test('unlocks test mode and validates test_label selection while preserving custom baseUrl on lock',
        () async {
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final notifier = AppConfigNotifier(storage);
      await notifier.updateBaseUrl('https://tunnel-colab.example.com');

      await notifier.setTestModeUnlocked(true);
      notifier.setSelectedTestLabel('genuine_low_light');
      notifier.setBypassActiveLivenessForFasTest(true);

      expect(notifier.state.isTestModeUnlocked, isTrue);
      expect(notifier.state.selectedTestLabel, 'genuine_low_light');
      expect(notifier.state.isEvaluationProbeActive, isTrue);
      expect(notifier.state.isPassiveFasBypassActive, isTrue);
      expect(await storage.isTestModeEnabled(), isTrue);

      await notifier.setTestModeUnlocked(false);
      expect(notifier.state.isTestModeUnlocked, isFalse);
      expect(notifier.state.selectedTestLabel, isNull);
      expect(notifier.state.bypassActiveLivenessForFasTest, isFalse);
      expect(notifier.state.baseUrl, 'https://tunnel-colab.example.com');
    });
  });
}
