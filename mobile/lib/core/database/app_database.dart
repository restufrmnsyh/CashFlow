import 'dart:io';

import 'package:drift/drift.dart';

import 'database_connection.dart';
import 'database_exceptions.dart';
import 'owner_identity.dart';
import 'schema_versions.dart';

part 'app_database.g.dart';

/// Structured result row from `PRAGMA foreign_key_check`.
class ForeignKeyViolation {
  const ForeignKeyViolation({
    required this.table,
    required this.rowId,
    required this.parent,
    required this.fkId,
  });

  final String table;
  final int? rowId;
  final String parent;
  final int fkId;

  @override
  String toString() =>
      'ForeignKeyViolation(table: $table, rowId: $rowId, parent: $parent, fkId: $fkId)';
}

/// Owner-scoped local SQLite database for CashFlow (schema v1).
///
/// Every instance is immutably bound to a validated [OwnerIdentity].
/// Cross-owner isolation is enforced both by separate database files and by
/// composite `(user_id, ...)` foreign keys inside the schema.
@DriftDatabase(
  include: {
    'schema/domain_tables.drift',
    'schema/sync_tables.drift',
    'schema/financial_views.drift',
  },
)
class AppDatabase extends _$AppDatabase {
  AppDatabase({required this.owner, required QueryExecutor executor})
    : super(executor);

  /// Opens a production owner-scoped database in application-private storage.
  factory AppDatabase.openForOwner(
    OwnerIdentity owner, {
    Future<Directory> Function()? baseDirectoryProvider,
    Future<String?> Function()? tempDirectoryPath,
  }) => AppDatabase(
    owner: owner,
    executor: CashFlowDatabaseConnection.openAppPrivate(
      owner,
      baseDirectoryProvider: baseDirectoryProvider,
      tempDirectoryPath: tempDirectoryPath,
    ),
  );

  /// Opens an isolated in-memory database bound to [owner] for tests.
  factory AppDatabase.inMemory({
    required OwnerIdentity owner,
    bool logStatements = false,
  }) => AppDatabase(
    owner: owner,
    executor: CashFlowDatabaseConnection.openInMemory(
      logStatements: logStatements,
    ),
  );

  /// Opens an isolated file-backed database bound to [owner] inside [rootDir].
  factory AppDatabase.forFile({
    required OwnerIdentity owner,
    required Directory rootDir,
    bool inBackground = false,
    bool logStatements = false,
  }) => AppDatabase(
    owner: owner,
    executor: CashFlowDatabaseConnection.openFile(
      File(owner.resolveDatabaseFilePath(rootDir)),
      inBackground: inBackground,
      logStatements: logStatements,
    ),
  );

  /// Current authoritative local SQLite schema version.
  static const int currentSchemaVersion = 1;

  /// Immutably bound owner scope for this database handle.
  final OwnerIdentity owner;

  bool _isClosed = false;

  /// Whether [close] has been invoked on this database handle.
  bool get isClosed => _isClosed;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // Schema v1 has no prior released version. Never fall back to a
      // destructive database reset; delegate to Drift stepByStep and fail
      // closed with DatabaseMigrationException on unsupported transitions.
      try {
        await stepByStep()(m, from, to);
      } on ArgumentError catch (error) {
        throw DatabaseMigrationException(
          'Migrasi skema dari versi $from ke $to belum didukung; database tidak direset.',
          error,
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      if (details.hadUpgrade) {
        await verifyIntegrity();
      }
    },
  );

  /// Reactive stream of derived [WalletMovement] rows scoped to [owner].
  ///
  /// Uses Drift's generated view metadata (automatically watching `transactions`
  /// and `transfers`) so any financial mutation invalidates subscribers.
  Stream<List<WalletMovement>> watchOwnerWalletMovements() =>
      (select(walletMovements)
            ..where((row) => row.userId.equals(owner.userId))
            ..orderBy([
              (row) => OrderingTerm.desc(row.occurredOn),
              (row) => OrderingTerm.desc(row.occurredAt),
              (row) => OrderingTerm.asc(row.sourceId),
            ]))
          .watch();

