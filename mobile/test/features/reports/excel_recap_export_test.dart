import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/core/utils/jakarta_date_format.dart';
import 'package:cashflow/features/categories/domain/category_models.dart';
import 'package:cashflow/features/reports/application/excel_export_service.dart';
import 'package:cashflow/features/reports/data/file_export_channel.dart';
import 'package:cashflow/features/reports/domain/excel_recap_aggregator.dart';
import 'package:cashflow/features/reports/domain/excel_recap_workbook_builder.dart';
import 'package:cashflow/features/reports/presentation/excel_export_sheet.dart';
import 'package:cashflow/features/transactions/domain/transaction_models.dart';
import 'package:cashflow/features/transfers/domain/transfer_models.dart';
import 'package:cashflow/features/wallets/application/wallet_controllers.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/feedback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Minimal reader to verify PKZIP local headers & raw-Deflate payloads produced
/// by [XlsxZipWriter].
Map<String, String> unzipUtf8Entries(Uint8List zipBytes) {
  final bd = ByteData.sublistView(zipBytes);
  final result = <String, String>{};
  var offset = 0;
  while (offset + 4 <= zipBytes.length) {
    final sig = bd.getUint32(offset, Endian.little);
    if (sig != 0x04034b50) break;
    final compSize = bd.getUint32(offset + 18, Endian.little);
    final nameLen = bd.getUint16(offset + 26, Endian.little);
    final extraLen = bd.getUint16(offset + 28, Endian.little);
    final nameStart = offset + 30;
    final name = utf8.decode(zipBytes.sublist(nameStart, nameStart + nameLen));
    final dataStart = nameStart + nameLen + extraLen;
    final compressed = zipBytes.sublist(dataStart, dataStart + compSize);
    final inflated = ZLibCodec(raw: true).decode(compressed);
    result[name] = utf8.decode(inflated);
    offset = dataStart + compSize;
  }
  return result;
}

final class _FakeFileExportGateway implements FileExportGateway {
  _FakeFileExportGateway();

  String? savedFileName;
  Uint8List? savedBytes;
  String? sharedFileName;

  @override
  Future<FileExportOutcome> saveXlsx({
    required String fileName,
    required Uint8List bytes,
  }) async {
    savedFileName = fileName;
    savedBytes = bytes;
    return FileExportOutcome.saved;
  }

  @override
  Future<FileExportOutcome> shareXlsx({
    required String fileName,
    required Uint8List bytes,
  }) async {
    sharedFileName = fileName;
    return FileExportOutcome.shared;
  }
}

