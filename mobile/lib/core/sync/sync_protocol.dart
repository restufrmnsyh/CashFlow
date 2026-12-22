import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../constants/cashflow_constants.dart';
import 'sync_crypto.dart';

/// Current M6A versioned synchronization wire protocol version.
const int kSyncProtocolVersion = 1;

/// Supported M6A mutation actions.
const List<String> kM6aPushActions = <String>[
  OutboxActionValues.create,
  OutboxActionValues.update,
  OutboxActionValues.delete,
];

/// Supported M6A–M6C push RPC actions (including idempotent `accept_remote`).
const List<String> kSyncPushActions = <String>[
  OutboxActionValues.create,
  OutboxActionValues.update,
  OutboxActionValues.delete,
  OutboxActionValues.acceptRemote,
];

final RegExp _sha256HexPattern = RegExp(r'^[0-9a-f]{64}$');

/// Returns `true` iff [value] is a canonical 64-char lowercase hex SHA-256.
bool isValidSyncPayloadHash(String value) =>
    value.length == 64 && _sha256HexPattern.hasMatch(value);

/// Builds the canonical envelope core hashed by both Dart and PostgreSQL 17
/// (`cashflow_sync.sha256_canonical`).
Map<String, Object?> buildSyncEnvelopeCore({
  required int protocolVersion,
  required String entityType,
  required String entityId,
  required String action,
  required int baseVersion,
  required int localRevision,
  required Map<String, Object?> payload,
}) => <String, Object?>{
  'action': action,
  'base_version': baseVersion,
  'entity_id': entityId,
  'entity_type': entityType,
  'local_revision': localRevision,
  'payload': payload,
  'protocol_version': protocolVersion,
};

/// Computes the deterministic cross-runtime SHA-256 hash for a sealed push
/// operation envelope.
String computeSyncOperationHash({
  required String entityType,
  required String entityId,
  required String action,
  required int baseVersion,
  required int localRevision,
  required Map<String, Object?> payload,
  int protocolVersion = kSyncProtocolVersion,
}) {
  final core = buildSyncEnvelopeCore(
    protocolVersion: protocolVersion,
    entityType: entityType,
    entityId: entityId,
    action: action,
    baseVersion: baseVersion,
    localRevision: localRevision,
    payload: payload,
  );
  return computeCanonicalJsonSha256(core);
}

/// Validates and normalizes a domain payload JSON string before sealing.
///
/// Ensures no floating-point numbers appear anywhere in the payload and that
/// `safe_to_spend_configs.wallet_ids` is strictly sorted ascending without
/// duplicates.
Map<String, Object?> parseAndValidateSyncPayload({
  required String entityType,
  required String entityId,
  required String rawPayloadJson,
}) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(rawPayloadJson);
  } on Object catch (error) {
    throw SyncProtocolFailure('Payload outbox bukan JSON valid.', error);
  }
  if (decoded is! Map) {
    throw const SyncProtocolFailure('Payload outbox harus berupa objek JSON.');
  }
  final normalized = _normalizeJsonObject(decoded);
  if (normalized['id'] != entityId) {
    throw const SyncProtocolFailure(
      'ID entitas pada payload outbox tidak cocok dengan amplop operasi.',
    );
  }
  if (normalized.containsKey('user_id')) {
    throw const SyncProtocolFailure(
      'Payload outbox tidak boleh membawa field user_id.',
    );
  }
  if (entityType == SyncEntityTypeValues.safeToSpendConfigs) {
    final rawWallets = normalized['wallet_ids'];
    if (rawWallets is! List) {
      throw const SyncProtocolFailure(
        'safe_to_spend_configs.wallet_ids harus berupa array UUID.',
      );
    }
    final walletIds = <String>[];
    for (final item in rawWallets) {
      if (item is! String || !isValidCanonicalUuid(item)) {
        throw const SyncProtocolFailure(
          'safe_to_spend_configs.wallet_ids mengandung UUID tidak valid.',
        );
      }
      walletIds.add(item);
    }
    final sortedUnique = walletIds.toSet().toList()..sort();
    if (sortedUnique.length != walletIds.length) {
      throw const SyncProtocolFailure(
        'safe_to_spend_configs.wallet_ids tidak boleh mengandung duplikat.',
      );
    }
    normalized['wallet_ids'] = sortedUnique;
  }
  // Ensure canonical serialization succeeds (rejects any double/NUL).
  encodeSyncCanonicalJson(normalized);
  return normalized;
}

