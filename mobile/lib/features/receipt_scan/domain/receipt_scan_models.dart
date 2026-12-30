import 'package:flutter/foundation.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../shared/widgets/quick_add.dart';

enum ReceiptScanSource {
  camera('Kamera'),
  gallery('Galeri'),
  sharedImage('Bagikan ke CashFlow');

  const ReceiptScanSource(this.label);
  final String label;
}

enum ReceiptDetectedKind {
  expense(TransactionKindValues.expense, 'Pengeluaran'),
  income(TransactionKindValues.income, 'Pemasukan'),
  transfer('transfer', 'Transfer');

  const ReceiptDetectedKind(this.wireValue, this.label);
  final String wireValue;
  final String label;
}

enum ReceiptConfidence {
  high('Tinggi'),
  medium('Sedang'),
  low('Perlu dicek');

  const ReceiptConfidence(this.label);
  final String label;
}

@immutable
final class ReceiptOcrResult {
  const ReceiptOcrResult({
    required this.rawText,
    required this.lines,
    required this.source,
  });

  final String rawText;
  final List<String> lines;
  final ReceiptScanSource source;

  bool get isEmpty => rawText.trim().isEmpty;
}

@immutable
final class ReceiptCategoryMatch {
  const ReceiptCategoryMatch({
    required this.categoryId,
    required this.categoryName,
    required this.reason,
    required this.fromUserHistory,
  });

  final String categoryId;
  final String categoryName;
  final String reason;
  final bool fromUserHistory;
}

@immutable
final class ReceiptParsedDraft {
  const ReceiptParsedDraft({
    required this.kind,
    required this.amount,
    required this.fee,
    required this.occurredOn,
    required this.hour,
    required this.minute,
    required this.merchantOrTitle,
    required this.suggestedNote,
    required this.categoryMatch,
    required this.suggestedWalletId,
    required this.suggestedWalletName,
    required this.suggestedDestinationWalletId,
    required this.suggestedDestinationWalletName,
    required this.detectedPaymentMethod,
    required this.confidence,
    required this.warnings,
    required this.rawText,
    required this.source,
  });

  final ReceiptDetectedKind kind;
  final int? amount;
  final int? fee;
  final JakartaDate? occurredOn;
  final int? hour;
  final int? minute;
  final String? merchantOrTitle;
  final String suggestedNote;
  final ReceiptCategoryMatch? categoryMatch;
  final String? suggestedWalletId;
  final String? suggestedWalletName;
  final String? suggestedDestinationWalletId;
  final String? suggestedDestinationWalletName;
  final String? detectedPaymentMethod;
  final ReceiptConfidence confidence;
  final List<String> warnings;
  final String rawText;
  final ReceiptScanSource source;

  ReceiptParsedDraft copyWith({
    ReceiptDetectedKind? kind,
    ReceiptCategoryMatch? categoryMatch,
    bool clearCategoryMatch = false,
  }) => ReceiptParsedDraft(
    kind: kind ?? this.kind,
    amount: amount,
    fee: fee,
    occurredOn: occurredOn,
    hour: hour,
    minute: minute,
    merchantOrTitle: merchantOrTitle,
    suggestedNote: suggestedNote,
    categoryMatch: clearCategoryMatch
        ? null
        : (categoryMatch ?? this.categoryMatch),
    suggestedWalletId: suggestedWalletId,
    suggestedWalletName: suggestedWalletName,
    suggestedDestinationWalletId: suggestedDestinationWalletId,
    suggestedDestinationWalletName: suggestedDestinationWalletName,
    detectedPaymentMethod: detectedPaymentMethod,
    confidence: confidence,
    warnings: warnings,
    rawText: rawText,
    source: source,
  );
}

@immutable
final class TransactionPrefillDraft {
  const TransactionPrefillDraft({
    required this.kind,
    this.amount,
    this.walletId,
    this.categoryId,
    this.occurredOn,
    this.hour,
    this.minute,
    this.note,
    this.origin,
  });

  final String kind;
  final int? amount;
  final String? walletId;
  final String? categoryId;
  final JakartaDate? occurredOn;
  final int? hour;
  final int? minute;
  final String? note;
  final QuickAddOrigin? origin;
}

@immutable
final class TransferPrefillDraft {
  const TransferPrefillDraft({
    this.amount,
    this.fee,
    this.sourceWalletId,
    this.destinationWalletId,
    this.occurredOn,
    this.hour,
    this.minute,
    this.note,
    this.origin,
  });

  final int? amount;
  final int? fee;
  final String? sourceWalletId;
  final String? destinationWalletId;
  final JakartaDate? occurredOn;
  final int? hour;
  final int? minute;
  final String? note;
  final QuickAddOrigin? origin;
}