void main() {
  final dec29 = JakartaDate(2026, 12, 29);
  final nov15 = JakartaDate(2026, 11, 15);
  final decPeriod = MonthPeriod(2026, 12);
  final novPeriod = MonthPeriod(2026, 11);

  final sampleWallets = [
    WalletWithBalance(
      wallet: WalletRecord(
        id: 'w-bca',
        userId: 'u1',
        name: 'BCA',
        type: WalletTypeValues.bank,
        initialBalance: 1000000,
        openedOn: nov15,
        iconKey: 'bank',
        colorKey: 'indigo',
        archivedAt: null,
        createdAt: 1,
        updatedAt: 1,
        deletedAt: null,
        version: 1,
        localRevision: 1,
      ),
      balance: 2450000,
    ),
    WalletWithBalance(
      wallet: WalletRecord(
        id: 'w-old',
        userId: 'u1',
        name: 'Dompet Lama',
        type: WalletTypeValues.cash,
        initialBalance: 500000,
        openedOn: nov15,
        iconKey: 'cash',
        colorKey: 'green',
        archivedAt: 1700000000000,
        createdAt: 1,
        updatedAt: 1,
        deletedAt: null,
        version: 1,
        localRevision: 1,
      ),
      balance: 500000,
    ),
  ];

  final sampleCategories = [
    CategoryRecord(
      id: 'c-salary',
      userId: 'u1',
      name: 'Gaji',
      kind: CategoryKindValues.income,
      iconKey: 'briefcase',
      colorKey: 'green',
      systemKey: null,
      archivedAt: null,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 1,
      localRevision: 1,
    ),
    CategoryRecord(
      id: 'c-food',
      userId: 'u1',
      name: 'Makan & Minum',
      kind: CategoryKindValues.expense,
      iconKey: 'food',
      colorKey: 'red',
      systemKey: null,
      archivedAt: null,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 1,
      localRevision: 1,
    ),
  ];

  final sampleTransactions = [
    TransactionRecord(
      id: 't-inc',
      userId: 'u1',
      kind: TransactionKindValues.income,
      amount: 6500000,
      walletId: 'w-bca',
      categoryId: 'c-salary',
      occurredAt: jakartaDateTimeToUtcEpochMs(dec29, hour: 9, minute: 0),
      occurredOn: dec29,
      note: 'Gaji Desember',
      negativeBalanceConfirmed: false,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 1,
      localRevision: 1,
    ),
    TransactionRecord(
      id: 't-exp',
      userId: 'u1',
      kind: TransactionKindValues.expense,
      amount: 35000,
      walletId: 'w-bca',
      categoryId: 'c-food',
      occurredAt: jakartaDateTimeToUtcEpochMs(dec29, hour: 12, minute: 30),
      occurredOn: dec29,
      note: '=SUM(A1:A5) & <Kopi>',
      negativeBalanceConfirmed: false,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 1,
      localRevision: 1,
    ),
    TransactionRecord(
      id: 't-nov',
      userId: 'u1',
      kind: TransactionKindValues.expense,
      amount: 100000,
      walletId: 'w-bca',
      categoryId: 'c-food',
      occurredAt: jakartaDateTimeToUtcEpochMs(nov15, hour: 18, minute: 0),
      occurredOn: nov15,
      note: 'Makan November',
      negativeBalanceConfirmed: false,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 1,
      localRevision: 1,
    ),
  ];

  final sampleTransfers = [
    TransferRecord(
      id: 'tr-1',
      userId: 'u1',
      sourceWalletId: 'w-bca',
      destinationWalletId: 'w-old',
      amount: 200000,
      feeAmount: 2500,
      feeCategoryId: 'c-fee',
      occurredAt: jakartaDateTimeToUtcEpochMs(dec29, hour: 15, minute: 10),
      occurredOn: dec29,
      note: 'Pindah dana',
      negativeBalanceConfirmed: false,
      createdAt: 1,
      updatedAt: 1,
      deletedAt: null,
      version: 1,
      localRevision: 1,
    ),
  ];

  group('ExcelRecapAggregator & ExcelRecapWorkbookBuilder', () {
    test('computes canonical integer IDR totals and builds valid two-sheet .xlsx ZIP', () {
      const aggregator = ExcelRecapAggregator();
      const builder = ExcelRecapWorkbookBuilder();

      final report = aggregator.build(
        scope: ExcelRecapScope.month(decPeriod),
        exportedAtEpochMs: jakartaDateTimeToUtcEpochMs(
          dec29,
          hour: 16,
          minute: 0,
        ),
        transactions: sampleTransactions,
        transfers: sampleTransfers,
        allWallets: sampleWallets,
        allCategories: sampleCategories,
      );

      expect(report.fileName, 'CashFlow-Rekap-2026-12.xlsx');
      expect(report.totalIncome, 6500000);
      // 35.000 expense + 2.500 transfer fee ONLY (200.000 principal excluded; Nov excluded)
      expect(report.totalExpense, 37500);
      expect(report.netCashFlow, 6462500);
      expect(report.totalTransferPrincipal, 200000);
      expect(report.totalTransferFee, 2500);
      expect(report.transactionCount, 2);
      expect(report.transferCount, 1);
      // Includes archived wallet balance per BUSINESS_RULES.md
      expect(report.totalWalletBalance, 2950000);

      final xlsxBytes = builder.buildXlsxBytes(report);
      expect(xlsxBytes.length, greaterThan(1000));
      expect(xlsxBytes[0], 0x50); // 'P'
      expect(xlsxBytes[1], 0x4B); // 'K'

      final entries = unzipUtf8Entries(xlsxBytes);
      expect(
        entries.keys,
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'xl/workbook.xml',
          'xl/_rels/workbook.xml.rels',
          'xl/styles.xml',
          'xl/worksheets/sheet1.xml',
          'xl/worksheets/sheet2.xml',
        ]),
      );

      final summaryXml = entries['xl/worksheets/sheet1.xml']!;
      final historyXml = entries['xl/worksheets/sheet2.xml']!;

      expect(summaryXml, contains('<v>6500000</v>'));
      expect(summaryXml, contains('<v>37500</v>'));
      expect(summaryXml, contains('<v>2950000</v>'));
      expect(summaryXml, contains('Biaya admin transfer'));
      expect(summaryXml, contains('Diarsipkan'));

      // Formula-like note safely escaped inside inlineStr (never <f>)
      expect(historyXml, contains('=SUM(A1:A5) &amp; &lt;Kopi&gt;'));
      expect(historyXml, isNot(contains('<f>')));
      expect(historyXml, contains('<v>200000</v>'));
      expect(historyXml, contains('<v>2500</v>'));
    });
  });

  group('showExcelExportSheet widget', () {
    testWidgets(
      'renders in dark mode at 200% text scale and exports .xlsx bytes via gateway',
      (tester) async {
        final fakeGateway = _FakeFileExportGateway();
        final dataset = ExcelExportDataset(
          today: dec29,
          exportedAtEpochMs: jakartaDateTimeToUtcEpochMs(
            dec29,
            hour: 16,
            minute: 0,
          ),
          availablePeriods: [decPeriod, novPeriod],
          transactions: sampleTransactions,
          transfers: sampleTransfers,
          allWallets: sampleWallets,
          allCategories: sampleCategories,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fileExportGatewayProvider.overrideWithValue(fakeGateway),
              excelExportDatasetProvider.overrideWith((ref) async => dataset),
            ],
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                textScaler: TextScaler.linear(2.0),
              ),
              child: MaterialApp(
                theme: CashFlowTheme.light,
                darkTheme: CashFlowTheme.dark,
                themeMode: ThemeMode.dark,
                home: CashFlowFeedbackHost(
                  owner: null,
                  child: Scaffold(
                    body: Consumer(
                      builder: (context, ref, _) => Center(
                        child: ElevatedButton(
                          onPressed: () => showExcelExportSheet(context, ref),
                          child: const Text('Buka Ekspor'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Ekspor'));
        await tester.pumpAndSettle();

        expect(find.text('Rekap Excel (.xlsx)'), findsOneWidget);
        expect(find.text('Simpan file Excel (.xlsx)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Simpan file Excel (.xlsx)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Simpan file Excel (.xlsx)'));
        await tester.pumpAndSettle();

        expect(fakeGateway.savedFileName, 'CashFlow-Rekap-2026-12.xlsx');
        expect(fakeGateway.savedBytes, isNotNull);
        expect(unzipUtf8Entries(fakeGateway.savedBytes!).length, 7);
      },
    );

    test('excelExportDatasetProvider resolves immediately from live Drift DB without pre-watched stream providers', () async {
      final owner = OwnerIdentity.parse('11111111-1111-4111-8111-111111111111');
      final container = ProviderContainer(
        overrides: [
          activeOwnerIdentityProvider.overrideWithValue(owner),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
        ],
      );
      addTearDown(() async {
        final db = container.read(ownerDatabaseProvider);
        container.dispose();
        if (db != null) await db.close();
      });

      await container
          .read(walletRepositoryProvider)
          .createWallet(
            const CreateWalletCommand(
              walletId: '20000000-0000-4000-8000-000000000001',
              operationId: '30000000-0000-4000-8000-000000000001',
              name: 'Tunai',
              type: WalletTypeValues.cash,
              initialBalance: 750000,
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.green,
            ),
          );

      // Listen directly without pre-watching walletListProvider or
      // allCategoriesProvider (reproduces cold AccountScreen/ActivityScreen).
      final dataset = await container
          .read(excelExportDatasetProvider.future)
          .timeout(const Duration(seconds: 3));

      expect(dataset.allWallets, hasLength(1));
      expect(dataset.allWallets.single.wallet.name, 'Tunai');
      expect(dataset.allWallets.single.balance, 750000);
      expect(dataset.availablePeriods, isNotEmpty);
    });
  });
}