Map<String, Object?> _normalizeJsonObject(Map<dynamic, dynamic> map) {
  final result = <String, Object?>{};
  for (final entry in map.entries) {
    final key = entry.key;
    if (key is! String) {
      throw const SyncProtocolFailure('Kunci objek JSON harus berupa string.');
    }
    result[key] = _normalizeJsonValue(entry.value);
  }
  return result;
}

Object? _normalizeJsonValue(Object? value) {
  if (value == null || value is bool || value is int || value is String) {
    return value;
  }
  if (value is double) {
    throw const SyncProtocolFailure(
      'Payload sinkronisasi finansial tidak boleh mengandung angka pecahan (floating point).',
    );
  }
  if (value is List) {
    return [for (final item in value) _normalizeJsonValue(item)];
  }
  if (value is Map) {
    return _normalizeJsonObject(value);
  }
  throw SyncProtocolFailure(
    'Tipe data payload JSON tidak didukung: ${value.runtimeType}.',
  );
}

/// Immutable sealed operation envelope sent to `public.push_sync_operation`.
@immutable
final class SyncOperationEnvelope {
  SyncOperationEnvelope({
    required this.protocolVersion,
    required this.operationId,
    required this.ownerId,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.baseVersion,
    required this.localRevision,
    required Map<String, Object?> payload,
    required this.payloadHash,
  }) : payload = Map<String, Object?>.unmodifiable(payload) {
    if (protocolVersion != kSyncProtocolVersion) {
      throw SyncProtocolFailure(
        'Versi protokol sinkronisasi tidak didukung: $protocolVersion.',
      );
    }
    if (!isValidCanonicalUuid(operationId)) {
      throw const SyncProtocolFailure('operation_id harus UUID kanonis.');
    }
    if (!isValidCanonicalUuid(ownerId)) {
      throw const SyncProtocolFailure('owner_id harus UUID kanonis.');
    }
    if (!SyncEntityTypeValues.all.contains(entityType)) {
      throw SyncProtocolFailure('entity_type tidak didukung: $entityType.');
    }
    if (!isValidCanonicalUuid(entityId)) {
      throw const SyncProtocolFailure('entity_id harus UUID kanonis.');
    }
    if (!kSyncPushActions.contains(action)) {
      throw SyncProtocolFailure('action tidak didukung: $action.');
    }
    if (baseVersion < 0 ||
        localRevision < 1 ||
        (action == OutboxActionValues.acceptRemote && baseVersion < 1)) {
      throw const SyncProtocolFailure(
        'base_version atau local_revision tidak valid.',
      );
    }
    if (!isValidSyncPayloadHash(payloadHash)) {
      throw const SyncProtocolFailure('payload_hash harus 64 hex lowercase.');
    }
  }

  final int protocolVersion;
  final String operationId;
  final String ownerId;
  final String entityType;
  final String entityId;
  final String action;
  final int baseVersion;
  final int localRevision;
  final Map<String, Object?> payload;
  final String payloadHash;

  String get canonicalPayloadJson => encodeSyncCanonicalJson(payload);

  /// Wire JSON map sent as `p_envelope` to `public.push_sync_operation`.
  Map<String, Object?> toWireJson() => <String, Object?>{
    'protocol_version': protocolVersion,
    'operation_id': operationId,
    'owner_id': ownerId,
    'entity_type': entityType,
    'entity_id': entityId,
    'action': action,
    'base_version': baseVersion,
    'local_revision': localRevision,
    'payload': payload,
    'payload_hash': payloadHash,
  };
}

/// Authoritative server push outcome returned by `public.push_sync_operation`.
enum SyncPushOutcome {
  accepted('accepted'),
  conflict('conflict'),
  rejected('rejected');

  const SyncPushOutcome(this.wireName);

  final String wireName;

  static SyncPushOutcome? tryParse(Object? raw) {
    if (raw is! String) return null;
    for (final value in values) {
      if (value.wireName == raw) return value;
    }
    return null;
  }
}

