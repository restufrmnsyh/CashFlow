import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../generated_migrations/schema.dart';
import 'database_test_fixtures.dart';

void main() {
  group('Schema structure and Drift snapshot validation', () {
    test('fresh database matches exported Drift v1 schema snapshot', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final connection = await verifier.startAt(1);
      final verifiedDb = AppDatabase(
        owner: DbTestFixtures.ownerA,
        executor: connection,
      );
      addTearDown(verifiedDb.close);

      await verifier.migrateAndValidate(verifiedDb, 1);
      expect(await verifiedDb.areForeignKeysEnabled(), isTrue);
      await verifiedDb.verifyIntegrity();
    });

    test(
      'creates all 13 tables, 3 derived views, and required indexes',
      () async {
        final db = AppDatabase.inMemory(owner: DbTestFixtures.ownerA);
        addTearDown(db.close);
        expect(await db.areForeignKeysEnabled(), isTrue);

        final tables = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
            )
            .get();
        final tableNames = tables
            .map((row) => row.read<String>('name'))
            .toSet();

        expect(tableNames, {
          // 8 domain tables
          'profiles',
          'wallets',
          'categories',
          'transactions',
          'transfers',
          'budgets',
          'safe_to_spend_configs',
          'safe_to_spend_wallets',
          // 5 local sync metadata tables
          'entity_sync_state',
          'sync_outbox',
          'outbox_dependencies',
          'sync_checkpoints',
          'sync_conflicts',
        });

        final views = await db
            .customSelect("SELECT name FROM sqlite_master WHERE type = 'view'")
            .get();
        final viewNames = views.map((row) => row.read<String>('name')).toSet();
        expect(viewNames, {
          'wallet_movements',
          'expense_events',
          'activity_events',
        });

        final indexes = await db
            .customSelect(
              "SELECT name, sql FROM sqlite_master WHERE type = 'index' AND sql IS NOT NULL",
            )
            .get();
        final indexMap = {
          for (final row in indexes)
            row.read<String>('name'): row.read<String>('sql'),
        };

        expect(
          indexMap.keys,
          containsAll([
            'idx_profiles_user_deleted',
            'idx_wallets_user_deleted',
            'idx_wallets_user_archived_deleted',
            'idx_categories_user_deleted',
            'idx_categories_user_kind_archived_deleted',
            'uq_categories_user_system_key',
            'idx_transactions_user_deleted',
            'idx_transactions_user_occurred_id',
            'idx_transactions_user_wallet_occurred',
            'idx_transactions_user_category_occurred',
            'idx_transfers_user_deleted',
            'idx_transfers_user_source_occurred',
            'idx_transfers_user_destination_occurred',
            'idx_transfers_user_occurred_id',
            'idx_budgets_user_deleted',
            'idx_budgets_user_period_deleted',
            'uq_budgets_user_category_period_active',
            'idx_safe_to_spend_configs_user_deleted',
            'idx_safe_to_spend_wallets_user_wallet',
            'idx_entity_sync_state_user_dirty',
            'idx_sync_outbox_user_status_next_attempt',
            'idx_sync_outbox_user_entity_rev',
            'idx_outbox_dependencies_user_depends_on',
            'idx_sync_conflicts_user_status',
          ]),
        );

        // Verify partial unique index definitions in actual sqlite_master DDL.
        expect(
          indexMap['uq_categories_user_system_key'],
          contains('UNIQUE INDEX'),
        );
        expect(
          indexMap['uq_categories_user_system_key'],
          contains('WHERE system_key IS NOT NULL'),
        );
        expect(
          indexMap['uq_budgets_user_category_period_active'],
          contains('UNIQUE INDEX'),
        );
        expect(
          indexMap['uq_budgets_user_category_period_active'],
          contains('WHERE deleted_at IS NULL'),
        );
      },
    );
  });

  group('SQLite CHECK and UNIQUE constraints', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.inMemory(owner: DbTestFixtures.ownerA);
      await DbTestFixtures.seedBaseWalletsAndCategories(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('rejects invalid enums and invalid icon_key values', () async {
      // Invalid wallet type
      await expectLater(
        () => db
            .into(db.wallets)
            .insert(
              WalletsCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000101',
                userId: DbTestFixtures.ownerAId,
                name: 'Crypto',
                type: 'crypto',
                openedOn: DbTestFixtures.dOpenedOn,
                iconKey: WalletIconKeyValues.wallet,
                colorKey: ColorKeyValues.indigo,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Category icon key used on wallet must fail wallet allowlist
      await expectLater(
        () => db
            .into(db.wallets)
            .insert(
              WalletsCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000102',
                userId: DbTestFixtures.ownerAId,
                name: 'Salah Ikon',
                type: WalletTypeValues.cash,
                openedOn: DbTestFixtures.dOpenedOn,
                iconKey: CategoryIconKeyValues.food,
                colorKey: ColorKeyValues.indigo,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Wallet icon key used on category must fail category allowlist
      await expectLater(
        () => db
            .into(db.categories)
            .insert(
              CategoriesCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000103',
                userId: DbTestFixtures.ownerAId,
                name: 'Salah Ikon Kategori',
                kind: CategoryKindValues.expense,
                iconKey: WalletIconKeyValues.bank,
                colorKey: ColorKeyValues.red,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Invalid transaction kind (transfer is prohibited in transactions table)
      await expectLater(
        () => db
            .into(db.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000104',
                userId: DbTestFixtures.ownerAId,
                walletId: DbTestFixtures.walletBcaId,
                categoryId: DbTestFixtures.catFoodId,
                kind: 'transfer',
                amount: 10000,
                occurredAt: DbTestFixtures.tBaseMs,
                occurredOn: DbTestFixtures.dOccurredOn,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Invalid profile appearance ('system' is device-local, not profile schema)
      await expectLater(
        () => db
            .into(db.profiles)
            .insert(
              ProfilesCompanion.insert(
                id: DbTestFixtures.profileAId,
                userId: DbTestFixtures.ownerAId,
                displayName: 'Nadira Putri',
                appearance: const Value('system'),
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('rejects invalid monetary ranges, fractional REAL, TEXT, and BLOB via direct SQL', () async {
      // Zero and negative transaction amounts
      for (final badAmount in ['0', '-5000', '${kMaxIndividualAmount + 1}']) {
        await expectLater(
          () => db.customStatement('''
              INSERT INTO transactions (
                id, user_id, wallet_id, category_id, kind, amount,
                occurred_at, occurred_on, created_at, updated_at
              ) VALUES (
                'aaaaaaaa-0000-4000-8000-000000000201',
                '${DbTestFixtures.ownerAId}',
                '${DbTestFixtures.walletBcaId}',
                '${DbTestFixtures.catFoodId}',
                'expense',
                $badAmount,
                ${DbTestFixtures.tBaseMs},
                '${DbTestFixtures.dOccurredOn}',
                ${DbTestFixtures.tBaseMs},
                ${DbTestFixtures.tBaseMs}
              )
            '''),
          throwsA(isA<SqliteException>()),
        );
      }

      // Dynamic typing attacks: REAL fractional, TEXT non-numeric, BLOB
      for (final badLiteral in ['35000.5', "'35000 rupiah'", "X'0102'"]) {
        await expectLater(
          () => db.customStatement('''
              INSERT INTO transactions (
                id, user_id, wallet_id, category_id, kind, amount,
                occurred_at, occurred_on, created_at, updated_at
              ) VALUES (
                'aaaaaaaa-0000-4000-8000-000000000202',
                '${DbTestFixtures.ownerAId}',
                '${DbTestFixtures.walletBcaId}',
                '${DbTestFixtures.catFoodId}',
                'expense',
                $badLiteral,
                ${DbTestFixtures.tBaseMs},
                '${DbTestFixtures.dOccurredOn}',
                ${DbTestFixtures.tBaseMs},
                ${DbTestFixtures.tBaseMs}
              )
            '''),
          throwsA(isA<SqliteException>()),
        );
      }

      // Negative wallet initial_balance and fractional initial_balance
      for (final badBalance in [
        '-1',
        '1250.75',
        '${kMaxIndividualAmount + 1}',
      ]) {
        await expectLater(
          () => db.customStatement('''
              INSERT INTO wallets (
                id, user_id, name, type, initial_balance, opened_on,
                icon_key, color_key, created_at, updated_at
              ) VALUES (
                'aaaaaaaa-0000-4000-8000-000000000203',
                '${DbTestFixtures.ownerAId}',
                'Test',
                'cash',
                $badBalance,
                '${DbTestFixtures.dOpenedOn}',
                'cash',
                'indigo',
                ${DbTestFixtures.tBaseMs},
                ${DbTestFixtures.tBaseMs}
              )
            '''),
          throwsA(isA<SqliteException>()),
        );
      }

      // Exact upper bound Rp1.000.000.000.000 succeeds
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: 'aaaaaaaa-0000-4000-8000-000000000204',
              userId: DbTestFixtures.ownerAId,
              walletId: DbTestFixtures.walletBcaId,
              categoryId: DbTestFixtures.catSalaryId,
              kind: TransactionKindValues.income,
              amount: kMaxIndividualAmount,
              occurredAt: DbTestFixtures.tBaseMs,
              occurredOn: DbTestFixtures.dOccurredOn,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
    });

    test(
      'rejects invalid calendar dates and non-first-day budget periods',
      () async {
        // Non-leap Feb 29 rejected
        await expectLater(
          () => db
              .into(db.transactions)
              .insert(
                TransactionsCompanion.insert(
                  id: 'aaaaaaaa-0000-4000-8000-000000000210',
                  userId: DbTestFixtures.ownerAId,
                  walletId: DbTestFixtures.walletBcaId,
                  categoryId: DbTestFixtures.catFoodId,
                  kind: TransactionKindValues.expense,
                  amount: 10000,
                  occurredAt: DbTestFixtures.tBaseMs,
                  occurredOn: '2026-02-29',
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Budget period_start must be first day of month
        await expectLater(
          () => db
              .into(db.budgets)
              .insert(
                BudgetsCompanion.insert(
                  id: DbTestFixtures.budgetFoodId,
                  userId: DbTestFixtures.ownerAId,
                  categoryId: DbTestFixtures.catFoodId,
                  periodStart: '2026-11-15',
                  limitAmount: 600000,
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );
      },
    );

    test(
      'enforces transfer same-wallet rejection and fee consistency',
      () async {
        // Same source and destination wallet rejected
        await expectLater(
          () => db
              .into(db.transfers)
              .insert(
                TransfersCompanion.insert(
                  id: 'aaaaaaaa-0000-4000-8000-000000000301',
                  userId: DbTestFixtures.ownerAId,
                  sourceWalletId: DbTestFixtures.walletBcaId,
                  destinationWalletId: DbTestFixtures.walletBcaId,
                  amount: 100000,
                  occurredAt: DbTestFixtures.tBaseMs,
                  occurredOn: DbTestFixtures.dOccurredOn,
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // fee_amount > 0 with NULL fee_category_id rejected
        await expectLater(
          () => db
              .into(db.transfers)
              .insert(
                TransfersCompanion.insert(
                  id: 'aaaaaaaa-0000-4000-8000-000000000302',
                  userId: DbTestFixtures.ownerAId,
                  sourceWalletId: DbTestFixtures.walletBcaId,
                  destinationWalletId: DbTestFixtures.walletDanaId,
                  amount: 100000,
                  feeAmount: const Value(2500),
                  occurredAt: DbTestFixtures.tBaseMs,
                  occurredOn: DbTestFixtures.dOccurredOn,
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // fee_amount == 0 with non-NULL fee_category_id rejected
        await expectLater(
          () => db
              .into(db.transfers)
              .insert(
                TransfersCompanion.insert(
                  id: 'aaaaaaaa-0000-4000-8000-000000000303',
                  userId: DbTestFixtures.ownerAId,
                  sourceWalletId: DbTestFixtures.walletBcaId,
                  destinationWalletId: DbTestFixtures.walletDanaId,
                  amount: 100000,
                  feeAmount: const Value(0),
                  feeCategoryId: const Value(DbTestFixtures.catTransferFeeId),
                  occurredAt: DbTestFixtures.tBaseMs,
                  occurredOn: DbTestFixtures.dOccurredOn,
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );
      },
    );

    test('enforces profile, Safe-to-Spend, system category, and active budget uniqueness', () async {
      // 1. Profile uniqueness (one per owner)
      await db
          .into(db.profiles)
          .insert(
            ProfilesCompanion.insert(
              id: DbTestFixtures.profileAId,
              userId: DbTestFixtures.ownerAId,
              displayName: 'Nadira Putri',
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
      await expectLater(
        () => db
            .into(db.profiles)
            .insert(
              ProfilesCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000401',
                userId: DbTestFixtures.ownerAId,
                displayName: 'Duplikat',
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // 2. Safe-to-Spend config uniqueness (one per owner)
      await db
          .into(db.safeToSpendConfigs)
          .insert(
            SafeToSpendConfigsCompanion.insert(
              id: DbTestFixtures.stsConfigId,
              userId: DbTestFixtures.ownerAId,
              selectionMode: SafeToSpendSelectionModeValues.allActive,
              nextIncomeOn: DbTestFixtures.dNextIncomeOn,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
      await expectLater(
        () => db
            .into(db.safeToSpendConfigs)
            .insert(
              SafeToSpendConfigsCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000402',
                userId: DbTestFixtures.ownerAId,
                selectionMode: SafeToSpendSelectionModeValues.selected,
                nextIncomeOn: DbTestFixtures.dNextIncomeOn,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // 3. Reserved transfer_fee category uniqueness and immutability guards
      await expectLater(
        () => db
            .into(db.categories)
            .insert(
              CategoriesCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000403',
                userId: DbTestFixtures.ownerAId,
                name: 'Biaya transfer 2',
                kind: CategoryKindValues.expense,
                iconKey: CategoryIconKeyValues.transfer,
                colorKey: ColorKeyValues.indigo,
                systemKey: const Value(CategorySystemKeyValues.transferFee),
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // System transfer_fee category cannot be archived
      await expectLater(
        () =>
            (db.update(db.categories)
                  ..where((t) => t.id.equals(DbTestFixtures.catTransferFeeId)))
                .write(
                  const CategoriesCompanion(archivedAt: Value(1795496500000)),
                ),
        throwsA(isA<SqliteException>()),
      );

      // 4. Active budget uniqueness; tombstone permits new UUID for same slot
      await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: DbTestFixtures.budgetFoodId,
              userId: DbTestFixtures.ownerAId,
              categoryId: DbTestFixtures.catFoodId,
              periodStart: DbTestFixtures.dPeriodStart,
              limitAmount: 600000,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );

      await expectLater(
        () => db
            .into(db.budgets)
            .insert(
              BudgetsCompanion.insert(
                id: 'aaaaaaaa-0000-4000-8000-000000000404',
                userId: DbTestFixtures.ownerAId,
                categoryId: DbTestFixtures.catFoodId,
                periodStart: DbTestFixtures.dPeriodStart,
                limitAmount: 700000,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Tombstone the first budget; creating a replacement UUID now succeeds.
      await (db.update(
        db.budgets,
      )..where((t) => t.id.equals(DbTestFixtures.budgetFoodId))).write(
        const BudgetsCompanion(deletedAt: Value(DbTestFixtures.tLaterMs)),
      );

      await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: 'aaaaaaaa-0000-4000-8000-000000000405',
              userId: DbTestFixtures.ownerAId,
              categoryId: DbTestFixtures.catFoodId,
              periodStart: DbTestFixtures.dPeriodStart,
              limitAmount: 700000,
              createdAt: DbTestFixtures.tLaterMs,
              updatedAt: DbTestFixtures.tLaterMs,
            ),
          );
    });

    test('enforces local sync metadata constraints', () async {
      // Valid unsealed outbox operation
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: DbTestFixtures.op1Id,
              userId: DbTestFixtures.ownerAId,
              entityType: SyncEntityTypeValues.wallets,
              entityId: DbTestFixtures.walletBcaId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: '{"name":"BCA"}',
              status: OutboxStatusValues.ready,
              createdAt: DbTestFixtures.tBaseMs,
            ),
          );

      // Sealed outbox without payload_hash / base_version rejected
      await expectLater(
        () => db
            .into(db.syncOutbox)
            .insert(
              SyncOutboxCompanion.insert(
                operationId: DbTestFixtures.op2Id,
                userId: DbTestFixtures.ownerAId,
                entityType: SyncEntityTypeValues.wallets,
                entityId: DbTestFixtures.walletBcaId,
                action: OutboxActionValues.update,
                localRevision: 2,
                payload: '{"name":"BCA Baru"}',
                sealedAt: const Value(DbTestFixtures.tLaterMs),
                status: OutboxStatusValues.sending,
                createdAt: DbTestFixtures.tLaterMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Self-dependency in outbox_dependencies rejected
      await expectLater(
        () => db
            .into(db.outboxDependencies)
            .insert(
              OutboxDependenciesCompanion.insert(
                userId: DbTestFixtures.ownerAId,
                operationId: DbTestFixtures.op1Id,
                dependsOnOperationId: DbTestFixtures.op1Id,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Conflict in open state cannot have a pre-selected resolution
      await expectLater(
        () => db
            .into(db.syncConflicts)
            .insert(
              SyncConflictsCompanion.insert(
                id: DbTestFixtures.conflict1Id,
                userId: DbTestFixtures.ownerAId,
                operationId: DbTestFixtures.op1Id,
                entityType: SyncEntityTypeValues.wallets,
                entityId: DbTestFixtures.walletBcaId,
                reason: ConflictReasonValues.version,
                baseVersion: 1,
                serverVersion: 2,
                localRevision: 2,
                localPayload: '{"name":"Lokal"}',
                status: ConflictStatusValues.open,
                resolution: const Value(ConflictResolutionValues.local),
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Valid open conflict succeeds
      await db
          .into(db.syncConflicts)
          .insert(
            SyncConflictsCompanion.insert(
              id: DbTestFixtures.conflict1Id,
              userId: DbTestFixtures.ownerAId,
              operationId: DbTestFixtures.op1Id,
              entityType: SyncEntityTypeValues.wallets,
              entityId: DbTestFixtures.walletBcaId,
              reason: ConflictReasonValues.version,
              baseVersion: 1,
              serverVersion: 2,
              localRevision: 2,
              localPayload: '{"name":"Lokal"}',
              serverPayload: const Value('{"name":"Server"}'),
              status: ConflictStatusValues.open,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
    });
  });
}
