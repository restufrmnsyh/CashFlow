import 'package:flutter/foundation.dart';

import '../../../core/utils/jakarta_date.dart';

/// Effective evaluation state of Safe-to-Spend.
enum SafeToSpendStatus {
  /// No active configuration exists, or zero eligible active wallets remain.
  unconfigured,

  /// `nextIncomeOn <= todayJakarta` (`remainingDays <= 0`); never divides by 0.
  expiredDate,

  /// `availableFunds < 0`; allowance is Rp0 while deficit stays visible.
  deficit,

  /// Valid positive planning window with non-negative available funds.
  ok,
}

/// Immutable domain representation of an owner's single stable Safe-to-Spend
/// root configuration and its sorted selected wallet membership IDs.
@immutable
final class SafeToSpendConfigRecord {
  const SafeToSpendConfigRecord({
    required this.id,
    required this.userId,
    required this.selectionMode,
    required this.selectedWalletIds,
    required this.plannedObligations,
    required this.emergencyReserve,
    required this.nextIncomeOn,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.version,
    required this.localRevision,
  });

  final String id;
  final String userId;
  final String selectionMode;
  final List<String> selectedWalletIds;
  final int plannedObligations;
  final int emergencyReserve;
  final JakartaDate nextIncomeOn;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  final int localRevision;

  bool get isDeleted => deletedAt != null;
}

/// Pure read-only calculation result for Safe-to-Spend.
///
/// Computing this value never writes to the ledger or `sync_outbox`.
@immutable
final class SafeToSpendCalculation {
  const SafeToSpendCalculation({
    required this.status,
    required this.config,
    required this.today,
    required this.eligibleWalletIds,
    required this.excludedArchivedWalletIds,
    required this.eligibleBalance,
    required this.plannedObligations,
    required this.emergencyReserve,
    required this.availableFunds,
    required this.remainingDays,
    required this.dailyAllowance,
    required this.remainder,
  });

  final SafeToSpendStatus status;
  final SafeToSpendConfigRecord? config;
  final JakartaDate today;
  final List<String> eligibleWalletIds;
  final List<String> excludedArchivedWalletIds;
  final int eligibleBalance;
  final int plannedObligations;
  final int emergencyReserve;
  final int availableFunds;
  final int remainingDays;
  final int dailyAllowance;
  final int remainder;

  bool get hasArchivedSelectionWarning => excludedArchivedWalletIds.isNotEmpty;
  bool get hasDeficit => status == SafeToSpendStatus.deficit;
}

@immutable
final class SaveSafeToSpendConfigCommand {
  const SaveSafeToSpendConfigCommand({
    required this.operationId,
    this.configId,
    this.expectedLocalRevision,
    required this.selectionMode,
    this.selectedWalletIds = const [],
    this.plannedObligations = 0,
    this.emergencyReserve = 0,
    required this.nextIncomeOn,
  });

  final String operationId;
  final String? configId;
  final int? expectedLocalRevision;
  final String selectionMode;
  final List<String> selectedWalletIds;
  final int plannedObligations;
  final int emergencyReserve;
  final JakartaDate nextIncomeOn;
}

@immutable
final class ResetSafeToSpendConfigCommand {
  const ResetSafeToSpendConfigCommand({
    required this.operationId,
    required this.expectedLocalRevision,
  });

  final String operationId;
  final int expectedLocalRevision;
}
