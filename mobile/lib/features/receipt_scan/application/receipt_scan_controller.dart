import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_providers.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../../shared/widgets/quick_add.dart';
import '../../categories/domain/category_models.dart';
import '../../transactions/domain/transaction_models.dart';
import '../../wallets/domain/wallet_models.dart';
import '../data/receipt_ocr_channel.dart';
import '../domain/indonesian_receipt_parser.dart';
import '../domain/receipt_auto_categorizer.dart';
import '../domain/receipt_scan_models.dart';

enum ReceiptScanStatus { idle, scanning, ready, empty, error }

@immutable
final class ReceiptScanState {
  const ReceiptScanState({
    this.status = ReceiptScanStatus.idle,
    this.draft,
    this.errorMessage,
    this.showRawText = false,
  });

  final ReceiptScanStatus status;
  final ReceiptParsedDraft? draft;
  final String? errorMessage;
  final bool showRawText;

  ReceiptScanState copyWith({
    ReceiptScanStatus? status,
    ReceiptParsedDraft? draft,
    bool clearDraft = false,
    String? errorMessage,
    bool clearError = false,
    bool? showRawText,
  }) => ReceiptScanState(
    status: status ?? this.status,
    draft: clearDraft ? null : (draft ?? this.draft),
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    showRawText: showRawText ?? this.showRawText,
  );
}

/// Holds an incoming Android ACTION_SEND OCR result scoped strictly to the
/// active owner identity; automatically cleared whenever the owner changes or
/// signs out so no cross-owner leakage can occur.
final pendingSharedReceiptProvider =
    NotifierProvider<PendingSharedReceiptNotifier, ReceiptOcrResult?>(
      PendingSharedReceiptNotifier.new,
    );

class PendingSharedReceiptNotifier extends Notifier<ReceiptOcrResult?> {
  @override
  ReceiptOcrResult? build() {
    ref.watch(activeOwnerIdentityProvider);
    return null;
  }

  void setPending(ReceiptOcrResult result) {
    state = result;
  }

  ReceiptOcrResult? takePending() {
    final current = state;
    state = null;
    return current;
  }

  void clear() {
    state = null;
  }
}

final receiptScanControllerProvider =
    NotifierProvider.autoDispose<ReceiptScanController, ReceiptScanState>(
      ReceiptScanController.new,
    );

class ReceiptScanController extends Notifier<ReceiptScanState> {
  static const _parser = IndonesianReceiptParser();
  static const _categorizer = ReceiptAutoCategorizer();

  List<CategoryRecord> _lastCategories = const [];
  List<TransactionRecord> _lastTransactions = const [];

  @override
  ReceiptScanState build() => const ReceiptScanState();

  Future<bool> scanFromCamera() =>
      _runCapture(() => ref.read(receiptOcrGatewayProvider).captureCamera());

  Future<bool> scanFromGallery() =>
      _runCapture(() => ref.read(receiptOcrGatewayProvider).pickGallery());

  Future<void> processOcrResult(ReceiptOcrResult ocr) async {
    if (ocr.isEmpty) {
      state = const ReceiptScanState(
        status: ReceiptScanStatus.empty,
        errorMessage: 'Tidak ada teks yang terbaca dari gambar. Pastikan bukti bayar jelas, terang, dan tidak buram.',
      );
      return;
    }

    state = state.copyWith(
      status: ReceiptScanStatus.scanning,
      clearError: true,
    );

    final today = ref.read(cashFlowClockProvider).todayJakarta();
    final baseDraft = _parser.parse(ocr: ocr, todayJakarta: today);

    final categories = await _loadActiveCategories();
    final wallets = await _loadActiveWallets();
    final recentTransactions = await _loadRecentTransactions();
    if (!ref.mounted) return;

    _lastCategories = categories;
    _lastTransactions = recentTransactions;

    final enriched = _categorizer.enrich(
      parsed: baseDraft,
      activeCategories: categories,
      activeWallets: wallets,
      recentTransactions: recentTransactions,
    );

    state = ReceiptScanState(
      status: ReceiptScanStatus.ready,
      draft: enriched,
      showRawText: false,
    );
  }