/// Stable sanitized server rejection code returned when the authenticated
/// caller is not authorized in `cashflow_sync.sync_authorized_owners`.
const String kSyncOwnerNotAuthorizedReason = 'sync_owner_not_authorized';

/// Strictly validated server receipt returned by `public.push_sync_operation`.
@immutable
final class SyncPushReceipt {
  const SyncPushReceipt({
    required this.protocolVersion,
    required this.outcome,
    required this.reason,
    required this.operationId,
    required this.entityType,
    required this.entityId,
    required this.payloadHash,
    required this.serverVersion,
    required this.seq,
    required this.serverSnapshot,
    required this.existingEntityId,
    required this.committedAtMs,
  });

  final int protocolVersion;
  final SyncPushOutcome outcome;
  final String? reason;
  final String operationId;
  final String entityType;
  final String entityId;
  final String payloadHash;
  final int serverVersion;
  final int? seq;
  final Map<String, Object?>? serverSnapshot;
  final String? existingEntityId;
  final int? committedAtMs;

  bool get isServerOwnerNotAuthorized =>
      outcome == SyncPushOutcome.rejected &&
      reason == kSyncOwnerNotAuthorizedReason;

  /// Parses and strictly validates the server JSON response against [expected].
  ///
  /// Fails closed with [SyncProtocolFailure] if the server returns an unknown
  /// protocol version, malformed fields, or mismatched operation identity.
  factory SyncPushReceipt.parseAndVerify({
    required Object? rawJson,
    required SyncOperationEnvelope expected,
  }) {
    if (rawJson is! Map) {
      throw const SyncProtocolFailure(
        'Respons server sinkronisasi bukan objek JSON.',
      );
    }
    final protocolVersion = rawJson['protocol_version'];
    if (protocolVersion is! int || protocolVersion != kSyncProtocolVersion) {
      throw SyncProtocolFailure(
        'Versi protokol respons server tidak didukung: $protocolVersion.',
      );
    }
    final outcome = SyncPushOutcome.tryParse(rawJson['outcome']);
    if (outcome == null) {
      throw SyncProtocolFailure(
        'Status hasil sinkronisasi server tidak dikenal: ${rawJson['outcome']}.',
      );
    }
    final opId = rawJson['operation_id'];
    final entityType = rawJson['entity_type'];
    final entityId = rawJson['entity_id'];
    final payloadHash = rawJson['payload_hash'];
    final serverVersion = rawJson['server_version'];
    final seq = rawJson['seq'];
    final reason = rawJson['reason'];
    final existingEntityId = rawJson['existing_entity_id'];
    final committedAt = rawJson['committed_at'];
    final rawSnapshot = rawJson['server_snapshot'];

    if (opId != expected.operationId ||
        entityType != expected.entityType ||
        entityId != expected.entityId ||
        payloadHash != expected.payloadHash) {
      throw const SyncProtocolFailure(
        'Identitas operasi pada respons server tidak cocok dengan amplop terkunci.',
      );
    }
    if (serverVersion is! int || serverVersion < 0) {
      throw const SyncProtocolFailure(
        'server_version pada respons server tidak valid.',
      );
    }
    if (seq != null && (seq is! int || seq < 1)) {
      throw const SyncProtocolFailure('seq pada respons server tidak valid.');
    }
    if (reason != null && reason is! String) {
      throw const SyncProtocolFailure(
        'reason pada respons server tidak valid.',
      );
    }
    if (existingEntityId != null &&
        (existingEntityId is! String ||
            !isValidCanonicalUuid(existingEntityId))) {
      throw const SyncProtocolFailure(
        'existing_entity_id pada respons server bukan UUID kanonis.',
      );
    }
    if (committedAt != null && committedAt is! int) {
      throw const SyncProtocolFailure(
        'committed_at pada respons server harus epoch milidetik integer.',
      );
    }

    Map<String, Object?>? snapshot;
    if (rawSnapshot != null) {
      if (rawSnapshot is! Map) {
        throw const SyncProtocolFailure(
          'server_snapshot pada respons server harus berupa objek JSON.',
        );
      }
      snapshot = Map<String, Object?>.unmodifiable(
        _normalizeJsonObject(rawSnapshot),
      );
    }

    if (outcome == SyncPushOutcome.accepted) {
      final isAcceptRemote = expected.action == OutboxActionValues.acceptRemote;
      if (serverVersion < 1 ||
          snapshot == null ||
          (!isAcceptRemote && seq == null) ||
          (isAcceptRemote && seq != null)) {
        throw const SyncProtocolFailure(
          'Respons accepted server tidak lengkap (memerlukan server_version, server_snapshot, dan seq yang sesuai aksi).',
        );
      }
      if (snapshot['id'] != expected.entityId ||
          snapshot['version'] != serverVersion) {
        throw const SyncProtocolFailure(
          'Snapshot server pada respons accepted tidak konsisten dengan versi atau ID entitas.',
        );
      }
    }

    if (outcome == SyncPushOutcome.conflict) {
      final conflictReason = reason as String?;
      if (conflictReason == null ||
          !ConflictReasonValues.all.contains(conflictReason)) {
        throw SyncProtocolFailure(
          'Alasan konflik server tidak dikenal: $conflictReason.',
        );
      }
      if (conflictReason == ConflictReasonValues.unique &&
          existingEntityId == null) {
        throw const SyncProtocolFailure(
          'Konflik unique server wajib menyertakan existing_entity_id.',
        );
      }
    }

    return SyncPushReceipt(
      protocolVersion: protocolVersion,
      outcome: outcome,
      reason: reason as String?,
      operationId: opId as String,
      entityType: entityType as String,
      entityId: entityId as String,
      payloadHash: payloadHash as String,
      serverVersion: serverVersion,
      seq: seq as int?,
      serverSnapshot: snapshot,
      existingEntityId: existingEntityId as String?,
      committedAtMs: committedAt as int?,
    );
  }
}

