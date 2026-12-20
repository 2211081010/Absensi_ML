/// Utilitas konversi waktu ke zona waktu Asia/Jakarta (UTC+07:00, tanpa DST).
const Duration _jakartaOffset = Duration(hours: 7);

String _twoDigits(int value) => value.toString().padLeft(2, '0');

/// Mengonversi [dateTime] ke `Asia/Jakarta` dan memformatnya sebagai
/// ISO-8601 dengan offset eksplisit `+07:00` (contoh: `2026-12-21T08:15:30+07:00`).
String toJakartaIso8601(DateTime dateTime) {
  final jakarta = dateTime.toUtc().add(_jakartaOffset);
  final year = jakarta.year.toString().padLeft(4, '0');
  final month = _twoDigits(jakarta.month);
  final day = _twoDigits(jakarta.day);
  final hour = _twoDigits(jakarta.hour);
  final minute = _twoDigits(jakarta.minute);
  final second = _twoDigits(jakarta.second);
  return '$year-$month-${day}T$hour:$minute:$second+07:00';
}

/// Mem-parsing string tanggal/waktu ISO-8601 menjadi waktu `Asia/Jakarta`
/// dalam format jam bersih `HH:mm`.
///
/// Mengembalikan `null` jika [iso] kosong atau tidak dapat diparse.
String? formatJakartaTimeHHmm(String? iso) {
  if (iso == null || iso.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(iso.trim());
  if (parsed != null) {
    final jakarta = parsed.toUtc().add(_jakartaOffset);
    return '${_twoDigits(jakarta.hour)}:${_twoDigits(jakarta.minute)}';
  }
  if (iso.length >= 16) {
    return iso.substring(11, 16);
  }
  return null;
}
