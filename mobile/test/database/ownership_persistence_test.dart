import 'dart:io';

import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import 'database_test_fixtures.dart';

void main() {
  group('Composite ownership foreign keys and RESTRICT guards', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.inMemory(owner: DbTestFixtures.ownerA);
      await DbTestFixtures.seedBaseWalletsAndCategories(db);

      // Seed an owner B wallet, category, and outbox row inside the same SQLite
      // engine to prove composite (user_id, ref_id) FKs reject cross-owner links
      // even if rows somehow coexisted in one table.
      await db
          .into(db.wallets)
          .insert(
            WalletsCompanion.insert(
              id: DbTestFixtures.walletBId,
              userId: DbTestFixtures.ownerBId,
              name: 'Dompet B',
              type: WalletTypeValues.cash,
              openedOn: DbTestFixtures.dOpenedOn,
              iconKey: WalletIconKeyValues.cash,
              colorKey: ColorKeyValues.indigo,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: DbTestFixtures.catBId,
              userId: DbTestFixtures.ownerBId,
              name: 'Kategori B',
              kind: CategoryKindValues.expense,
              iconKey: CategoryIconKeyValues.food,
              colorKey: ColorKeyValues.amber,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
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
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: DbTestFixtures.opBId,
              userId: DbTestFixtures.ownerBId,
              entityType: SyncEntityTypeValues.wallets,
              entityId: DbTestFixtures.walletBId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: '{"name":"Dompet B"}',
              status: OutboxStatusValues.ready,
              createdAt: DbTestFixtures.tBaseMs,
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'rejects cross-owner references across domain and sync tables',
      () async {
        // Owner A transaction referencing Owner B wallet
        await expectLater(
          () => db
              .into(db.transactions)
              .insert(
                TransactionsCompanion.insert(
                  id: DbTestFixtures.txExpenseId,
                  userId: DbTestFixtures.ownerAId,
                  walletId: DbTestFixtures.walletBId,
                  categoryId: DbTestFixtures.catFoodId,
                  kind: TransactionKindValues.expense,
                  amount: 10000,
                  occurredAt: DbTestFixtures.tBaseMs,
                  occurredOn: DbTestFixtures.dOccurredOn,
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Owner A transfer referencing Owner B destination wallet
        await expectLater(
          () => db
              .into(db.transfers)
              .insert(
                TransfersCompanion.insert(
                  id: DbTestFixtures.transferNoFeeId,
                  userId: DbTestFixtures.ownerAId,
                  sourceWalletId: DbTestFixtures.walletBcaId,
                  destinationWalletId: DbTestFixtures.walletBId,
                  amount: 50000,
                  occurredAt: DbTestFixtures.tBaseMs,
                  occurredOn: DbTestFixtures.dOccurredOn,
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Owner A budget referencing Owner B category
        await expectLater(
          () => db
              .into(db.budgets)
              .insert(
                BudgetsCompanion.insert(
                  id: DbTestFixtures.budgetFoodId,
                  userId: DbTestFixtures.ownerAId,
                  categoryId: DbTestFixtures.catBId,
                  periodStart: DbTestFixtures.dPeriodStart,
                  limitAmount: 500000,
                  createdAt: DbTestFixtures.tBaseMs,
                  updatedAt: DbTestFixtures.tBaseMs,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Owner A safe_to_spend_wallets referencing Owner B wallet
        await db
            .into(db.safeToSpendConfigs)
            .insert(
              SafeToSpendConfigsCompanion.insert(
                id: DbTestFixtures.stsConfigId,
                userId: DbTestFixtures.ownerAId,
                selectionMode: SafeToSpendSelectionModeValues.selected,
                nextIncomeOn: DbTestFixtures.dNextIncomeOn,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            );
        await expectLater(
          () => db
              .into(db.safeToSpendWallets)
              .insert(
                SafeToSpendWalletsCompanion.insert(
                  userId: DbTestFixtures.ownerAId,
                  configId: DbTestFixtures.stsConfigId,
                  walletId: DbTestFixtures.walletBId,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Owner A outbox dependency referencing Owner B operation
        await expectLater(
          () => db
              .into(db.outboxDependencies)
              .insert(
                OutboxDependenciesCompanion.insert(
                  userId: DbTestFixtures.ownerAId,
                  operationId: DbTestFixtures.op1Id,
                  dependsOnOperationId: DbTestFixtures.opBId,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );
      },
    );

    test(
      'forbids hard-delete cascade of referenced wallet or category',
      () async {
        await db
            .into(db.transactions)
            .insert(
              TransactionsCompanion.insert(
                id: DbTestFixtures.txExpenseId,
                userId: DbTestFixtures.ownerAId,
                walletId: DbTestFixtures.walletCashId,
                categoryId: DbTestFixtures.catFoodId,
                kind: TransactionKindValues.expense,
                amount: 35000,
                occurredAt: DbTestFixtures.tBaseMs,
                occurredOn: DbTestFixtures.dOccurredOn,
                createdAt: DbTestFixtures.tBaseMs,
                updatedAt: DbTestFixtures.tBaseMs,
              ),
            );

        await expectLater(
          () => (db.delete(
            db.wallets,
          )..where((t) => t.id.equals(DbTestFixtures.walletCashId))).go(),
          throwsA(isA<SqliteException>()),
        );
        await expectLater(
          () => (db.delete(
            db.categories,
          )..where((t) => t.id.equals(DbTestFixtures.catFoodId))).go(),
          throwsA(isA<SqliteException>()),
        );
      },
    );
  });

  group('Owner validation, file isolation, persistence, and lifecycle', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('cashflow_m2a_test_');
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('rejects invalid owner IDs and enforces bound owner scope', () async {
      for (final badId in [
        '',
        '   ',
        'not-a-uuid',
        '11111111-1111-4111-8111-11111111111A', // uppercase rejected
        '../11111111-1111-4111-8111-111111111111',
        '11111111/1111-4111-8111-111111111111',
      ]) {
        expect(
          () => OwnerIdentity.parse(badId),
          throwsA(isA<InvalidOwnerIdException>()),
        );
      }

      final db = AppDatabase.inMemory(owner: DbTestFixtures.ownerA);
      db.assertOwnerScope(DbTestFixtures.ownerAId);
      expect(
        () => db.assertOwnerScope(DbTestFixtures.ownerBId),
        throwsA(isA<OwnerScopeViolationException>()),
      );
      await db.close();
      expect(
        () => db.assertOwnerScope(DbTestFixtures.ownerAId),
        throwsA(isA<DatabaseLifecycleException>()),
      );
    });

    test('isolates owner database files and persists records across close and reopen', () async {
      final factory = FileOwnerDatabaseFactory(tempRoot);
      final manager = OwnerDatabaseManager(factory);

      // Open Owner A, write domain + sync metadata, close via account switch.
      final dbA = await manager.openForOwner(DbTestFixtures.ownerA);
      await DbTestFixtures.seedBaseWalletsAndCategories(dbA);
      await dbA
          .into(dbA.profiles)
          .insert(
            ProfilesCompanion.insert(
              id: DbTestFixtures.profileAId,
              userId: DbTestFixtures.ownerAId,
              displayName: 'Nadira Putri',
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
      await dbA
          .into(dbA.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: DbTestFixtures.txExpenseId,
              userId: DbTestFixtures.ownerAId,
              walletId: DbTestFixtures.walletCashId,
              categoryId: DbTestFixtures.catFoodId,
              kind: TransactionKindValues.expense,
              amount: 35000,
              occurredAt: DbTestFixtures.tBaseMs,
              occurredOn: DbTestFixtures.dOccurredOn,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );
      await dbA
          .into(dbA.entitySyncState)
          .insert(
            EntitySyncStateCompanion.insert(
              userId: DbTestFixtures.ownerAId,
              entityType: SyncEntityTypeValues.transactions,
              entityId: DbTestFixtures.txExpenseId,
              localRevision: 1,
            ),
          );
      await dbA
          .into(dbA.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              operationId: DbTestFixtures.op1Id,
              userId: DbTestFixtures.ownerAId,
              entityType: SyncEntityTypeValues.transactions,
              entityId: DbTestFixtures.txExpenseId,
              action: OutboxActionValues.create,
              localRevision: 1,
              payload: '{"amount":35000}',
              status: OutboxStatusValues.ready,
              createdAt: DbTestFixtures.tBaseMs,
            ),
          );
      await dbA
          .into(dbA.syncCheckpoints)
          .insert(
            SyncCheckpointsCompanion.insert(
              userId: DbTestFixtures.ownerAId,
              createdAt: DbTestFixtures.tBaseMs,
              updatedAt: DbTestFixtures.tBaseMs,
            ),
          );

      // Switch to Owner B: Owner A handle MUST close; Owner B sees zero data from A.
      final dbB = await manager.openForOwner(DbTestFixtures.ownerB);
      expect(dbA.isClosed, isTrue);
      expect(dbB.owner, DbTestFixtures.ownerB);
      expect(await dbB.select(dbB.profiles).get(), isEmpty);
      expect(await dbB.select(dbB.wallets).get(), isEmpty);
      expect(await dbB.select(dbB.transactions).get(), isEmpty);
      expect(await dbB.select(dbB.syncOutbox).get(), isEmpty);

      // Distinct SQLite files exist under cashflow_owners/.
      final fileA = File(
        DbTestFixtures.ownerA.resolveDatabaseFilePath(tempRoot),
      );
      final fileB = File(
        DbTestFixtures.ownerB.resolveDatabaseFilePath(tempRoot),
      );
      expect(fileA.existsSync(), isTrue);
      expect(fileB.existsSync(), isTrue);
      expect(fileA.path, isNot(fileB.path));

      // Close B and reopen Owner A from disk: all rows and views survive intact.
      final reopenedA = await manager.openForOwner(DbTestFixtures.ownerA);
      expect(dbB.isClosed, isTrue);
      expect(await reopenedA.areForeignKeysEnabled(), isTrue);
      await reopenedA.verifyIntegrity();
      expect(await reopenedA.runIntegrityCheck(), ['ok']);
      expect(await reopenedA.runForeignKeyCheck(), isEmpty);

      final profiles = await reopenedA.select(reopenedA.profiles).get();
      expect(profiles.single.displayName, 'Nadira Putri');
      final txs = await reopenedA.select(reopenedA.transactions).get();
      expect(txs.single.amount, 35000);
      final outbox = await reopenedA.select(reopenedA.syncOutbox).get();
      expect(outbox.single.operationId, DbTestFixtures.op1Id);
      final movements = await reopenedA.select(reopenedA.walletMovements).get();
      expect(movements.single.signedAmount, -35000);

      await manager.dispose();
      expect(reopenedA.isClosed, isTrue);
    });

    test('Riverpod providers gate debug identity by build mode and dispose handles safely', () async {
      // Release and profile modes NEVER expose debug identity or open a DB.
      for (final restrictedMode in [
        AppBuildMode.release,
        AppBuildMode.profile,
      ]) {
        expect(DebugOwnerIdentity.resolve(restrictedMode), isNull);

        final restricted = ProviderContainer(
          overrides: [
            debugPreviewRequestedProvider.overrideWithValue(true),
            appBuildModeProvider.overrideWithValue(restrictedMode),
            ownerDatabaseFactoryProvider.overrideWithValue(
              const InMemoryOwnerDatabaseFactory(),
            ),
          ],
        );
        addTearDown(restricted.dispose);

        expect(restricted.read(activeOwnerIdentityProvider), isNull);
        expect(restricted.read(ownerDatabaseProvider), isNull);
        expect(
          () => restricted.read(requiredOwnerDatabaseProvider),
          throwsA(
            isA<ProviderException>().having(
              (error) => error.exception,
              'exception',
              isA<DatabaseLifecycleException>(),
            ),
          ),
        );
      }

      // Debug mode resolves deterministic debug owner and closes DB on sign-out / dispose.
      final container = ProviderContainer(
        overrides: [
          debugPreviewRequestedProvider.overrideWithValue(true),
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
        ],
      );

      final debugOwner = container.read(activeOwnerIdentityProvider);
      expect(debugOwner, isNotNull);
      expect(debugOwner!.userId, DebugOwnerIdentity.debugFixtureUserId);

      final db1 = container.read(requiredOwnerDatabaseProvider);
      expect(db1.owner, debugOwner);
      expect(db1.isClosed, isFalse);
      expect(await db1.areForeignKeysEnabled(), isTrue);

      // Signing out closes the open DB handle and exposes null.
      container
          .read(debugSessionProvider.notifier)
          .setSession(DebugSession.signedOut);
      expect(container.read(ownerDatabaseProvider), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(db1.isClosed, isTrue);

      // Re-entering preview opens a fresh handle, which closes on container dispose.
      container
          .read(debugSessionProvider.notifier)
          .setSession(DebugSession.preview);
      final db2 = container.read(requiredOwnerDatabaseProvider);
      expect(identical(db1, db2), isFalse);
      expect(db2.isClosed, isFalse);

      container.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(db2.isClosed, isTrue);
    });

    test('AppPrivateOwnerDatabaseFactory opens isolated file in private owners directory', () async {
      final factory = AppPrivateOwnerDatabaseFactory(
        baseDirectoryProvider: () async => tempRoot,
        tempDirectoryPath: () async => tempRoot.path,
      );
      final db = factory.open(DbTestFixtures.ownerA);
      addTearDown(db.close);

      expect(await db.areForeignKeysEnabled(), isTrue);
      await db.verifyIntegrity();

      final expectedFile = File(
        DbTestFixtures.ownerA.resolveDatabaseFilePath(tempRoot),
      );
      expect(expectedFile.existsSync(), isTrue);
    });

    test(
      'fails closed with DatabaseMigrationException on unsupported upgrade',
      () async {
        final db = AppDatabase.inMemory(owner: DbTestFixtures.ownerA);
        addTearDown(db.close);

        await expectLater(
          () => db.migration.onUpgrade(db.createMigrator(), 1, 99),
          throwsA(isA<DatabaseMigrationException>()),
        );
      },
    );
  });
}
