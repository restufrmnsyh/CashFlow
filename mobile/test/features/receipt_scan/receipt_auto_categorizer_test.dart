import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/receipt_scan/domain/indonesian_receipt_parser.dart';
import 'package:cashflow/features/receipt_scan/domain/receipt_auto_categorizer.dart';
import 'package:cashflow/features/receipt_scan/domain/receipt_scan_models.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = IndonesianReceiptParser();
  const categorizer = ReceiptAutoCategorizer();
  final today = JakartaDate(2026, 12, 29);

  CategoryRecord makeCategory({
    required String id,
    required String name,
    required String kind,
    String iconKey = 'expense',
    int? archivedAt,
  }) => CategoryRecord(
    id: id,
    userId: '00000000-0000-4000-8000-000000000001',
    name: name,
    kind: kind,
    iconKey: iconKey,
    colorKey: 'indigo',
    systemKey: null,
    archivedAt: archivedAt,
    createdAt: 1,
    updatedAt: 1,
    deletedAt: null,
    version: 1,
    localRevision: 1,
  );

  WalletRecord makeWallet({
    required String id,
    required String name,
    String type = WalletTypeValues.bank,
  }) => WalletRecord(
    id: id,
    userId: '00000000-0000-4000-8000-000000000001',
    name: name,
    type: type,
    initialBalance: 1000000,
    openedOn: today,
    iconKey: 'bank',
    colorKey: 'indigo',
    archivedAt: null,
    createdAt: 1,
    updatedAt: 1,
    deletedAt: null,
    version: 1,
    localRevision: 1,
  );

  TransactionRecord makeTx({
    required String id,
    required String categoryId,
    required String note,
    String kind = TransactionKindValues.expense,
  }) => TransactionRecord(
    id: id,
    userId: '00000000-0000-4000-8000-000000000001',
    kind: kind,
    amount: 25000,
    walletId: 'w1',
    categoryId: categoryId,
    occurredAt: 1700000000000,
    occurredOn: today,
    note: note,
    negativeBalanceConfirmed: false,
    createdAt: 1,
    updatedAt: 1,
    deletedAt: null,
    version: 1,
    localRevision: 1,
  );

  group('ReceiptAutoCategorizer', () {
    test(
      'prioritizes owner transaction history over generic keyword bucket',
      () {
        final categories = [
          makeCategory(
            id: 'cat-food',
            name: 'Makan & Minum',
            kind: CategoryKindValues.expense,
            iconKey: 'food',
          ),
          makeCategory(
            id: 'cat-coffee',
            name: 'Ngopi',
            kind: CategoryKindValues.expense,
            iconKey: 'food',
          ),
        ];
        final history = [
          makeTx(
            id: 'tx-1',
            categoryId: 'cat-coffee',
            note: 'Kopi Kenangan · GoPay',
          ),
        ];
        final base = parser.parse(
          ocr: const ReceiptOcrResult(
            rawText: 'Merchant: Kopi Kenangan\nTotal Bayar Rp32.000',
            lines: ['Merchant: Kopi Kenangan', 'Total Bayar Rp32.000'],
            source: ReceiptScanSource.gallery,
          ),
          todayJakarta: today,
        );

        final enriched = categorizer.enrich(
          parsed: base,
          activeCategories: categories,
          activeWallets: const [],
          recentTransactions: history,
        );

        expect(enriched.categoryMatch?.categoryId, 'cat-coffee');
        expect(enriched.categoryMatch?.categoryName, 'Ngopi');
        expect(enriched.categoryMatch?.fromUserHistory, isTrue);
      },
    );

    test('matches Indonesian everyday merchants to active categories and ignores archived ones', () {
      final categories = [
        makeCategory(
          id: 'cat-archived-shop',
          name: 'Belanja Lama',
          kind: CategoryKindValues.expense,
          iconKey: 'shopping',
          archivedAt: 1700000000000,
        ),
        makeCategory(
          id: 'cat-shop',
          name: 'Belanja',
          kind: CategoryKindValues.expense,
          iconKey: 'shopping',
        ),
        makeCategory(
          id: 'cat-trans',
          name: 'Transportasi',
          kind: CategoryKindValues.expense,
          iconKey: 'transport',
        ),
      ];

      final shopDraft = categorizer.enrich(
        parsed: parser.parse(
          ocr: const ReceiptOcrResult(
            rawText: 'ALFAMART MENTENG\nTotal Rp42.500',
            lines: ['ALFAMART MENTENG', 'Total Rp42.500'],
            source: ReceiptScanSource.camera,
          ),
          todayJakarta: today,
        ),
        activeCategories: categories,
        activeWallets: const [],
        recentTransactions: [
          makeTx(
            id: 'tx-old',
            categoryId: 'cat-archived-shop',
            note: 'Alfamart Menteng',
          ),
        ],
      );
      expect(shopDraft.categoryMatch?.categoryId, 'cat-shop');
      expect(shopDraft.categoryMatch?.fromUserHistory, isFalse);

      final fuelDraft = categorizer.enrich(
        parsed: parser.parse(
          ocr: const ReceiptOcrResult(
            rawText: 'SPBU PERTAMINA\nPertamax\nTotal Rp100.000',
            lines: ['SPBU PERTAMINA', 'Pertamax', 'Total Rp100.000'],
            source: ReceiptScanSource.camera,
          ),
          todayJakarta: today,
        ),
        activeCategories: categories,
        activeWallets: const [],
        recentTransactions: const [],
      );
      expect(fuelDraft.categoryMatch?.categoryId, 'cat-trans');
    });

    test(
      'matches source and destination active wallets on transfer receipt',
      () {
        final wallets = [
          makeWallet(id: 'w-bca', name: 'BCA'),
          makeWallet(
            id: 'w-dana',
            name: 'DANA',
            type: WalletTypeValues.ewallet,
          ),
        ];
        final base = parser.parse(
          ocr: const ReceiptOcrResult(
            rawText: 'Transfer Berhasil\nSumber Dana: BCA\nPenerima: DANA\nNominal Transfer Rp250.000\nBiaya Admin Rp2.500',
            lines: [
              'Transfer Berhasil',
              'Sumber Dana: BCA',
              'Penerima: DANA',
              'Nominal Transfer Rp250.000',
              'Biaya Admin Rp2.500',
            ],
            source: ReceiptScanSource.sharedImage,
          ),
          todayJakarta: today,
        );

        final enriched = categorizer.enrich(
          parsed: base,
          activeCategories: const [],
          activeWallets: wallets,
          recentTransactions: const [],
        );

        expect(enriched.kind, ReceiptDetectedKind.transfer);
        expect(enriched.suggestedWalletId, 'w-bca');
        expect(enriched.suggestedDestinationWalletId, 'w-dana');
        expect(enriched.categoryMatch, isNull);
      },
    );
  });
}
