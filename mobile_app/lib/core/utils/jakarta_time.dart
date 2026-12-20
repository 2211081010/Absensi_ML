/// Utilitas konversi waktu ke zona waktu Asia/Jakarta (UTC+07:00, tanpa DST).
const Duration _jakartaOffset = Duration(hours: 7);

const List<String> _idWeekdays = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

const List<String> _idMonths = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const List<String> _idMonthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String _twoDigits(int value) => value.toString().padLeft(2, '0');

DateTime toJakartaDateTime(DateTime dateTime) =>
    dateTime.toUtc().add(_jakartaOffset);

/// Mengonversi [dateTime] ke `Asia/Jakarta` dan memformatnya sebagai
/// ISO-8601 dengan offset eksplisit `+07:00` (contoh: `2026-12-21T08:15:30+07:00`).
String toJakartaIso8601(DateTime dateTime) {
  final jakarta = toJakartaDateTime(dateTime);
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
    final jakarta = toJakartaDateTime(parsed);
    return '${_twoDigits(jakarta.hour)}:${_twoDigits(jakarta.minute)}';
  }
  if (iso.length >= 16) {
    return iso.substring(11, 16);
  }
  return null;
}

/// Format jam saat ini di Jakarta (`HH:mm:ss`).
String formatJakartaClockHHmmss(DateTime now) {
  final jakarta = toJakartaDateTime(now);
  return '${_twoDigits(jakarta.hour)}:${_twoDigits(jakarta.minute)}:${_twoDigits(jakarta.second)}';
}

/// Format tanggal Indonesia penuh (`Senin, 21 Desember 2026`).
String formatIndonesianFullDate(DateTime dateTime) {
  final jakarta = toJakartaDateTime(dateTime);
  final weekday = _idWeekdays[jakarta.weekday - 1];
  final month = _idMonths[jakarta.month - 1];
  return '$weekday, ${jakarta.day} $month ${jakarta.year}';
}

/// Format string tanggal `YYYY-MM-DD` menjadi `Senin, 21 Des 2026`.
String formatIndonesianDateString(String? rawDate, {bool shortMonth = true}) {
  if (rawDate == null || rawDate.trim().isEmpty) return '-';
  final parsed = DateTime.tryParse(rawDate.trim());
  if (parsed == null) return rawDate;
  final weekday = _idWeekdays[parsed.weekday - 1];
  final monthList = shortMonth ? _idMonthsShort : _idMonths;
  final month = monthList[parsed.month - 1];
  return '$weekday, ${parsed.day} $month ${parsed.year}';
}

/// Format tanggal `YYYY-MM-DD` untuk query API.
String formatApiDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  return '$year-${_twoDigits(date.month)}-${_twoDigits(date.day)}';
}

/// Sapaan waktu kontekstual zona WIB.
String jakartaGreeting(DateTime now) {
  final hour = toJakartaDateTime(now).hour;
  if (hour < 11) return 'Selamat pagi';
  if (hour < 15) return 'Selamat siang';
  if (hour < 18) return 'Selamat sore';
  return 'Selamat malam';
}