  void overrideKind(ReceiptDetectedKind newKind) {
    final current = state.draft;
    if (current == null || current.kind == newKind) return;

    if (newKind == ReceiptDetectedKind.transfer) {
      state = state.copyWith(
        draft: current.copyWith(kind: newKind, clearCategoryMatch: true),
      );
      return;
    }

    final rematched = _categorizer.suggestCategory(
      kind: newKind.wireValue,
      merchantOrTitle: current.merchantOrTitle,
      rawText: current.rawText,
      activeCategories: _lastCategories,
      recentTransactions: _lastTransactions,
    );

    state = state.copyWith(
      draft: current.copyWith(
        kind: newKind,
        categoryMatch: rematched,
        clearCategoryMatch: rematched == null,
      ),
    );
  }

  void toggleRawText() {
    state = state.copyWith(showRawText: !state.showRawText);
  }

  void reset() {
    state = const ReceiptScanState();
  }

  TransactionPrefillDraft? buildTransactionPrefill(QuickAddOrigin? origin) {
    final draft = state.draft;
    if (draft == null || draft.kind == ReceiptDetectedKind.transfer) {
      return null;
    }
    return TransactionPrefillDraft(
      kind: draft.kind.wireValue,
      amount: draft.amount,
      walletId: draft.suggestedWalletId,
      categoryId: draft.categoryMatch?.categoryId,
      occurredOn: draft.occurredOn,
      hour: draft.hour,
      minute: draft.minute,
      note: draft.suggestedNote,
      origin: origin,
    );
  }

  TransferPrefillDraft? buildTransferPrefill(QuickAddOrigin? origin) {
    final draft = state.draft;
    if (draft == null || draft.kind != ReceiptDetectedKind.transfer) {
      return null;
    }
    return TransferPrefillDraft(
      amount: draft.amount,
      fee: draft.fee,
      sourceWalletId: draft.suggestedWalletId,
      destinationWalletId: draft.suggestedDestinationWalletId,
      occurredOn: draft.occurredOn,
      hour: draft.hour,
      minute: draft.minute,
      note: draft.suggestedNote,
      origin: origin,
    );
  }

  /// Runs a capture gateway call and returns `true` when the user cancelled
  /// cleanly without producing an OCR result or error.
  Future<bool> _runCapture(Future<ReceiptOcrResult?> Function() capture) async {
    if (state.status == ReceiptScanStatus.scanning) return false;
    state = state.copyWith(
      status: ReceiptScanStatus.scanning,
      clearError: true,
    );
    try {
      final ocr = await capture();
      if (!ref.mounted) return false;
      if (ocr == null) {
        // User cancelled camera/gallery cleanly.
        state = state.draft != null
            ? state.copyWith(status: ReceiptScanStatus.ready)
            : const ReceiptScanState();
        return true;
      }
      await processOcrResult(ocr);
      return false;
    } on ReceiptOcrException catch (e) {
      if (!ref.mounted) return false;
      state = ReceiptScanState(
        status: ReceiptScanStatus.error,
        errorMessage: e.message,
      );
      return false;
    } catch (_) {
      if (!ref.mounted) return false;
      state = const ReceiptScanState(
        status: ReceiptScanStatus.error,
        errorMessage: 'Gagal memindai bukti bayar. Coba ambil ulang gambar.',
      );
      return false;
    }
  }

  Future<List<CategoryRecord>> _loadActiveCategories() async {
    try {
      final db = ref.read(ownerDatabaseProvider);
      if (db == null) return const [];
      return await ref
          .read(categoryRepositoryProvider)
          .watchCategories(includeArchived: false)
          .first;
    } catch (_) {
      return const [];
    }
  }

  Future<List<WalletRecord>> _loadActiveWallets() async {
    try {
      final db = ref.read(ownerDatabaseProvider);
      if (db == null) return const [];
      return await ref
          .read(walletRepositoryProvider)
          .watchWallets(includeArchived: false)
          .first;
    } catch (_) {
      return const [];
    }
  }

  Future<List<TransactionRecord>> _loadRecentTransactions() async {
    try {
      final db = ref.read(ownerDatabaseProvider);
      if (db == null) return const [];
      final all = await ref
          .read(transactionRepositoryProvider)
          .watchTransactions()
          .first;
      // Keep the most recent 150 owner transactions for fast local habit match.
      return all.length > 150 ? all.sublist(0, 150) : all;
    } catch (_) {
      return const [];
    }
  }
}
