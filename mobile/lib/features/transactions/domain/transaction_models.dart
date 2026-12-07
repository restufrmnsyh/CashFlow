import 'package:flutter/foundation.dart';

import '../../../core/errors/negative_balance_consent.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/utils/jakarta_date.dart';

/// Immutable domain representation of an income or expense transaction row
/// with its current local revision metadata.
@immutable
final class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.userId,
    required this.walletId,
    required this.categoryId,
    required this.kind,
    required this.amount,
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
  final String walletId;
  final String categoryId;
  final String kind;
  final int amount;
  final int occurredAt;
  final JakartaDate occurredOn;
  final String note;
  final bool negativeBalanceConfirmed;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  final int localRevision;

  bool get isIncome => kind == TransactionKindValues.income;
  bool get isExpense => kind == TransactionKindValues.expense;
  bool get isDeleted => deletedAt != null;
}

@immutable
final class CreateTransactionCommand {
  const CreateTransactionCommand({
    required this.operationId,
    this.transactionId,
    required this.walletId,
    required this.categoryId,
    required this.kind,
    required this.amount,
    required this.occurredAt,
    this.occurredOn,
    this.note = '',
    this.negativeBalanceConsent,
  });

  final String operationId;
  final String? transactionId;
  final String walletId;
  final String categoryId;
  final String kind;
  final int amount;
  final int occurredAt;

  /// Optional explicit Jakarta accounting date; when supplied, must exactly
  /// equal `JakartaDate.fromUtcEpochMs(occurredAt)`.
  final JakartaDate? occurredOn;
  final String note;
  final NegativeBalanceConsent? negativeBalanceConsent;
}

@immutable
final class UpdateTransactionCommand {
  const UpdateTransactionCommand({
    required this.operationId,
    required this.transactionId,
    required this.expectedLocalRevision,
    required this.walletId,
    required this.categoryId,
    required this.kind,
    required this.amount,
    required this.occurredAt,
    this.occurredOn,
    this.note = '',
    this.negativeBalanceConsent,
  });

  final String operationId;
  final String transactionId;
  final int expectedLocalRevision;
  final String walletId;
  final String categoryId;
  final String kind;
  final int amount;
  final int occurredAt;
  final JakartaDate? occurredOn;
  final String note;
  final NegativeBalanceConsent? negativeBalanceConsent;
}

@immutable
final class DeleteTransactionCommand {
  const DeleteTransactionCommand({
    required this.operationId,
    required this.transactionId,
    required this.expectedLocalRevision,
    this.negativeBalanceConsent,
  });

  final String operationId;
  final String transactionId;
  final int expectedLocalRevision;
  final NegativeBalanceConsent? negativeBalanceConsent;
}
