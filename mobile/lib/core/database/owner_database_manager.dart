import 'dart:io';

import 'app_database.dart';
import 'database_exceptions.dart';
import 'owner_identity.dart';

/// Abstraction for constructing an isolated [AppDatabase] for a validated owner.
abstract interface class OwnerDatabaseFactory {
  AppDatabase open(OwnerIdentity owner);
}

/// Production factory storing each owner's SQLite file in application-private
/// storage (`getApplicationSupportDirectory()/cashflow_owners/`).
final class AppPrivateOwnerDatabaseFactory implements OwnerDatabaseFactory {
  const AppPrivateOwnerDatabaseFactory({
    this.baseDirectoryProvider,
    this.tempDirectoryPath,
  });

  final Future<Directory> Function()? baseDirectoryProvider;
  final Future<String?> Function()? tempDirectoryPath;

  @override
  AppDatabase open(OwnerIdentity owner) => AppDatabase.openForOwner(
    owner,
    baseDirectoryProvider: baseDirectoryProvider,
    tempDirectoryPath: tempDirectoryPath,
  );
}

/// File-backed factory rooted at an explicit directory, intended for
/// persistence, reopen, and owner-isolation tests.
final class FileOwnerDatabaseFactory implements OwnerDatabaseFactory {
  const FileOwnerDatabaseFactory(
    this.rootDirectory, {
    this.inBackground = false,
    this.logStatements = false,
  });

  final Directory rootDirectory;
  final bool inBackground;
  final bool logStatements;

  @override
  AppDatabase open(OwnerIdentity owner) => AppDatabase.forFile(
    owner: owner,
    rootDir: rootDirectory,
    inBackground: inBackground,
    logStatements: logStatements,
  );
}

/// In-memory factory creating an isolated SQLite database per [open] call.
final class InMemoryOwnerDatabaseFactory implements OwnerDatabaseFactory {
  const InMemoryOwnerDatabaseFactory({this.logStatements = false});

  final bool logStatements;

  @override
  AppDatabase open(OwnerIdentity owner) =>
      AppDatabase.inMemory(owner: owner, logStatements: logStatements);
}

/// Manages single-active-owner [AppDatabase] lifecycle and safe account switch.
///
/// Guarantees that at most one owner database handle is active at a time,
/// always closes and awaits the previous handle before opening a new owner,
/// and refuses raw unvalidated owner identifiers.
final class OwnerDatabaseManager {
  OwnerDatabaseManager(this._factory);

  final OwnerDatabaseFactory _factory;
  AppDatabase? _current;
  bool _disposed = false;
  Future<void> _lifecycleQueue = Future.value();

  /// Currently open database handle, or `null` when signed out / closed.
  AppDatabase? get currentDatabase => _current;

  /// Currently bound owner identity, or `null` when no database is open.
  OwnerIdentity? get currentOwner => _current?.owner;

  Future<T> _serialize<T>(Future<T> Function() action) {
    final next = _lifecycleQueue.then((_) => action());
    _lifecycleQueue = next.then((_) {}, onError: (Object _) {});
    return next;
  }

  /// Opens the database for [rawUserId] after validating canonical UUID format.
  ///
  /// If the same owner is already open and not closed, returns the existing
  /// handle. If a different owner is currently open, closes and awaits it first.
  Future<AppDatabase> openForUserId(String rawUserId) =>
      openForOwner(OwnerIdentity.parse(rawUserId));

  /// Opens the database for a validated [owner], closing any prior owner handle.
  Future<AppDatabase> openForOwner(OwnerIdentity owner) => _serialize(() async {
    if (_disposed) {
      throw const DatabaseLifecycleException(
        'OwnerDatabaseManager sudah di-dispose.',
      );
    }
    final existing = _current;
    if (existing != null && !existing.isClosed && existing.owner == owner) {
      return existing;
    }
    await _closeCurrentInternal();
    final opened = _factory.open(owner);
    _current = opened;
    return opened;
  });

  /// Safely closes the currently active database handle if one is open.
  Future<void> closeCurrent() => _serialize(_closeCurrentInternal);

  Future<void> _closeCurrentInternal() async {
    final existing = _current;
    _current = null;
    if (existing != null && !existing.isClosed) {
      await existing.close();
    }
  }

  /// Permanently closes any active database and prevents further opens.
  Future<void> dispose() => _serialize(() async {
    _disposed = true;
    await _closeCurrentInternal();
  });
}
