import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_controllers.dart';
import 'app_database.dart';
import 'database_exceptions.dart';
import 'owner_database_manager.dart';
import 'owner_identity.dart';

/// Active authenticated owner identity for the local database boundary.
///
/// Resolves strictly from [authControllerProvider]:
/// - Real authenticated Supabase sessions expose their validated canonical UUID
///   only in non-recovery active owner states (`authenticated`,
///   `sessionRefreshPending`, `offlineReturningOwner`).
/// - Debug preview fallback is compile-time gated to debug mode without real
///   Supabase configuration and is permanently unavailable in profile/release.
final activeOwnerIdentityProvider = Provider<OwnerIdentity?>(
  (ref) => ref.watch(authControllerProvider).activeOwner,
);

/// Injectable factory controlling how owner-scoped [AppDatabase] handles are
/// created (app-private storage in production; in-memory/file-backed in tests).
final ownerDatabaseFactoryProvider = Provider<OwnerDatabaseFactory>(
  (ref) => const AppPrivateOwnerDatabaseFactory(),
);

/// Leaf lifecycle tracker allowing [AuthController] to deterministically await
/// closure of the active [AppDatabase] during logout or account switch without
/// introducing a circular Riverpod provider dependency.
final class ActiveDatabaseTracker {
  AppDatabase? _active;
  void Function()? _onActiveClosed;
  Future<void>? _pendingClose;

  AppDatabase? get activeDatabase => _active;

  void attach(AppDatabase database, {void Function()? onClosed}) {
    _active = database;
    _onActiveClosed = onClosed;
  }

  void trackDisposalClose(AppDatabase database, Future<void> closeFuture) {
    if (identical(_active, database)) {
      _active = null;
      _onActiveClosed = null;
    }
    _pendingClose = closeFuture;
  }

  Future<void> closeActive() async {
    final current = _active;
    final onClosed = _onActiveClosed;
    _active = null;
    _onActiveClosed = null;
    if (current != null) {
      await current.close();
      onClosed?.call();
    }
    final pending = _pendingClose;
    if (pending != null) {
      await pending;
      if (identical(_pendingClose, pending)) {
        _pendingClose = null;
      }
    }
  }
}

/// Leaf provider tracking the currently open owner [AppDatabase] handle.
final activeDatabaseTrackerProvider = Provider<ActiveDatabaseTracker>(
  (ref) => ActiveDatabaseTracker(),
);

/// Active owner-scoped [AppDatabase] handle, or `null` when no valid owner
/// identity is present.
///
/// Never opens a database without a validated [OwnerIdentity]. Automatically
/// closes the database when the owner changes or the [ProviderContainer] is
/// disposed.
final ownerDatabaseProvider = Provider<AppDatabase?>((ref) {
  final owner = ref.watch(activeOwnerIdentityProvider);
  if (owner == null) {
    return null;
  }
  final factory = ref.watch(ownerDatabaseFactoryProvider);
  final tracker = ref.read(activeDatabaseTrackerProvider);
  final database = factory.open(owner);
  var disposed = false;
  tracker.attach(
    database,
    onClosed: () {
      if (!disposed) {
        ref.invalidateSelf();
      }
    },
  );
  ref.onDispose(() {
    disposed = true;
    final closeFuture = database.close();
    tracker.trackDisposalClose(database, closeFuture);
    unawaited(closeFuture);
  });
  return database;
});

/// Non-null active owner database for authenticated scopes.
///
/// Throws [DatabaseLifecycleException] if accessed without a valid owner
/// identity rather than opening an unowned or shared database.
final requiredOwnerDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = ref.watch(ownerDatabaseProvider);
  if (database == null) {
    throw const DatabaseLifecycleException(
      'Tidak dapat membuka database lokal tanpa identitas pemilik yang valid.',
    );
  }
  return database;
});
