import 'package:flutter/foundation.dart';

import '../errors/financial_failure.dart';

/// Fixed UTC+7 offset for `Asia/Jakarta` (WIB has no daylight saving time).
const Duration kJakartaUtcOffset = Duration(hours: 7);

/// Immutable Gregorian calendar date in CashFlow's `Asia/Jakarta` accounting
/// timezone (`YYYY-MM-DD`).
///
/// Independent of the host device's local timezone settings.
@immutable
final class JakartaDate implements Comparable<JakartaDate> {
  const JakartaDate._(this.year, this.month, this.day);

  /// Constructs a validated Gregorian calendar date.
  ///
  /// Throws [InvalidDateFailure] for non-existent calendar dates such as
  /// `2026-02-29` or `2026-04-31`.
  factory JakartaDate(int year, int month, int day) {
    if (year < 1970 || year > 9999 || month < 1 || month > 12) {
      throw const InvalidDateFailure('Tanggal tidak valid.');
    }
    final maxDay = daysInMonth(year, month);
    if (day < 1 || day > maxDay) {
      throw const InvalidDateFailure('Tanggal kalender tidak valid.');
    }
    return JakartaDate._(year, month, day);
  }

  static final RegExp _isoPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Parses a canonical `YYYY-MM-DD` string and verifies it is a real date.
  factory JakartaDate.parse(String raw) {
    final match = _isoPattern.firstMatch(raw);
    if (match == null) {
      throw const InvalidDateFailure('Format tanggal harus YYYY-MM-DD.');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    return JakartaDate(year, month, day);
  }

  /// Converts a UTC [DateTime] into its `Asia/Jakarta` accounting date.
  factory JakartaDate.fromUtcDateTime(DateTime instant) {
    final shifted = instant.toUtc().add(kJakartaUtcOffset);
    return JakartaDate(shifted.year, shifted.month, shifted.day);
  }

  /// Converts UTC epoch milliseconds into its `Asia/Jakarta` accounting date.
  factory JakartaDate.fromUtcEpochMs(int epochMs) =>
      JakartaDate.fromUtcDateTime(
        DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true),
      );

  final int year;
  final int month;
  final int day;

  /// Returns `true` iff [year] is a Gregorian leap year.
  static bool isLeapYear(int year) =>
      (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);

  /// Returns the exact number of calendar days in ([year], [month]).
  static int daysInMonth(int year, int month) => switch (month) {
    1 || 3 || 5 || 7 || 8 || 10 || 12 => 31,
    4 || 6 || 9 || 11 => 30,
    2 => isLeapYear(year) ? 29 : 28,
    _ => throw const InvalidDateFailure('Bulan tidak valid.'),
  };

  /// Canonical `YYYY-MM-DD` storage representation.
  String toIsoDate() {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Returns the [MonthPeriod] containing this date.
  MonthPeriod toMonthPeriod() => MonthPeriod(year, month);

  /// Returns `true` iff this date is the first day of its month (`YYYY-MM-01`).
  bool get isFirstOfMonth => day == 1;

  /// Exact signed calendar-day difference `other - this`.
  ///
  /// For example, `2026-11-24.daysUntil(2026-12-04) == 10`.
  /// Computed on calendar dates directly, never by dividing arbitrary
  /// wall-clock milliseconds by 24 hours.
  int daysUntil(JakartaDate other) {
    final startUtc = DateTime.utc(year, month, day);
    final endUtc = DateTime.utc(other.year, other.month, other.day);
    return endUtc.difference(startUtc).inDays;
  }

  bool isBefore(JakartaDate other) => compareTo(other) < 0;
  bool isAfter(JakartaDate other) => compareTo(other) > 0;
  bool isOnOrBefore(JakartaDate other) => compareTo(other) <= 0;
  bool isOnOrAfter(JakartaDate other) => compareTo(other) >= 0;

  @override
  int compareTo(JakartaDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JakartaDate &&
          other.year == year &&
          other.month == month &&
          other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIsoDate();
}

/// Half-open monthly accounting interval `[startDate, nextMonthStartDate)` in
/// `Asia/Jakarta`.
@immutable
final class MonthPeriod implements Comparable<MonthPeriod> {
  const MonthPeriod._(this.year, this.month);

  factory MonthPeriod(int year, int month) {
    if (year < 1970 || year > 9999 || month < 1 || month > 12) {
      throw const InvalidDateFailure('Periode bulan tidak valid.');
    }
    return MonthPeriod._(year, month);
  }

  static final RegExp _ymPattern = RegExp(r'^(\d{4})-(\d{2})$');

  /// Parses `YYYY-MM` into a validated [MonthPeriod].
  factory MonthPeriod.parseYearMonth(String raw) {
    final match = _ymPattern.firstMatch(raw);
    if (match == null) {
      throw const InvalidDateFailure('Format periode harus YYYY-MM.');
    }
    return MonthPeriod(int.parse(match.group(1)!), int.parse(match.group(2)!));
  }

  /// Parses a canonical `budgets.period_start` (`YYYY-MM-01`) into a
  /// [MonthPeriod]. Rejects non-first-day dates.
  factory MonthPeriod.fromPeriodStart(String rawDate) {
    final date = JakartaDate.parse(rawDate);
    if (!date.isFirstOfMonth) {
      throw const InvalidDateFailure(
        'Tanggal awal periode anggaran harus hari pertama bulan (tanggal 01).',
      );
    }
    return MonthPeriod(date.year, date.month);
  }

  final int year;
  final int month;

  /// Inclusive lower boundary (`YYYY-MM-01`).
  JakartaDate get startDate => JakartaDate(year, month, 1);

  /// Exclusive upper boundary (first day of the next calendar month).
  JakartaDate get nextMonthStartDate => month == 12
      ? JakartaDate(year + 1, 1, 1)
      : JakartaDate(year, month + 1, 1);

  /// Inclusive SQL/storage representation for `budgets.period_start` (`YYYY-MM-01`).
  String get periodStartIso => startDate.toIsoDate();

  /// Exclusive upper bound string (`YYYY-MM-01` of the next month).
  String get nextMonthStartIso => nextMonthStartDate.toIsoDate();

  /// Compact `YYYY-MM` representation.
  String toYearMonth() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  /// Returns `true` iff [date] lies inside `[startDate, nextMonthStartDate)`.
  bool contains(JakartaDate date) =>
      date.isOnOrAfter(startDate) && date.isBefore(nextMonthStartDate);

  @override
  int compareTo(MonthPeriod other) => year != other.year
      ? year.compareTo(other.year)
      : month.compareTo(other.month);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthPeriod && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => toYearMonth();
}
