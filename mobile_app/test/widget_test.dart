import 'package:absensi_wajah/app.dart';
import 'package:absensi_wajah/core/security/auth_session_provider.dart';
import 'package:absensi_wajah/core/security/secure_storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/in_memory_storage.dart';

void main() {
  testWidgets(
      'AbsensiWajahApp renders bootstrap login, server settings, and 5x tap test mode',
      (tester) async {
    final storage = SecureStorageService(storage: InMemoryKeyValueStorage());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          authSessionProvider.overrideWith((ref) {
            final notifier = AuthSessionNotifier(storage);
            notifier.restore();
            return notifier;
          }),
        ],
        child: const AbsensiWajahApp(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Masuk ke Akun Karyawan'), findsOneWidget);
    // Secara default tampilan bersih: kotak URL server dan ikon pengaturan server disembunyikan.
    expect(find.text('http://10.0.2.2:8000'), findsNothing);
    expect(find.byIcon(Icons.settings_ethernet), findsNothing);

    // Tap versi aplikasi 5x untuk memunculkan Pengaturan Server & Mode Uji Skripsi.
    final versionText = find.textContaining('FurgeTech');
    await tester.ensureVisible(versionText);
    for (var i = 0; i < 5; i++) {
      await tester.tap(versionText);
    }
    await tester.pumpAndSettle();

    expect(find.text('Mode Uji Skripsi Aktif'), findsOneWidget);
    expect(find.text('http://10.0.2.2:8000'), findsOneWidget);

    // Buka sheet pengaturan server dinamis.
    await tester.tap(find.byIcon(Icons.settings_ethernet));
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan Server API'), findsOneWidget);
    expect(
      find.text('Mode Uji Evaluasi Skripsi (test_label)'),
      findsOneWidget,
    );
  });
}
