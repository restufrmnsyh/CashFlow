import 'jakarta_date.dart';

/// Injectable UTC clock for deterministic accounting timestamps and dates.
abstract interface class CashFlowClock {
  /// Returns the current UTC instant.
  DateTime nowUtc();

  /// Returns the current UTC epoch milliseconds.
  int nowEpochMs() => nowUtc().millisecondsSinceEpoch;

  /// Returns today's calendar date in `Asia/Jakarta` (UTC+7).
  JakartaDate todayJakarta() => JakartaDate.fromUtcDateTime(nowUtc());
}

/// Production clock backed by system UTC time.
final class SystemCashFlowClock implements CashFlowClock {
  const SystemCashFlowClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  int nowEpochMs() => nowUtc().millisecondsSinceEpoch;

  @override
  JakartaDate todayJakarta() => JakartaDate.fromUtcDateTime(nowUtc());
}

/// Deterministic mutable/fixed clock for tests and fixtures.
final class FixedCashFlowClock implements CashFlowClock {
  FixedCashFlowClock(DateTime initialUtc) : _currentUtc = initialUtc.toUtc();

  DateTime _currentUtc;

  void setNowUtc(DateTime nextUtc) {
    _currentUtc = nextUtc.toUtc();
  }

  void advance(Duration delta) {
    _currentUtc = _currentUtc.add(delta);
  }

  @override
  DateTime nowUtc() => _currentUtc;

  @override
  int nowEpochMs() => _currentUtc.millisecondsSinceEpoch;

  @override
  JakartaDate todayJakarta() => JakartaDate.fromUtcDateTime(_currentUtc);
}