  /// Reactive stream of derived [ExpenseEvent] rows scoped to [owner].
  Stream<List<ExpenseEvent>> watchOwnerExpenseEvents() =>
      (select(expenseEvents)
            ..where((row) => row.userId.equals(owner.userId))
            ..orderBy([
              (row) => OrderingTerm.desc(row.occurredOn),
              (row) => OrderingTerm.desc(row.occurredAt),
              (row) => OrderingTerm.asc(row.sourceId),
            ]))
          .watch();

  /// Reactive stream of canonical [ActivityEvent] rows scoped to [owner].
  Stream<List<ActivityEvent>> watchOwnerActivityEvents() =>
      (select(activityEvents)
            ..where((row) => row.userId.equals(owner.userId))
            ..orderBy([
              (row) => OrderingTerm.desc(row.occurredOn),
              (row) => OrderingTerm.desc(row.occurredAt),
              (row) => OrderingTerm.asc(row.sourceId),
            ]))
          .watch();

  /// Reactive custom SQL helper over `wallet_movements` with explicit
  /// `readsFrom` source-table dependencies (`transactions`, `transfers`) so
  /// custom SQL queries invalidate reliably when underlying tables mutate.
  Stream<List<QueryRow>> watchOwnerWalletMovementRowsCustom() => customSelect(
    'SELECT user_id, wallet_id, source_kind, source_id, movement_kind, '
    'signed_amount, occurred_at, occurred_on '
    'FROM wallet_movements '
    'WHERE user_id = ? '
    'ORDER BY occurred_on DESC, occurred_at DESC, source_id ASC',
    variables: [Variable.withString(owner.userId)],
    readsFrom: {transactions, transfers},
  ).watch();

  /// Verifies that this handle is open and that [candidateUserId] matches the
  /// bound [owner].
  void assertOwnerScope(String candidateUserId) {
    if (_isClosed) {
      throw const DatabaseLifecycleException(
        'Database pemilik sudah ditutup dan tidak dapat digunakan lagi.',
      );
    }
    owner.assertMatches(candidateUserId);
  }

  /// Returns `true` iff SQLite `PRAGMA foreign_keys` is currently enabled (`1`).
  Future<bool> areForeignKeysEnabled() async {
    final row = await customSelect('PRAGMA foreign_keys').getSingle();
    return row.read<int>('foreign_keys') == 1;
  }

  /// Executes `PRAGMA integrity_check` and returns all diagnostic lines.
  ///
  /// A healthy SQLite database returns `['ok']`.
  Future<List<String>> runIntegrityCheck() async {
    final rows = await customSelect('PRAGMA integrity_check').get();
    return [for (final row in rows) row.data.values.first.toString()];
  }

  /// Executes `PRAGMA foreign_key_check` and returns any detected violations.
  ///
  /// A healthy SQLite database returns an empty list.
  Future<List<ForeignKeyViolation>> runForeignKeyCheck() async {
    final rows = await customSelect('PRAGMA foreign_key_check').get();
    return [
      for (final row in rows)
        ForeignKeyViolation(
          table: row.read<String>('table'),
          rowId: row.readNullable<int>('rowid'),
          parent: row.read<String>('parent'),
          fkId: row.read<int>('fkid'),
        ),
    ];
  }

  /// Verifies foreign-key enforcement, B-tree integrity, and referential
  /// integrity. Throws [DatabaseIntegrityException] without modifying data if
  /// any check fails.
  Future<void> verifyIntegrity() async {
    if (!await areForeignKeysEnabled()) {
      throw const DatabaseIntegrityException(
        'PRAGMA foreign_keys tidak aktif pada koneksi SQLite.',
      );
    }
    final integrity = await runIntegrityCheck();
    if (integrity.length != 1 || integrity.first.toLowerCase() != 'ok') {
      throw DatabaseIntegrityException(
        'Pemeriksaan integritas SQLite gagal.',
        violations: integrity,
      );
    }
    final fkViolations = await runForeignKeyCheck();
    if (fkViolations.isNotEmpty) {
      throw DatabaseIntegrityException(
        'Ditemukan pelanggaran foreign key pada database lokal.',
        violations: [for (final v in fkViolations) v.toString()],
      );
    }
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    await super.close();
  }
}
