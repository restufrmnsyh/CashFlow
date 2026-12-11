import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_models.dart';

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
              resetOnError: true,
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

  static String sessionKeyForUrl(Uri url) {
    final hostPrefix = url.host.split('.').first;
    final sanitized = hostPrefix.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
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
  SecureGotrueAsyncStorage({required this.store});

  final SecureKeyValueStore store;

  static const String _prefix = 'cashflow_pkce_';

  @override
  Future<String?> getItem({required String key}) => store.read('$_prefix$key');

  @override
  Future<void> setItem({required String key, required String value}) =>
      store.write('$_prefix$key', value);

  @override
  Future<void> removeItem({required String key}) =>
      store.delete('$_prefix$key');
}

/// Persists CashFlow-owned auth lifecycle metadata in encrypted secure storage:
/// - Fail-closed [RecoveryContext]
/// - Last verified [ReturningOwnerRecord] for offline returning-owner checks
/// - Pending PKCE flow flag for callback validation
final class AuthMetadataStore {
  const AuthMetadataStore(this._store);

  final SecureKeyValueStore _store;

  static const String _recoveryContextKey = 'cashflow_auth_recovery_context_v1';
  static const String _returningOwnerKey = 'cashflow_auth_returning_owner_v1';
  static const String _pendingPkceKey = 'cashflow_auth_pending_pkce_v1';

  Future<RecoveryContext?> readRecoveryContext() async {
    final raw = await _store.read(_recoveryContextKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return RecoveryContext.tryFromJson(decoded);
    } on Object {
      return null;
    }
  }

  Future<void> writeRecoveryContext(RecoveryContext context) =>
      _store.write(_recoveryContextKey, jsonEncode(context.toJson()));

  Future<void> clearRecoveryContext() => _store.delete(_recoveryContextKey);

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