/// Typed exception hierarchy for M6A push synchronization transport & protocol.
sealed class SyncPushException implements Exception {
  const SyncPushException(this.code, this.message, [this.cause]);

  final String code;
  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType($code: $message)';
}

/// Caller session is missing, expired, or revoked (HTTP 401/403 / `42501`).
final class SyncAuthExpiredException extends SyncPushException {
  const SyncAuthExpiredException([
    String message = 'Sesi masuk kedaluwarsa atau dicabut. Masuk ulang untuk melanjutkan unggah.',
    Object? cause,
  ]) : super('auth_expired', message, cause);
}

/// Server rate-limited the push request (HTTP 429) with optional `Retry-After`.
final class SyncRateLimitedException extends SyncPushException {
  const SyncRateLimitedException({
    this.retryAfter,
    String message =
        'Terlalu banyak permintaan sinkronisasi. Coba lagi beberapa saat lagi.',
    Object? cause,
  }) : super('rate_limited', message, cause);

  final Duration? retryAfter;
}

/// Bounded transport request timeout exceeded and socket forcibly closed.
final class SyncTimeoutException extends SyncPushException {
  const SyncTimeoutException([
    String message = 'Permintaan unggah melebihi batas waktu.',
    Object? cause,
  ]) : super('request_timeout', message, cause);
}

/// Retriable network connectivity or 5xx transient server failure.
final class SyncNetworkException extends SyncPushException {
  const SyncNetworkException([
    String message = 'Tidak dapat terhubung ke server sinkronisasi. Perubahan tetap aman di perangkat.',
    Object? cause,
  ]) : super('network_error', message, cause);
}

/// Operation was cancelled cleanly due to logout, account switch, or disposal.
final class SyncCancelledException extends SyncPushException {
  const SyncCancelledException([
    String message = 'Proses sinkronisasi dibatalkan karena perubahan sesi.',
  ]) : super('cancelled', message);
}

/// Malformed, tampered, or unsupported protocol envelope/response (fail-closed).
final class SyncServerAuthorizationException extends SyncPushException {
  const SyncServerAuthorizationException()
    : super(
        kSyncOwnerNotAuthorizedReason,
        'Pemilik akun belum diotorisasi server untuk mengambil perubahan.',
      );
}

final class SyncProtocolFailure extends SyncPushException {
  const SyncProtocolFailure(String message, [Object? cause])
    : super('protocol_error', message, cause);
}

/// Dependency cycle or impossible outbox dependency graph detected locally.
final class SyncDependencyGraphFailure extends SyncPushException {
  const SyncDependencyGraphFailure(String message, [Object? cause])
    : super('dependency_cycle', message, cause);
}
