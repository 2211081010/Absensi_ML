import 'package:absensi_wajah/core/errors/api_error.dart';
import 'package:absensi_wajah/core/security/secure_storage_service.dart';
import 'package:absensi_wajah/core/theme/app_theme.dart';
import 'package:absensi_wajah/features/auth/data/auth_repository.dart';
import 'package:absensi_wajah/features/auth/models/auth_models.dart';
import 'package:absensi_wajah/features/auth/presentation/account_screen.dart';
import 'package:absensi_wajah/features/auth/presentation/auth_providers.dart';
import 'package:absensi_wajah/features/auth/presentation/home_screen.dart';
import 'package:absensi_wajah/features/auth/presentation/login_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/in_memory_storage.dart';

class _FakeSecureStorage extends SecureStorageService {
  _FakeSecureStorage() : super(storage: InMemoryKeyValueStorage());
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({
    this.loginError,
  }) : super(dio: Dio(), storage: _FakeSecureStorage());

  final ApiError? loginError;

  @override
  Future<LoginResult> login({
    required String login,
    required String password,
  }) async {
    if (loginError != null) throw loginError!;
    return const LoginResult(
      token: 'fake-token',
      tokenType: 'Bearer',
      user: UserProfile(
        id: 1,
        name: 'Karyawan Uji',
        email: 'uji@perusahaan.test',
        faceStatus: 'approved',
      ),
    );
  }
}

MeStatusResponse _buildStatus({
  required String faceStatus,
  required bool attendanceEnabled,
  required bool canCheckIn,
  required bool canCheckOut,
  String? disabledReasonCode,
  HolidayInfo? holiday,
}) {
  return MeStatusResponse(
    user: UserProfile(
      id: 1,
      employeeNumber: 'EMP001',
      name: 'Karyawan Uji',
      email: 'uji@perusahaan.test',
      faceStatus: faceStatus,
    ),
    faceStatus: faceStatus,
    workSchedule: const WorkSchedule(
      workStartTime: '08:00:00',
      workEndTime: '17:00:00',
      checkInOpenTime: '06:00:00',
      checkOutCloseTime: '20:00:00',
      lateToleranceMinutes: 10,
      earlyLeaveToleranceMinutes: 10,
      workDays: [1, 2, 3, 4, 5],
    ),
    isWorkingDay: disabledReasonCode != 'NON_WORKING_DAY' && holiday == null,
    holiday: holiday,
    attendanceEnabled: attendanceEnabled,
    disabledReasonCode: disabledReasonCode,
    canCheckIn: canCheckIn,
    canCheckOut: canCheckOut,
  );
}

