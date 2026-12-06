import 'jakarta_date.dart';

const List<String> _indonesianMonthsLong = [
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

const List<String> _indonesianMonthsShort = [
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

/// Formats a [JakartaDate] in full Indonesian calendar style, e.g. `24 November 2026`.
String formatIndonesianDate(JakartaDate date) =>
    '${date.day} ${_indonesianMonthsLong[date.month - 1]} ${date.year}';

/// Formats a [JakartaDate] in compact Indonesian style, e.g. `24 Nov 2026`.
String formatIndonesianShortDate(JakartaDate date) =>
    '${date.day} ${_indonesianMonthsShort[date.month - 1]} ${date.year}';

/// Extracts WIB (`Asia/Jakarta`, UTC+7) hour and minute from UTC epoch milliseconds.
({int hour, int minute}) jakartaTimeOfDayFromUtcEpochMs(int utcEpochMs) {
  final shifted = DateTime.fromMillisecondsSinceEpoch(
    utcEpochMs,
    isUtc: true,
  ).add(kJakartaUtcOffset);
  return (hour: shifted.hour, minute: shifted.minute);
}

/// Converts a canonical [JakartaDate] and WIB clock (`hour`, `minute`) into
/// UTC epoch milliseconds whose Jakarta date is guaranteed to equal [date].
int jakartaDateTimeToUtcEpochMs(
  JakartaDate date, {
  required int hour,
  required int minute,
}) {
  final wibAsUtc = DateTime.utc(date.year, date.month, date.day, hour, minute);
  return wibAsUtc.subtract(kJakartaUtcOffset).millisecondsSinceEpoch;
}

/// Formats Indonesian 24-hour clock with dot separator, e.g. `12.30`.
String formatIndonesianTime(int hour, int minute) {
  final h = hour.toString().padLeft(2, '0');
  final m = minute.toString().padLeft(2, '0');
  return '$h.$m';
}

/// Formats UTC epoch milliseconds as Indonesian Jakarta date & time,
/// e.g. `24 Nov 2026 · 12.30`.
String formatIndonesianDateTime(int utcEpochMs) {
  final date = JakartaDate.fromUtcEpochMs(utcEpochMs);
  final time = jakartaTimeOfDayFromUtcEpochMs(utcEpochMs);
  return '${formatIndonesianShortDate(date)} · '
      '${formatIndonesianTime(time.hour, time.minute)}';
}

/// Converts a calendar [JakartaDate] into a wall-clock [DateTime] suitable for
/// Flutter's `showDatePicker` without timezone day drift.
DateTime jakartaDateToPickerDate(JakartaDate date) =>
    DateTime(date.year, date.month, date.day);

/// Converts a date chosen from Flutter's `showDatePicker` back to a canonical
/// [JakartaDate] using its calendar Y/M/D components directly.
JakartaDate pickerDateToJakartaDate(DateTime picked) =>
    JakartaDate(picked.year, picked.month, picked.day);
