import 'package:absensi_wajah/core/security/secure_storage_service.dart';
import 'package:absensi_wajah/core/theme/app_colors.dart';
import 'package:absensi_wajah/core/theme/app_theme.dart';
import 'package:absensi_wajah/core/theme/theme_mode_provider.dart';
import 'package:absensi_wajah/core/widgets/app_buttons.dart';
import 'package:absensi_wajah/features/attendance/models/attendance_models.dart';
import 'package:absensi_wajah/features/auth/models/auth_models.dart';
import 'package:absensi_wajah/features/auth/presentation/account_screen.dart';
import 'package:absensi_wajah/features/auth/presentation/auth_providers.dart';
import 'package:absensi_wajah/features/auth/presentation/home_screen.dart';
import 'package:absensi_wajah/features/auth/presentation/login_screen.dart';
import 'package:absensi_wajah/features/history/presentation/history_providers.dart';
import 'package:absensi_wajah/features/history/presentation/history_screen.dart';
import 'package:absensi_wajah/shared/liveness/face_guide_overlay_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/in_memory_storage.dart';

MeStatusResponse _sampleStatus() {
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
  group('ThemeModeNotifier & AppTheme', () {
    test('defaults to light mode and persists dark mode toggle', () async {
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final notifier = ThemeModeNotifier(storage);
      await notifier.load();
      expect(notifier.state, ThemeMode.light);

      await notifier.toggle();
      expect(notifier.state, ThemeMode.dark);
      expect(await storage.getThemeMode(), 'dark');

      final reloaded = ThemeModeNotifier(storage);
      await reloaded.load();
      expect(reloaded.state, ThemeMode.dark);
    });

    test('light and dark themes expose AppSemanticColors extension', () {
      final lightExt = AppTheme.light().extension<AppSemanticColors>();
      final darkExt = AppTheme.dark().extension<AppSemanticColors>();
      expect(lightExt, isNotNull);
      expect(darkExt, isNotNull);
      expect(lightExt!.surface, isNot(equals(darkExt!.surface)));
    });
  });

  group('Core widgets & compact viewport (360x640)', () {
    testWidgets('SecondaryButton shows CircularProgressIndicator when loading',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SecondaryButton(
              label: 'Tes Koneksi',
              isLoading: true,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('LoginScreen renders without overflow on 360x640 dark mode',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.dark,
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Masuk ke Akun Karyawan'), findsOneWidget);
    });

    testWidgets('HomeScreen & AccountScreen render cleanly on 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            meStatusProvider.overrideWith((ref) async => _sampleStatus()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Zahrah Rahman'), findsOneWidget);
      expect(find.text('WIB'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            meStatusProvider.overrideWith((ref) async => _sampleStatus()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const AccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Mode Gelap'), findsOneWidget);
    });

    testWidgets('HistoryScreen filter chip shows filtered empty state & reset',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          attendanceHistoryProvider.overrideWith(
            (ref) async => const <AttendanceEventResult>[],
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const HistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Belum Ada Riwayat Absensi'), findsOneWidget);

      await tester.tap(find.text('7 Hari'));
      await tester.pumpAndSettle();

      final filter = container.read(historyFilterProvider);
      expect(filter.from, isNotNull);
      expect(filter.to, isNotNull);
      expect(find.text('Tidak Ada Data pada Periode Ini'), findsOneWidget);
      expect(find.text('Reset Filter'), findsOneWidget);

      await tester.tap(find.text('Reset Filter'));
      await tester.pumpAndSettle();
      expect(container.read(historyFilterProvider).from, isNull);
      expect(find.text('Belum Ada Riwayat Absensi'), findsOneWidget);
    });

    testWidgets('FaceGuideOverlayPainter renders cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 520,
              child: CustomPaint(
                painter: FaceGuideOverlayPainter(
                  borderColor: const Color(0xFF22C55E),
                  progress: 0.65,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
