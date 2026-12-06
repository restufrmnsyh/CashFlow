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

/// Converts a calendar [JakartaDate] into a wall-clock [DateTime] suitable for
/// Flutter's `showDatePicker` without timezone day drift.
DateTime jakartaDateToPickerDate(JakartaDate date) =>
    DateTime(date.year, date.month, date.day);

/// Converts a date chosen from Flutter's `showDatePicker` back to a canonical
/// [JakartaDate] using its calendar Y/M/D components directly.
JakartaDate pickerDateToJakartaDate(DateTime picked) =>
    JakartaDate(picked.year, picked.month, picked.day);
