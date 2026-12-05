import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';

import 'owner_identity.dart';

/// Top-level SQLite connection setup for file-backed databases.
///
/// Must remain a top-level function so `drift_flutter` can send it safely
/// across isolate boundaries.
void configureCashFlowFileSqlite(CommonDatabase db) {
  db.execute('PRAGMA foreign_keys = ON;');
  db.execute('PRAGMA journal_mode = WAL;');
  db.execute('PRAGMA synchronous = NORMAL;');
  db.execute('PRAGMA busy_timeout = 5000;');
}

/// Top-level SQLite connection setup for in-memory test databases.
void configureCashFlowMemorySqlite(CommonDatabase db) {
  db.execute('PRAGMA foreign_keys = ON;');
  db.execute('PRAGMA busy_timeout = 5000;');
}

/// Factory methods for opening Drift [QueryExecutor] instances bound to a
/// validated [OwnerIdentity].
abstract final class CashFlowDatabaseConnection {
  /// Opens an isolated owner-scoped SQLite database in application-private
  /// storage (`getApplicationSupportDirectory()/cashflow_owners/`).
  ///
  /// [baseDirectoryProvider] can be overridden in tests to redirect private
  /// storage to a temporary directory without touching host directories.
  static QueryExecutor openAppPrivate(
    OwnerIdentity owner, {
    Future<Directory> Function()? baseDirectoryProvider,
    Future<String?> Function()? tempDirectoryPath,
  }) {
    final resolveBaseDir =
        baseDirectoryProvider ?? getApplicationSupportDirectory;
    return driftDatabase(
      name: owner.databaseName,
      native: DriftNativeOptions(
        databasePath: () async {
          final baseDir = await resolveBaseDir();
          final filePath = owner.resolveDatabaseFilePath(baseDir);
          final file = File(filePath);
          await file.parent.create(recursive: true);
          return file.path;
        },
        tempDirectoryPath: tempDirectoryPath,
        setup: configureCashFlowFileSqlite,
      ),
    );
  }

  /// Opens an isolated in-memory SQLite database for automated tests.
  static QueryExecutor openInMemory({bool logStatements = false}) =>
      NativeDatabase.memory(
        logStatements: logStatements,
        setup: configureCashFlowMemorySqlite,
      );

  /// Opens a direct file-backed SQLite database for persistence, reopen, and
  /// migration tests.
  static QueryExecutor openFile(
    File file, {
    bool inBackground = false,
    bool logStatements = false,
  }) {
    file.parent.createSync(recursive: true);
    if (inBackground) {
      return NativeDatabase.createInBackground(
        file,
        logStatements: logStatements,
        setup: configureCashFlowFileSqlite,
      );
    }
    return NativeDatabase(
      file,
      logStatements: logStatements,
      setup: configureCashFlowFileSqlite,
    );
  }
}
