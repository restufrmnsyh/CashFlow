import '../constants/cashflow_constants.dart';
import '../errors/financial_failure.dart';

/// Budget threshold state derived from exact rational integer ratios, never
/// from rounded display percentages.
enum BudgetThresholdStatus { normal, warning, reached, exceeded }

/// Exact integer financial parsing, validation, checked arithmetic, and
/// rounding helpers following `docs/BUSINESS_RULES.md`.
///
/// Never uses `double` for storing, parsing, or calculating monetary values.
abstract final class MoneyMath {
  static final RegExp _groupedOrPlainDigits = RegExp(
    r'^(\d+|[1-9]\d{0,2}(\.\d{3})+)$',
  );

  static final BigInt _bigMaxAggregate = BigInt.from(kMaxAggregateAmount);
  static final BigInt _bigMinAggregate = BigInt.from(-kMaxAggregateAmount);

  /// Parses an Indonesian integer IDR string (with optional `Rp` prefix and
  /// optional valid dot thousands grouping) into an exact `int`.
  ///
  /// Rejects decimals, malformed separators, exponents, signs, empty required
  /// input, and out-of-range values (> Rp1.000.000.000.000).
  static int parseIdrAmount(
    String raw, {
    bool allowZero = false,
    bool emptyAsZero = false,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (emptyAsZero) {
        if (!allowZero) {
          throw const InvalidInputFailure(
            'Nominal harus lebih besar dari Rp0.',
          );
        }
        return 0;
      }
      throw const InvalidInputFailure('Nominal wajib diisi.');
    }

    final withoutPrefix = trimmed.replaceFirst(RegExp(r'^Rp\s*'), '').trim();
    if (withoutPrefix.isEmpty) {
      throw const InvalidInputFailure('Nominal wajib diisi.');
    }

    if (!_groupedOrPlainDigits.hasMatch(withoutPrefix)) {
      throw const InvalidInputFailure(
        'Nominal harus berupa angka rupiah bulat yang valid.',
      );
    }

    final digits = withoutPrefix.replaceAll('.', '');
    // Guard against huge digit strings before int.tryParse / BigInt overflow.
    final parsedBig = BigInt.tryParse(digits);
    if (parsedBig == null) {
      throw const InvalidInputFailure('Nominal tidak valid.');
    }
    if (parsedBig > BigInt.from(kMaxIndividualAmount)) {
      throw const InvalidInputFailure(
        'Nominal melebihi batas maksimal Rp1.000.000.000.000.',
      );
    }

    final value = parsedBig.toInt();
    return allowZero
        ? validateNonNegativeAmount(value)
        : validatePositiveAmount(value);
  }

  /// Validates an individual strictly positive monetary amount (`1..1e12`).
  static int validatePositiveAmount(
    int amount, {
    String fieldName = 'Nominal',
  }) {
    if (amount < 1) {
      throw InvalidInputFailure('$fieldName harus lebih besar dari Rp0.');
    }
    if (amount > kMaxIndividualAmount) {
      throw InvalidInputFailure(
        '$fieldName melebihi batas maksimal Rp1.000.000.000.000.',
      );
    }
    return amount;
  }

  /// Validates an individual non-negative monetary amount (`0..1e12`).
  static int validateNonNegativeAmount(
    int amount, {
    String fieldName = 'Nominal',
  }) {
    if (amount < 0) {
      throw InvalidInputFailure('$fieldName tidak boleh bernilai negatif.');
    }
    if (amount > kMaxIndividualAmount) {
      throw InvalidInputFailure(
        '$fieldName melebihi batas maksimal Rp1.000.000.000.000.',
      );
    }
    return amount;
  }

  /// Ensures a computed balance or monetary aggregate remains within
  /// `[-1_000_000_000_000_000, +1_000_000_000_000_000]`.
  static int validateAggregateBounds(int value) {
    if (value > kMaxAggregateAmount || value < -kMaxAggregateAmount) {
      throw const ArithmeticOverflowFailure();
    }
    return value;
  }

