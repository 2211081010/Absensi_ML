import 'package:absensi_wajah/core/errors/api_error.dart';
import 'package:absensi_wajah/features/attendance/models/attendance_models.dart';
import 'package:absensi_wajah/features/history/presentation/history_providers.dart';
import 'package:absensi_wajah/features/history/presentation/history_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HistoryScreen', () {
    testWidgets('renders empty state when no events', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            attendanceHistoryProvider.overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum Ada Riwayat Absensi'), findsOneWidget);
    });

    testWidgets('renders check_in and check_out items with scores and status',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            attendanceHistoryProvider.overrideWith(
              (ref) async => const [
                AttendanceEventResult(
                  eventId: 1,
                  type: AttendanceType.checkIn,
                  date: '2026-12-21',
                  capturedAt: '2026-12-21T07:55:00+07:00',
                  decision: DecisionZone.accept,
                  attendanceStatus: 'on_time',
                  cosineSimilarity: 0.845,
                  fasScore: 0.932,
                ),
                AttendanceEventResult(
                  eventId: 2,
                  type: AttendanceType.checkOut,
                  date: '2026-12-21',
                  capturedAt: '2026-12-21T16:40:00+07:00',
                  decision: DecisionZone.softReject,
                  cosineSimilarity: 0.372,
                  fasScore: 0.715,
                  reviewRequestedAt: '2026-12-21T16:41:00+07:00',
                  reasonCode: 'SOFT_REJECT_GREY_ZONE',
                ),
              ],
            ),
          ],
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Senin, 21 Des 2026'), findsOneWidget);
      expect(find.text('Absen Masuk'), findsOneWidget);
      expect(find.text('07:55 WIB'), findsOneWidget);
      expect(find.text('ACCEPT'), findsOneWidget);
      expect(find.text('Tepat Waktu'), findsOneWidget);
      expect(find.text('0.845'), findsOneWidget);
      expect(find.text('0.932'), findsOneWidget);

      expect(find.text('Absen Pulang'), findsOneWidget);
      expect(find.text('16:40 WIB'), findsOneWidget);
      expect(find.text('SOFT_REJECT'), findsOneWidget);
      expect(find.text('Review Admin diajukan'), findsOneWidget);
      expect(find.text('SOFT_REJECT_GREY_ZONE'), findsOneWidget);
    });

    testWidgets('renders error banner on API failure', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            attendanceHistoryProvider.overrideWith(
              (ref) async => throw const ApiError(
                errorCode: 'SERVICE_TIMEOUT',
                statusCode: 504,
                message: 'Server lambat merespons.',
              ),
            ),
          ],
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gagal Memuat Riwayat'), findsOneWidget);
      expect(find.text('Server lambat merespons.'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
    });
  });
}
