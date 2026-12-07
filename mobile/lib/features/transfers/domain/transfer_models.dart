import 'package:flutter/foundation.dart';

import '../../../core/errors/negative_balance_consent.dart';
import '../../../core/utils/jakarta_date.dart';

/// Immutable domain representation of a single canonical transfer record
/// (owning both principal and optional fee) with its current local revision.
@immutable
final class TransferRecord {
  const TransferRecord({
    required this.id,
    required this.userId,
    required this.sourceWalletId,
    required this.destinationWalletId,
    required this.amount,
    required this.feeAmount,
    required this.feeCategoryId,
    required this.occurredAt,
    required this.occurredOn,
    required this.note,
    required this.negativeBalanceConfirmed,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.version,
    required this.localRevision,
  });

  final String id;
  final String userId;
  final String sourceWalletId;
  final String destinationWalletId;
  final int amount;
  final int feeAmount;
  final String? feeCategoryId;
  final int occurredAt;
  final JakartaDate occurredOn;
  final String note;
  final bool negativeBalanceConfirmed;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  final int localRevision;

  bool get hasFee => feeAmount > 0;
  bool get isDeleted => deletedAt != null;
}

@immutable
final class CreateTransferCommand {
  const CreateTransferCommand({
    required this.operationId,
    this.transferId,
    required this.sourceWalletId,
    required this.destinationWalletId,
    required this.amount,
    this.feeAmount = 0,
    this.feeCategoryProvisionOperationId,
    this.feeCategoryId,
    required this.occurredAt,
    this.occurredOn,
    this.note = '',
    this.negativeBalanceConsent,
  });

  final String operationId;
  final String? transferId;
  final String sourceWalletId;
  final String destinationWalletId;
  final int amount;
  final int feeAmount;

  /// Optional stable operation UUID used if the reserved `transfer_fee` system
  /// category needs to be provisioned atomically inside the same transaction.
  final String? feeCategoryProvisionOperationId;

  /// Optional explicit fee category ID; if supplied when `feeAmount > 0`, must
  /// match the owner's reserved `transfer_fee` system category.
  final String? feeCategoryId;
  final int occurredAt;
  final JakartaDate? occurredOn;
  final String note;
  final NegativeBalanceConsent? negativeBalanceConsent;
}

/// Internal/replication tombstone command for reversing a canonical transfer
/// (principal + fee together). Not exposed as an MVP product UI route.
@immutable
final class TombstoneTransferCommand {
  const TombstoneTransferCommand({
    required this.operationId,
    required this.transferId,
    required this.expectedLocalRevision,
    this.negativeBalanceConsent,
  });

  final String operationId;
  final String transferId;
  final int expectedLocalRevision;
  final NegativeBalanceConsent? negativeBalanceConsent;
}
