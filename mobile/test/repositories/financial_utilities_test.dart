import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/errors/financial_failure.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/core/utils/money_math.dart';
import 'package:cashflow/core/utils/rupiah.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IDR parsing, formatting, and integer bounds', () {
    test('parses valid grouped, ungrouped, and Rp-prefixed IDR strings', () {
      expect(MoneyMath.parseIdrAmount('35000'), 35000);
      expect(MoneyMath.parseIdrAmount('35.000'), 35000);
      expect(MoneyMath.parseIdrAmount('Rp5.245.000'), 5245000);
      expect(
        MoneyMath.parseIdrAmount('Rp 1.000.000.000.000'),
        kMaxIndividualAmount,
      );
      expect(MoneyMath.parseIdrAmount('0', allowZero: true), 0);
      expect(
        MoneyMath.parseIdrAmount('', allowZero: true, emptyAsZero: true),
        0,
      );

      // Formatting round-trip preserves exact integer values.
      for (final value in [1, 2500, 35000, 5245000, kMaxIndividualAmount]) {
        expect(MoneyMath.parseIdrAmount(rupiah(value)), value);
      }
      expect(rupiah(-552500), '−Rp552.500');
      expect(rupiahExpense(35000), '−Rp35.000');
      expect(rupiahIncome(6500000), '+Rp6.500.000');
      expect(rupiahSigned(0), 'Rp0');
    });

    test(
      'rejects empty required, zero, decimal, malformed, negative, and max+1',
      () {
        for (final bad in [
          '',
          '   ',
          'Rp',
          '0',
          '-5000',
          '+5000',
          '35.000,50',
          '35000.5',
          '1e5',
          '1.23',
          '01.000',
          '1.000.000.000.001',
          '999999999999999999999999',
        ]) {
          expect(
            () => MoneyMath.parseIdrAmount(bad),
            throwsA(isA<InvalidInputFailure>()),
            reason: 'Expected invalid IDR input to throw for "$bad"',
          );
        }

        expect(
          () => MoneyMath.validatePositiveAmount(0),
          throwsA(isA<InvalidInputFailure>()),
        );
        expect(
          () => MoneyMath.validateNonNegativeAmount(-1),
          throwsA(isA<InvalidInputFailure>()),
        );
        expect(
          () => MoneyMath.validateNonNegativeAmount(kMaxIndividualAmount + 1),
          throwsA(isA<InvalidInputFailure>()),
        );
      },
    );
  });

  group('Checked integer arithmetic and business rounding', () {
    test('detects aggregate overflow before wraparound', () {
      expect(MoneyMath.checkedAdd(kMaxAggregateAmount, 0), kMaxAggregateAmount);
      expect(
        () => MoneyMath.checkedAdd(kMaxAggregateAmount, 1),
        throwsA(isA<ArithmeticOverflowFailure>()),
      );
      expect(
        () => MoneyMath.checkedSubtract(-kMaxAggregateAmount, 1),
        throwsA(isA<ArithmeticOverflowFailure>()),
      );
      expect(
        () => MoneyMath.checkedSum([kMaxAggregateAmount, 1]),
        throwsA(isA<ArithmeticOverflowFailure>()),
      );
      // Extreme int64 near-max must also fail cleanly without wrapping.
      expect(
        () => MoneyMath.checkedAdd(9223372036854775807, 1),
        throwsA(isA<ArithmeticOverflowFailure>()),
      );
    });

    test('evaluates budget thresholds with exact rational ratios and half-up rounding', () {
      // 79.999% -> normal even though nearest whole percent rounds to 80%!
      expect(
        MoneyMath.evaluateBudgetStatus(spent: 79999, limit: 100000),
        BudgetThresholdStatus.normal,
      );
      expect(MoneyMath.budgetWholePercent(spent: 79999, limit: 100000), 80);

      // Exact 80% -> warning
      expect(
        MoneyMath.evaluateBudgetStatus(spent: 520000, limit: 650000),
        BudgetThresholdStatus.warning,
      );
      expect(MoneyMath.budgetWholePercent(spent: 520000, limit: 650000), 80);

      // 99.999% -> warning even though rounded display is 100%!
      expect(
        MoneyMath.evaluateBudgetStatus(spent: 99999, limit: 100000),
        BudgetThresholdStatus.warning,
      );
      expect(MoneyMath.budgetWholePercent(spent: 99999, limit: 100000), 100);

      // Exact 100% -> reached; >100% -> exceeded
      expect(
        MoneyMath.evaluateBudgetStatus(spent: 520000, limit: 520000),
        BudgetThresholdStatus.reached,
      );
      expect(
        MoneyMath.evaluateBudgetStatus(spent: 520000, limit: 400000),
        BudgetThresholdStatus.exceeded,
      );
      expect(MoneyMath.budgetWholePercent(spent: 520000, limit: 400000), 130);

      // Frozen overview: 1,255,000 / 2,150,000 -> 58.4% ("58,4%")
      final tenths = MoneyMath.budgetOverviewTenthsPercent(
        spent: 1255000,
        limit: 2150000,
      );
      expect(tenths, 584);
      expect(MoneyMath.formatIndonesianTenthsPercent(tenths), '58,4%');
    });

    test('computes Safe-to-Spend integer floor without division by zero', () {
      expect(
        MoneyMath.calculateSafeToSpendDaily(
          availableFunds: 840000,
          remainingDays: 10,
        ),
        84000,
      );
      // 10 / 3 -> 3 (residual 1 stays reserved; never rounds up)
      expect(
        MoneyMath.calculateSafeToSpendDaily(
          availableFunds: 10,
          remainingDays: 3,
        ),
        3,
      );
      // Zero / negative days or negative available funds -> 0
      expect(
        MoneyMath.calculateSafeToSpendDaily(
          availableFunds: 840000,
          remainingDays: 0,
        ),
        0,
      );
      expect(
        MoneyMath.calculateSafeToSpendDaily(
          availableFunds: 840000,
          remainingDays: -2,
        ),
        0,
      );
      expect(
        MoneyMath.calculateSafeToSpendDaily(
          availableFunds: -1955000,
          remainingDays: 10,
        ),
        0,
      );
    });
  });

  group('Asia/Jakarta calendar dates and monthly periods', () {
    test('converts UTC instants to Jakarta calendar dates across midnight boundary', () {
      // 2026-11-24 16:59:59 UTC == 2026-11-24 23:59:59 WIB
      expect(
        JakartaDate.fromUtcDateTime(DateTime.utc(2026, 11, 24, 16, 59, 59)),
        JakartaDate(2026, 11, 24),
      );
      // 2026-11-24 17:00:00 UTC == 2026-11-25 00:00:00 WIB
      expect(
        JakartaDate.fromUtcDateTime(DateTime.utc(2026, 11, 24, 17, 0, 0)),
        JakartaDate(2026, 11, 25),
      );
      // 2026-12-31 17:00:00 UTC == 2027-01-01 00:00:00 WIB (year boundary)
      expect(
        JakartaDate.fromUtcDateTime(DateTime.utc(2026, 12, 31, 17, 0, 0)),
        JakartaDate(2027, 1, 1),
      );
    });

    test('validates leap years, invalid dates, calendar-day deltas, and MonthPeriod', () {
      expect(JakartaDate.parse('2024-02-29').toIsoDate(), '2024-02-29');
      expect(JakartaDate.parse('2000-02-29').toIsoDate(), '2000-02-29');
      for (final badDate in [
        '2026-02-29',
        '2026-04-31',
        '2026-13-01',
        '2026-00-10',
        '2026-11-32',
        '24-11-2026',
      ]) {
        expect(
          () => JakartaDate.parse(badDate),
          throwsA(isA<InvalidDateFailure>()),
        );
      }

      // 24 Nov -> 4 Dec 2026 = 10 days (today included, income date excluded)
      expect(JakartaDate(2026, 11, 24).daysUntil(JakartaDate(2026, 12, 4)), 10);
      expect(JakartaDate(2026, 12, 4).daysUntil(JakartaDate(2026, 12, 4)), 0);

      // Half-open MonthPeriod [start, nextStart) including December rollover
      final dec = MonthPeriod.fromPeriodStart('2026-12-01');
      expect(dec.periodStartIso, '2026-12-01');
      expect(dec.nextMonthStartIso, '2027-01-01');
      expect(dec.contains(JakartaDate(2026, 12, 1)), isTrue);
      expect(dec.contains(JakartaDate(2026, 12, 31)), isTrue);
      expect(dec.contains(JakartaDate(2027, 1, 1)), isFalse);
      expect(
        () => MonthPeriod.fromPeriodStart('2026-12-15'),
        throwsA(isA<InvalidDateFailure>()),
      );
    });
  });
}
