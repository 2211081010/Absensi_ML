import 'package:absensi_wajah/core/utils/jakarta_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('jakarta_time', () {
    test('toJakartaIso8601 converts UTC to +07:00', () {
      final utc = DateTime.utc(2026, 12, 21, 1, 5, 9);
      expect(toJakartaIso8601(utc), '2026-12-21T08:05:09+07:00');
    });

    test('toJakartaIso8601 rolls over day boundary correctly', () {
      final utc = DateTime.utc(2026, 12, 20, 20, 30, 0);
      expect(toJakartaIso8601(utc), '2026-12-21T03:30:00+07:00');
    });

    test('formatJakartaTimeHHmm converts UTC Z timestamp to WIB HH:mm', () {
      expect(formatJakartaTimeHHmm('2026-12-21T01:15:00Z'), '08:15');
    });

    test('formatJakartaTimeHHmm preserves +07:00 timestamp', () {
      expect(formatJakartaTimeHHmm('2026-12-21T08:45:12+07:00'), '08:45');
    });

    test('formatJakartaTimeHHmm converts other offsets to +07:00', () {
      expect(formatJakartaTimeHHmm('2026-12-21T10:00:00+09:00'), '08:00');
    });

    test('formatJakartaTimeHHmm returns null on empty or null input', () {
      expect(formatJakartaTimeHHmm(null), isNull);
      expect(formatJakartaTimeHHmm('   '), isNull);
    });
  });
}
