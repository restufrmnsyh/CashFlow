import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/supabase_config.dart';
import '../domain/auth_failure.dart';

import '../domain/auth_models.dart';

/// Resolves an environment/host storage namespace so production auth metadata,
/// PKCE verifiers, and termination barriers can never read or collide with
/// staging or local state (and never auto-delete or migrate staging state).
String authStorageNamespaceForConfig(SupabaseConfigResolution resolution) {
  if (resolution is SupabaseConfigReady) {
    if (resolution.config.environment == CashFlowEnvironment.production) {
      return SecureSupabaseLocalStorage.hostPrefixForUrl(resolution.config.url);
    }
    return '';
  }
  if (resolution.environment == CashFlowEnvironment.production) {
    return 'production';
  }
  return '';
}

/// Platform-backed encrypted key-value storage abstraction for auth tokens,
/// PKCE verifiers, fail-closed recovery guards, and returning-owner metadata.
abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android Keystore / platform secure storage backed by `flutter_secure_storage`.
///
/// Uses AES-GCM data encryption with Android KeyStore RSA-OAEP key wrapping
/// (`API 23+`) instead of plaintext `SharedPreferences`.
final class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  FlutterSecureKeyValueStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(
              resetOnError: false,
              storageNamespace: 'cashflow_auth_secure',
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Deterministic in-memory secure storage for automated unit and widget tests.
final class InMemorySecureKeyValueStore implements SecureKeyValueStore {
  InMemorySecureKeyValueStore([Map<String, String>? initial])
    : _entries = Map<String, String>.from(initial ?? const {});

  final Map<String, String> _entries;
  bool failRead = false;
  bool failWrite = false;

  Map<String, String> get snapshot =>
      Map<String, String>.unmodifiable(_entries);

  @override
  Future<String?> read(String key) async {
    if (failRead) {
      throw StateError('Simulated secure storage read failure.');
    }
    return _entries[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) {
      throw StateError('Simulated secure storage write failure.');
    }
    _entries[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failWrite) {
      throw StateError('Simulated secure storage delete failure.');
    }
    _entries.remove(key);
  }
}

/// Supabase [LocalStorage] adapter backed by [SecureKeyValueStore].
///
/// Replaces `supabase_flutter`'s default plaintext `SharedPreferencesLocalStorage`
/// so access/refresh tokens are encrypted at rest on Android.
final class SecureSupabaseLocalStorage extends LocalStorage {
  const SecureSupabaseLocalStorage({
    required this.store,
    required this.persistSessionKey,
  });

  final SecureKeyValueStore store;
  final String persistSessionKey;

  static String hostPrefixForUrl(Uri url) {
    final hostPrefix = url.host.split('.').first;
    return hostPrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
  }

  static String sessionKeyForUrl(Uri url) {
    final sanitized = hostPrefixForUrl(url);
    return 'cashflow_sb_${sanitized}_auth_session';
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    final raw = await store.read(persistSessionKey);
    return raw != null && raw.isNotEmpty;
  }

  @override
  Future<String?> accessToken() => store.read(persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      store.write(persistSessionKey, persistSessionString);

  @override
  Future<void> removePersistedSession() => store.delete(persistSessionKey);
}

/// Supabase PKCE [GotrueAsyncStorage] adapter backed by [SecureKeyValueStore].
final class SecureGotrueAsyncStorage extends GotrueAsyncStorage {
  SecureGotrueAsyncStorage({required this.store, this.keyNamespace = ''});

  final SecureKeyValueStore store;
  final String keyNamespace;

  String get _prefix => keyNamespace.isEmpty
      ? 'cashflow_pkce_'
      : 'cashflow_pkce_${keyNamespace}_';

  // The verifier key used by the pinned GoTrue SDK's signOut and PKCE flow.
  static const _verifierKey = 'supabase.auth.token-code-verifier';

  Future<bool> clearVerifier() async {
    await removeItem(key: _verifierKey);
    return await getItem(key: _verifierKey) == null;
  }

  @override
  Future<String?> getItem({required String key}) => store.read('$_prefix$key');

  @override
  Future<void> setItem({required String key, required String value}) =>
      store.write('$_prefix$key', value);

  @override
  Future<void> removeItem({required String key}) =>
      store.delete('$_prefix$key');
}

/// An independent, non-sensitive device flag. It outlives a failed
/// Keystore read/write and is cleared only after verified session cleanup.
class AuthTerminationBarrier {
  AuthTerminationBarrier(this._preferences, {String keyNamespace = ''})
    : _key = keyForNamespace(keyNamespace);

  final String _key;
  final SharedPreferencesAsync _preferences;

  static String keyForNamespace(String keyNamespace) => keyNamespace.isEmpty
      ? 'cashflow.auth.termination_pending'
      : 'cashflow.auth.$keyNamespace.termination_pending';

  Future<bool> isActive() async => await _preferences.getBool(_key) ?? false;
  Future<void> activate() => _preferences.setBool(_key, true);
  Future<void> clear() => _preferences.remove(_key);
}

sealed class StoredAuthLifecycle {
  const StoredAuthLifecycle();
}

final class NoStoredAuthLifecycle extends StoredAuthLifecycle {
  const NoStoredAuthLifecycle();
}

final class StoredNormalSession extends StoredAuthLifecycle {
  const StoredNormalSession(this.userId);
  final String userId;
}

final class StoredRecoverySession extends StoredAuthLifecycle {
  const StoredRecoverySession(this.context);
  final RecoveryContext context;
}

final class StoredSessionTermination extends StoredAuthLifecycle {
  const StoredSessionTermination();
}

/// Persists CashFlow-owned auth lifecycle metadata in encrypted secure storage:
/// - Fail-closed [RecoveryContext]
/// - Last verified [ReturningOwnerRecord] for offline returning-owner checks
/// - Pending PKCE flow flag for callback validation
final class AuthMetadataStore {
  const AuthMetadataStore(this._store, {this.keyNamespace = ''});

  final SecureKeyValueStore _store;
  final String keyNamespace;

  String get _recoveryContextKey => keyNamespace.isEmpty
      ? 'cashflow_auth_recovery_context_v1'
      : 'cashflow_auth_${keyNamespace}_recovery_context_v1';
  String get _returningOwnerKey => keyNamespace.isEmpty
      ? 'cashflow_auth_returning_owner_v1'
      : 'cashflow_auth_${keyNamespace}_returning_owner_v1';
  String get _pendingPkceKey => keyNamespace.isEmpty
      ? 'cashflow_auth_pending_pkce_v1'
      : 'cashflow_auth_${keyNamespace}_pending_pkce_v1';

  Future<StoredAuthLifecycle> readLifecycle() async {
    try {
      final raw = await _store.read(_recoveryContextKey);
      if (raw == null) return const NoStoredAuthLifecycle();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const AuthStorageFailure();
      }
      switch (decoded['kind']) {
        case 'normal':
          final userId = decoded['user_id'];
          if (userId is String && userId.isNotEmpty) {
            return StoredNormalSession(userId);
          }
        case 'terminating':
          return const StoredSessionTermination();
        case 'recovery':
        case null: // Existing M5B recovery records had no kind field.
          final recovery = RecoveryContext.tryFromJson(decoded);
          if (recovery != null &&
              (recovery.verified == (recovery.userId?.isNotEmpty ?? false))) {
            return StoredRecoverySession(recovery);
          }
      }
      throw const AuthStorageFailure();
    } on Object {
      throw const AuthStorageFailure();
    }
  }

  Future<RecoveryContext?> readRecoveryContext() async =>
      switch (await readLifecycle()) {
        StoredRecoverySession(:final context) => context,
        _ => null,
      };

  Future<void> writeRecoveryContext(RecoveryContext context) => _store.write(
    _recoveryContextKey,
    jsonEncode({...context.toJson(), 'kind': 'recovery'}),
  );

  Future<void> writeNormalSession(String userId) => _store.write(
    _recoveryContextKey,
    jsonEncode({'kind': 'normal', 'user_id': userId}),
  );

  Future<void> writeSessionTermination() =>
      _store.write(_recoveryContextKey, '{"kind":"terminating"}');

  Future<void> clearSessionLifecycle() => _store.delete(_recoveryContextKey);

  Future<ReturningOwnerRecord?> readReturningOwner() async {
    final raw = await _store.read(_returningOwnerKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return ReturningOwnerRecord.tryFromJson(decoded);
    } on Object {
      return null;
    }
  }

  Future<void> writeReturningOwner(ReturningOwnerRecord record) =>
      _store.write(_returningOwnerKey, jsonEncode(record.toJson()));

  Future<void> clearReturningOwner() => _store.delete(_returningOwnerKey);

  Future<bool> readPendingPkceFlow() async {
    final raw = await _store.read(_pendingPkceKey);
    return raw == 'true';
  }

  Future<void> setPendingPkceFlow(bool value) async {
    if (value) {
      await _store.write(_pendingPkceKey, 'true');
    } else {
      await _store.delete(_pendingPkceKey);
    }
  }
}
