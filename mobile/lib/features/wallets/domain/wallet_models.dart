import 'package:flutter/foundation.dart';

import '../../../core/errors/negative_balance_consent.dart';
import '../../../core/utils/jakarta_date.dart';

/// Immutable domain representation of a wallet row with its local revision.
///
/// Balances are derived via financial queries and never stored redundantly.
@immutable
final class WalletRecord {
  const WalletRecord({
    required this.id,
    required this.userId,
    required this.name,
    required this.type,
    required this.initialBalance,
    required this.openedOn,
    required this.iconKey,
    required this.colorKey,
    required this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.version,
    required this.localRevision,
  });

  final String id;
  final String userId;
  final String name;
  final String type;
  final int initialBalance;
  final JakartaDate openedOn;
  final String iconKey;
  final String colorKey;
  final int? archivedAt;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  final int localRevision;

  bool get isArchived => archivedAt != null;
}

@immutable
final class CreateWalletCommand {
  const CreateWalletCommand({
    required this.operationId,
    this.walletId,
    required this.name,
    required this.type,
    this.initialBalance = 0,
    this.openedOn,
    required this.iconKey,
    required this.colorKey,
  });

  final String operationId;
  final String? walletId;
  final String name;
  final String type;
  final int initialBalance;
  final JakartaDate? openedOn;
  final String iconKey;
  final String colorKey;
}

@immutable
final class UpdateWalletCommand {
  const UpdateWalletCommand({
    required this.operationId,
    required this.walletId,
    required this.expectedLocalRevision,
    required this.name,
    required this.type,
    required this.initialBalance,
    required this.openedOn,
    required this.iconKey,
    required this.colorKey,
    this.initialBalanceChangeConfirmed = false,
    this.negativeBalanceConsent,
  });

  final String operationId;
  final String walletId;
  final int expectedLocalRevision;
  final String name;
  final String type;
  final int initialBalance;
  final JakartaDate openedOn;
  final String iconKey;
  final String colorKey;

  /// Must be `true` whenever [initialBalance] differs from the stored value.
  final bool initialBalanceChangeConfirmed;

  /// Must be `true` when lowering [initialBalance] produces a negative balance.
  final NegativeBalanceConsent? negativeBalanceConsent;
}

@immutable
final class ArchiveWalletCommand {
  const ArchiveWalletCommand({
    required this.operationId,
    required this.walletId,
    required this.expectedLocalRevision,
  });

  final String operationId;
  final String walletId;
  final int expectedLocalRevision;
}

@immutable
final class UnarchiveWalletCommand {
  const UnarchiveWalletCommand({
    required this.operationId,
    required this.walletId,
    required this.expectedLocalRevision,
  });

  final String operationId;
  final String walletId;
  final int expectedLocalRevision;
}
