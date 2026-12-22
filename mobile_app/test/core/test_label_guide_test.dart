import 'package:absensi_wajah/core/config/app_config.dart';
import 'package:absensi_wajah/core/security/secure_storage_service.dart';
import 'package:absensi_wajah/core/theme/app_theme.dart';
import 'package:absensi_wajah/core/widgets/server_settings_sheet.dart';
import 'package:absensi_wajah/features/auth/models/auth_models.dart';
import 'package:absensi_wajah/features/auth/presentation/auth_providers.dart';
import 'package:absensi_wajah/features/auth/presentation/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/in_memory_storage.dart';

MeStatusResponse _sampleHomeStatus() {
  return const MeStatusResponse(
    user: UserProfile(
      id: 1,
      employeeNumber: 'EMP001',
      name: 'Zahrah Rahman',
      email: 'zahrah@perusahaan.test',
      faceStatus: 'approved',
    ),
    faceStatus: 'approved',
    workSchedule: WorkSchedule(
      workStartTime: '08:00:00',
      workEndTime: '17:00:00',
      checkInOpenTime: '06:00:00',
      checkOutCloseTime: '20:00:00',
      lateToleranceMinutes: 10,
      earlyLeaveToleranceMinutes: 10,
      workDays: [1, 2, 3, 4, 5],
    ),
    isWorkingDay: true,
    attendanceEnabled: true,
    canCheckIn: true,
    canCheckOut: false,
  );
}

void main() {
  group('TestLabelGuide & Mode Uji instructions', () {
    test('provides complete guide metadata for all 8 official test_label values',
        () {
      expect(AppConfig.guideForTestLabel(null), isNull);
      expect(AppConfig.guideForTestLabel(''), isNull);
      expect(AppConfig.guideForTestLabel('unknown_label'), isNull);

      for (final label in AppConfig.testLabels) {
        final guide = AppConfig.guideForTestLabel(label);
        expect(guide, isNotNull, reason: 'Missing guide for $label');
        expect(guide!.label, label);
        expect(guide.shortTitle.trim(), isNotEmpty);
        expect(guide.subject.trim(), isNotEmpty);
        expect(guide.instruction.trim(), isNotEmpty);
        expect(guide.toggleTip.trim(), isNotEmpty);
        expect(
          guide.isSpoofScenario,
          label.startsWith('spoof_'),
          reason: 'Unexpected spoof flag for $label',
        );
      }
    });

    testWidgets(
        'ServerSettingsSheet hides guide when locked and renders dynamic guide + 8-label dialog when unlocked',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final configNotifier = AppConfigNotifier(storage);
      await configNotifier.load();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            appConfigProvider.overrideWith((_) => configNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: ServerSettingsSheet(),
            ),
          ),
        ),
      );

      // Default locked: no Mode Uji guide UI shown
      expect(find.byKey(const Key('test_label_guide_card')), findsNothing);
      expect(
        find.byKey(const Key('show_all_test_label_guides_button')),
        findsNothing,
      );

      // Unlock Mode Uji and select 'impostor'
      await configNotifier.setTestModeUnlocked(true);
      configNotifier.setSelectedTestLabel('impostor');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('test_label_guide_card')), findsOneWidget);
      expect(
        find.textContaining('Orang lain (BUKAN pemilik akun'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('bypass_mismatch_warning')), findsNothing);

      // Turning bypass ON for a non-spoof scenario warns the tester
      configNotifier.setBypassActiveLivenessForFasTest(true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bypass_mismatch_warning')), findsOneWidget);

      // Switching to spoof_photo removes the mismatch warning and updates guide
      configNotifier.setSelectedTestLabel('spoof_photo');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bypass_mismatch_warning')), findsNothing);
      expect(
        find.textContaining('Cetakan foto wajah pemilik akun di kertas'),
        findsOneWidget,
      );

      // Open the 8-label reference dialog
      final guideButton =
          find.byKey(const Key('show_all_test_label_guides_button'));
      await tester.ensureVisible(guideButton);
      await tester.tap(guideButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('all_test_label_guides_dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('spoof_video —'), findsOneWidget);
    });

    testWidgets(
        'HomeScreen displays scenario instruction and bypass warning in probe card only when unlocked',
        (tester) async {
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final configNotifier = AppConfigNotifier(storage);
      await configNotifier.load();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            appConfigProvider.overrideWith((_) => configNotifier),
            meStatusProvider.overrideWith((_) async => _sampleHomeStatus()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('home_evaluation_probe_card')), findsNothing);

      await configNotifier.setTestModeUnlocked(true);
      configNotifier.setSelectedTestLabel('genuine_glasses');
      configNotifier.setBypassActiveLivenessForFasTest(true);
      await tester.pump();

      expect(
        find.byKey(const Key('home_evaluation_probe_card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home_test_label_instruction')),
        findsOneWidget,
      );
      expect(find.textContaining('Gunakan kacamata'), findsOneWidget);
      expect(
        find.byKey(const Key('home_bypass_mismatch_warning')),
        findsOneWidget,
      );
    });
  });
}

