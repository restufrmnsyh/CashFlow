import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/debug_preview.dart';
import 'app_database.dart';
import 'database_exceptions.dart';
import 'owner_database_manager.dart';
import 'owner_identity.dart';

/// Active authenticated owner identity for the local database boundary.
///
/// Until M5 introduces real Supabase Auth, only debug builds with an active
/// debug preview session receive [DebugOwnerIdentity]. Profile and release
/// builds always resolve to `null` unless overridden by real auth in M5.
final activeOwnerIdentityProvider = Provider<OwnerIdentity?>((ref) {
  if (!ref.watch(debugPreviewEnabledProvider)) {
    return null;
  }
  if (ref.watch(debugSessionProvider) != DebugSession.preview) {
    return null;
  }
  return DebugOwnerIdentity.resolve(ref.watch(appBuildModeProvider));
});

/// Injectable factory controlling how owner-scoped [AppDatabase] handles are
/// created (app-private storage in production; in-memory/file-backed in tests).
final ownerDatabaseFactoryProvider = Provider<OwnerDatabaseFactory>(
  (ref) => const AppPrivateOwnerDatabaseFactory(),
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
  final database = factory.open(owner);
  ref.onDispose(() {
    unawaited(database.close());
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