  /// Checked integer addition bounded by `±kMaxAggregateAmount`.
  ///
  /// Uses [BigInt] intermediate so 64-bit signed integer wraparound is
  /// impossible before range checking.
  static int checkedAdd(int a, int b) {
    final sum = BigInt.from(a) + BigInt.from(b);
    if (sum > _bigMaxAggregate || sum < _bigMinAggregate) {
      throw const ArithmeticOverflowFailure();
    }
    return sum.toInt();
  }

  /// Checked integer subtraction (`a - b`) bounded by `±kMaxAggregateAmount`.
  static int checkedSubtract(int a, int b) {
    final diff = BigInt.from(a) - BigInt.from(b);
    if (diff > _bigMaxAggregate || diff < _bigMinAggregate) {
      throw const ArithmeticOverflowFailure();
    }
    return diff.toInt();
  }

  /// Checked integer aggregation over [values], guarding every intermediate
  /// step against overflow and final `±kMaxAggregateAmount` bounds.
  static int checkedSum(Iterable<int> values) {
    var running = BigInt.zero;
    for (final value in values) {
      running += BigInt.from(value);
      if (running > _bigMaxAggregate || running < _bigMinAggregate) {
        throw const ArithmeticOverflowFailure();
      }
    }
    return running.toInt();
  }

  /// Evaluates budget status using exact rational integer comparison:
  /// - `normal`: `spent / limit < 80%` (`spent * 100 < limit * 80`)
  /// - `warning`: `80% <= spent / limit < 100%`
  /// - `reached`: `spent == limit`
  /// - `exceeded`: `spent > limit`
  static BudgetThresholdStatus evaluateBudgetStatus({
    required int spent,
    required int limit,
  }) {
    validatePositiveAmount(limit, fieldName: 'Batas anggaran');
    if (spent < 0) {
      throw const InvalidInputFailure(
        'Total pengeluaran anggaran tidak valid.',
      );
    }
    if (spent > limit) return BudgetThresholdStatus.exceeded;
    if (spent == limit) return BudgetThresholdStatus.reached;
    final lhs = BigInt.from(spent) * BigInt.from(100);
    final rhs = BigInt.from(limit) * BigInt.from(80);
    return lhs >= rhs
        ? BudgetThresholdStatus.warning
        : BudgetThresholdStatus.normal;
  }

  /// Nearest whole percentage rounded half-up: `(spent * 100 + limit ~/ 2) ~/ limit`.
  static int budgetWholePercent({required int spent, required int limit}) {
    validatePositiveAmount(limit, fieldName: 'Batas anggaran');
    if (spent < 0) {
      throw const InvalidInputFailure(
        'Total pengeluaran anggaran tidak valid.',
      );
    }
    final bigLimit = BigInt.from(limit);
    final numerator =
        BigInt.from(spent) * BigInt.from(100) + (bigLimit ~/ BigInt.two);
    return (numerator ~/ bigLimit).toInt();
  }

  /// Tenths of a percent (permille, factor 1000) rounded half-up for overview
  /// display (e.g., `584` -> `"58,4%"`).
  static int budgetOverviewTenthsPercent({
    required int spent,
    required int limit,
  }) {
    validatePositiveAmount(limit, fieldName: 'Batas anggaran');
    if (spent < 0) {
      throw const InvalidInputFailure(
        'Total pengeluaran anggaran tidak valid.',
      );
    }
    final bigLimit = BigInt.from(limit);
    final numerator =
        BigInt.from(spent) * BigInt.from(1000) + (bigLimit ~/ BigInt.two);
    return (numerator ~/ bigLimit).toInt();
  }

  /// Formats [tenthsPercent] (e.g. `584`) into Indonesian decimal comma string
  /// (`"58,4%"`) without using floating-point arithmetic.
  static String formatIndonesianTenthsPercent(int tenthsPercent) {
    final whole = tenthsPercent ~/ 10;
    final tenths = tenthsPercent.abs() % 10;
    return '$whole,$tenths%';
  }

  /// Integer-floor daily allowance for Safe-to-Spend.
  ///
  /// Returns `0` when [remainingDays] <= 0 or [availableFunds] <= 0 (never
  /// divides by zero and never rounds up).
  static int calculateSafeToSpendDaily({
    required int availableFunds,
    required int remainingDays,
  }) {
    if (remainingDays <= 0 || availableFunds <= 0) {
      return 0;
    }
    return availableFunds ~/ remainingDays;
  }
}