void main() {
  group('LoginScreen', () {
    testWidgets('validates empty fields', (tester) async {
      final storage = _FakeSecureStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const LoginScreen()),
        ),
      );

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();

      expect(find.text('Email atau NIK wajib diisi.'), findsOneWidget);
      expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);
    });

    testWidgets('shows error banner on 401 UNAUTHENTICATED', (tester) async {
      final storage = _FakeSecureStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(
              _FakeAuthRepository(
                loginError: const ApiError(
                  errorCode: 'UNAUTHENTICATED',
                  statusCode: 401,
                  message: 'Email/NIK atau password tidak valid.',
                ),
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const LoginScreen()),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('login_identifier_field')),
        'salah@perusahaan.test',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'wrongpass',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Login Gagal'), findsOneWidget);
      expect(find.text('Email/NIK atau password tidak valid.'), findsOneWidget);
    });

    testWidgets(
        'hides server settings by default and toggles them with 5 taps on version',
        (tester) async {
      final storage = _FakeSecureStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Default: bersih tanpa ikon/box Pengaturan Server & tanpa banner Mode Uji
      expect(find.byKey(const Key('login_server_settings_icon')), findsNothing);
      expect(find.byKey(const Key('login_server_url_box')), findsNothing);
      expect(find.text('Mode Uji Skripsi Aktif'), findsNothing);

      // Tap 5x pada teks versi -> muncul
      final versionTarget = find.byKey(const Key('login_version_tap_target'));
      await tester.ensureVisible(versionTarget);
      for (var i = 0; i < 5; i++) {
        await tester.tap(versionTarget);
      }
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('login_server_settings_icon')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('login_server_url_box')), findsOneWidget);
      expect(find.text('Mode Uji Skripsi Aktif'), findsOneWidget);

      // Tunggu SnackBar menghilang lalu Tap 5x lagi -> tersembunyi kembali
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.ensureVisible(versionTarget);
      for (var i = 0; i < 5; i++) {
        await tester.tap(versionTarget);
      }
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_server_settings_icon')), findsNothing);
      expect(find.byKey(const Key('login_server_url_box')), findsNothing);
    });
  });

  group('AccountScreen', () {
    testWidgets(
        'hides server settings by default and toggles with 5 taps on version tile',
        (tester) async {
      final storage = _FakeSecureStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            meStatusProvider.overrideWith(
              (ref) async => _buildStatus(
                faceStatus: 'approved',
                attendanceEnabled: true,
                canCheckIn: true,
                canCheckOut: false,
              ),
            ),
          ],
          child:
              MaterialApp(theme: AppTheme.light(), home: const AccountScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('account_server_settings_tile')),
        findsNothing,
      );
      expect(find.text('Mode Uji'), findsNothing);

      final tile = find.byKey(const Key('account_version_tap_target'));
      await tester.ensureVisible(tile);
      for (var i = 0; i < 5; i++) {
        await tester.tap(tile);
      }
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('account_server_settings_tile')),
        findsOneWidget,
      );
      expect(find.text('Mode Uji'), findsOneWidget);
    });
  });

  group('HomeScreen', () {
    testWidgets('enables check-in button on working day with approved face',
        (tester) async {
      final storage = _FakeSecureStorage();
      await storage.saveAuthToken('valid-token');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            meStatusProvider.overrideWith(
              (ref) async => _buildStatus(
                faceStatus: 'approved',
                attendanceEnabled: true,
                canCheckIn: true,
                canCheckOut: false,
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final checkInBtn = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('check_in_button')),
          matching: find.byType(FilledButton),
        ),
      );
      final checkOutBtn = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('check_out_button')),
          matching: find.byType(FilledButton),
        ),
      );

      expect(checkInBtn.onPressed, isNotNull);
      expect(checkOutBtn.onPressed, isNull);
      expect(find.text('Wajah Aktif'), findsOneWidget);
    });

    testWidgets('disables attendance buttons and shows banner on holiday',
        (tester) async {
      final storage = _FakeSecureStorage();
      await storage.saveAuthToken('valid-token');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            meStatusProvider.overrideWith(
              (ref) async => _buildStatus(
                faceStatus: 'approved',
                attendanceEnabled: false,
                canCheckIn: false,
                canCheckOut: false,
                disabledReasonCode: 'HOLIDAY',
                holiday: const HolidayInfo(
                  date: '2026-12-25',
                  name: 'Hari Raya Natal',
                  type: 'national',
                ),
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hari Libur Aktif'), findsOneWidget);
      expect(find.textContaining('Hari Raya Natal'), findsOneWidget);

      final checkInBtn = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('check_in_button')),
          matching: find.byType(FilledButton),
        ),
      );
      final checkOutBtn = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('check_out_button')),
          matching: find.byType(FilledButton),
        ),
      );

      expect(checkInBtn.onPressed, isNull);
      expect(checkOutBtn.onPressed, isNull);
    });

    testWidgets('shows INITIAL enroll button when face is unregistered',
        (tester) async {
      final storage = _FakeSecureStorage();
      await storage.saveAuthToken('valid-token');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            meStatusProvider.overrideWith(
              (ref) async => _buildStatus(
                faceStatus: 'unregistered',
                attendanceEnabled: false,
                canCheckIn: false,
                canCheckOut: false,
                disabledReasonCode: 'FACE_NOT_APPROVED',
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light(), home: const HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Wajah Belum Aktif'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Wajah'), findsOneWidget);
    });
  });
}
