import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:drift/drift.dart';

/// Deterministic UUIDs and timestamps for M2A database tests.
///
/// Strictly test-only; never seeded into production databases.
abstract final class DbTestFixtures {
  static const String ownerAId = '11111111-1111-4111-8111-111111111111';
  static const String ownerBId = '22222222-2222-4222-8222-222222222222';

  static final OwnerIdentity ownerA = OwnerIdentity.parse(ownerAId);
  static final OwnerIdentity ownerB = OwnerIdentity.parse(ownerBId);

  // Deterministic timestamps (24 Nov 2026 12:00:00 Asia/Jakarta = 05:00:00 UTC).
  static const int tBaseMs = 1795496400000;
  static const int tLaterMs = 1795496460000;
  static const String dOpenedOn = '2026-10-01';
  static const String dOccurredOn = '2026-11-24';
  static const String dPeriodStart = '2026-11-01';
  static const String dNextIncomeOn = '2026-12-04';

  static const String profileAId = 'aaaaaaaa-0000-4000-8000-000000000001';
  static const String walletBcaId = 'aaaaaaaa-0000-4000-8000-000000000010';
  static const String walletDanaId = 'aaaaaaaa-0000-4000-8000-000000000011';
  static const String walletCashId = 'aaaaaaaa-0000-4000-8000-000000000012';

  static const String catFoodId = 'aaaaaaaa-0000-4000-8000-000000000020';
  static const String catSalaryId = 'aaaaaaaa-0000-4000-8000-000000000021';
  static const String catTransferFeeId = 'aaaaaaaa-0000-4000-8000-000000000022';

  static const String txIncomeId = 'aaaaaaaa-0000-4000-8000-000000000030';
  static const String txExpenseId = 'aaaaaaaa-0000-4000-8000-000000000031';
  static const String transferWithFeeId =
      'aaaaaaaa-0000-4000-8000-000000000040';
  static const String transferNoFeeId = 'aaaaaaaa-0000-4000-8000-000000000041';

  static const String budgetFoodId = 'aaaaaaaa-0000-4000-8000-000000000050';
  static const String stsConfigId = 'aaaaaaaa-0000-4000-8000-000000000060';

  static const String op1Id = 'aaaaaaaa-0000-4000-8000-000000000070';
  static const String op2Id = 'aaaaaaaa-0000-4000-8000-000000000071';
  static const String conflict1Id = 'aaaaaaaa-0000-4000-8000-000000000080';

  static const String walletBId = 'bbbbbbbb-0000-4000-8000-000000000010';
  static const String catBId = 'bbbbbbbb-0000-4000-8000-000000000020';
  static const String opBId = 'bbbbbbbb-0000-4000-8000-000000000070';

  static const String sampleSha256 =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  static Future<void> seedBaseWalletsAndCategories(
    AppDatabase db, {
    String userId = ownerAId,
  }) async {
    await db
        .into(db.wallets)
        .insert(
          WalletsCompanion.insert(
            id: walletBcaId,
            userId: userId,
            name: 'BCA',
            type: WalletTypeValues.bank,
            initialBalance: const Value(2450000),
            openedOn: dOpenedOn,
            iconKey: WalletIconKeyValues.bank,
            colorKey: ColorKeyValues.indigo,
            createdAt: tBaseMs,
            updatedAt: tBaseMs,
          ),
        );
    await db
        .into(db.wallets)
        .insert(
          WalletsCompanion.insert(
            id: walletDanaId,
            userId: userId,
            name: 'DANA',
            type: WalletTypeValues.ewallet,
            initialBalance: const Value(1295000),
            openedOn: dOpenedOn,
            iconKey: WalletIconKeyValues.wallet,
            colorKey: ColorKeyValues.indigo,
            createdAt: tBaseMs,
            updatedAt: tBaseMs,
          ),
        );
    await db
        .into(db.wallets)
        .insert(
          WalletsCompanion.insert(
            id: walletCashId,
            userId: userId,
            name: 'Tunai',
            type: WalletTypeValues.cash,
            initialBalance: const Value(1500000),
            openedOn: dOpenedOn,
            iconKey: WalletIconKeyValues.cash,
            colorKey: ColorKeyValues.green,
            createdAt: tBaseMs,
            updatedAt: tBaseMs,
          ),
        );
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: catFoodId,
            userId: userId,
            name: 'Makanan',
            kind: CategoryKindValues.expense,
            iconKey: CategoryIconKeyValues.food,
            colorKey: ColorKeyValues.amber,
            createdAt: tBaseMs,
            updatedAt: tBaseMs,
          ),
        );
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: catSalaryId,
            userId: userId,
            name: 'Gaji',
            kind: CategoryKindValues.income,
            iconKey: CategoryIconKeyValues.briefcase,
            colorKey: ColorKeyValues.green,
            createdAt: tBaseMs,
            updatedAt: tBaseMs,
          ),
        );
    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: catTransferFeeId,
            userId: userId,
            name: 'Biaya transfer',
            kind: CategoryKindValues.expense,
            iconKey: CategoryIconKeyValues.transfer,
            colorKey: ColorKeyValues.indigo,
            systemKey: const Value(CategorySystemKeyValues.transferFee),
            createdAt: tBaseMs,
            updatedAt: tBaseMs,
          ),
        );
  }
}
