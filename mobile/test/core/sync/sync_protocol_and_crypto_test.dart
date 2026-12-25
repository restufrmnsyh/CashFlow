import 'dart:io';

import 'package:cashflow/app/build_mode.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/constants/cashflow_constants.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_crypto.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('M6A.1 Cross-runtime canonical JSON & FIPS 180-4 SHA-256', () {
    test('matches NIST FIPS 180-4 SHA-256 test vectors exactly', () {
      expect(
        sha256Utf8Hex(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Utf8Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      // NIST FIPS 180-4 56-byte multi-block boundary vector (exact 64-byte wrap)
      expect(
        sha256Utf8Hex(
          'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
      // 55-byte (single block exact fit) & 64-byte (full block + padding block)
      expect(
        sha256Utf8Hex('a' * 55),
        '9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318',
      );
      expect(
        sha256Utf8Hex('a' * 64),
        'ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb',
      );
      expect(
        computeCanonicalJsonSha256(<String, Object?>{}),
        '44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a',
      );
    });

    test('sorts keys by UTF-8 byte order (COLLATE "C") matching PG 17 golden vector', () {
      final input = <String, Object?>{
        'z': 1,
        'aa': 2,
        'id': 'u',
        'accounting_timezone': 'Asia/Jakarta',
      };
      expect(
        encodeSyncCanonicalJson(input),
        '{"aa":2,"accounting_timezone":"Asia/Jakarta","id":"u","z":1}',
      );
    });

    test('matches PG 17 golden vector for Indonesian Unicode, escapes, emoji, and integer boundaries', () {
      final input = <String, Object?>{
        'note': 'Makan siang "Soto" \\ Rp35.000\nBaris 2\tOK 💸',
        'max': kMaxIndividualAmount,
        'zero': 0,
        'empty': '',
        'nil': null,
        'flag': false,
      };
      expect(
        encodeSyncCanonicalJson(input),
        '{"empty":"","flag":false,"max":1000000000000,"nil":null,"note":"Makan siang \\"Soto\\" \\\\ Rp35.000\\nBaris 2\\tOK 💸","zero":0}',
      );
    });

    test('produces identical hash regardless of input map key order', () {
      const ownerId = '11111111-1111-4111-8111-111111111111';
      const entityId = 'a1000001-0000-4000-8000-000000000001';
      final p1 = <String, Object?>{
        'type': 'cash',
        'opened_on': '2026-10-01',
        'name': 'Tunai',
        'initial_balance': 500000,
        'id': entityId,
        'icon_key': 'cash',
        'deleted_at': null,
        'color_key': 'indigo',
        'archived_at': null,
      };
      final p2 = <String, Object?>{
        'archived_at': null,
        'color_key': 'indigo',
        'deleted_at': null,
        'icon_key': 'cash',
        'id': entityId,
        'initial_balance': 500000,
        'name': 'Tunai',
        'opened_on': '2026-10-01',
        'type': 'cash',
      };
      final h1 = computeSyncOperationHash(
        entityType: SyncEntityTypeValues.wallets,
        entityId: entityId,
        action: OutboxActionValues.create,
        baseVersion: 0,
        localRevision: 1,
        payload: p1,
      );
      final h2 = computeSyncOperationHash(
        entityType: SyncEntityTypeValues.wallets,
        entityId: entityId,
        action: OutboxActionValues.create,
        baseVersion: 0,
        localRevision: 1,
        payload: p2,
      );
      expect(h1, equals(h2));
      expect(isValidSyncPayloadHash(h1), isTrue);

      final env = SyncOperationEnvelope(
        protocolVersion: kSyncProtocolVersion,
        operationId: 'a0000001-0000-4000-8000-000000000001',
        ownerId: ownerId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: entityId,
        action: OutboxActionValues.create,
        baseVersion: 0,
        localRevision: 1,
        payload: p2,
        payloadHash: h1,
      );
      expect(env.toWireJson()['protocol_version'], kSyncProtocolVersion);
    });

    test('rejects floating-point values and NUL bytes in canonical JSON', () {
      expect(
        () => encodeSyncCanonicalJson(<String, Object?>{'amount': 35000.5}),
        throwsArgumentError,
      );
      expect(
        () => encodeSyncCanonicalJson(<String, Object?>{'note': 'bad\u0000x'}),
        throwsArgumentError,
      );
    });

    test('rejects unsupported protocol version, unknown actions, invalid accept_remote baseVersion, duplicate/unsorted STS wallet_ids, and mismatched receipts', () {
      const ownerId = '11111111-1111-4111-8111-111111111111';
      const opId = 'a0000001-0000-4000-8000-000000000001';
      const entityId = 'a7000001-0000-4000-8000-000000000001';
      final validHash = sha256Utf8Hex('placeholder');

      expect(
        () => SyncOperationEnvelope(
          protocolVersion: 99,
          operationId: opId,
          ownerId: ownerId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: entityId,
          action: OutboxActionValues.create,
          baseVersion: 0,
          localRevision: 1,
          payload: <String, Object?>{'id': entityId},
          payloadHash: validHash,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );

      expect(
        () => SyncOperationEnvelope(
          protocolVersion: kSyncProtocolVersion,
          operationId: opId,
          ownerId: ownerId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: entityId,
          action: 'upsert',
          baseVersion: 1,
          localRevision: 2,
          payload: <String, Object?>{'id': entityId},
          payloadHash: validHash,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );

      expect(
        () => SyncOperationEnvelope(
          protocolVersion: kSyncProtocolVersion,
          operationId: opId,
          ownerId: ownerId,
          entityType: SyncEntityTypeValues.wallets,
          entityId: entityId,
          action: OutboxActionValues.acceptRemote,
          baseVersion: 0,
          localRevision: 2,
          payload: <String, Object?>{'id': entityId},
          payloadHash: validHash,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );

      final acceptEnv = SyncOperationEnvelope(
        protocolVersion: kSyncProtocolVersion,
        operationId: opId,
        ownerId: ownerId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: entityId,
        action: OutboxActionValues.acceptRemote,
        baseVersion: 1,
        localRevision: 2,
        payload: <String, Object?>{'id': entityId},
        payloadHash: validHash,
      );
      final acceptReceipt = SyncPushReceipt.parseAndVerify(
        rawJson: <String, Object?>{
          'protocol_version': 1,
          'outcome': 'accepted',
          'operation_id': opId,
          'entity_type': SyncEntityTypeValues.wallets,
          'entity_id': entityId,
          'payload_hash': validHash,
          'server_version': 1,
          'seq': null,
          'server_snapshot': <String, Object?>{'id': entityId, 'version': 1},
        },
        expected: acceptEnv,
      );
      expect(acceptReceipt.outcome, SyncPushOutcome.accepted);
      expect(acceptReceipt.seq, isNull);
      expect(
        () => SyncPushReceipt.parseAndVerify(
          rawJson: <String, Object?>{
            'protocol_version': 1,
            'outcome': 'accepted',
            'operation_id': opId,
            'entity_type': SyncEntityTypeValues.wallets,
            'entity_id': entityId,
            'payload_hash': validHash,
            'server_version': 1,
            'seq': 1,
            'server_snapshot': <String, Object?>{'id': entityId, 'version': 1},
          },
          expected: acceptEnv,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );

      // Duplicate wallet_ids rejected
      expect(
        () => parseAndValidateSyncPayload(
          entityType: SyncEntityTypeValues.safeToSpendConfigs,
          entityId: entityId,
          rawPayloadJson:
              '{"id":"$entityId","wallet_ids":["a1000001-0000-4000-8000-000000000001","a1000001-0000-4000-8000-000000000001"]}',
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );

      // Receipt verification fails closed on mismatched hash / unknown protocol
      final env = SyncOperationEnvelope(
        protocolVersion: kSyncProtocolVersion,
        operationId: opId,
        ownerId: ownerId,
        entityType: SyncEntityTypeValues.wallets,
        entityId: entityId,
        action: OutboxActionValues.create,
        baseVersion: 0,
        localRevision: 1,
        payload: <String, Object?>{'id': entityId},
        payloadHash: validHash,
      );

      expect(
        () => SyncPushReceipt.parseAndVerify(
          rawJson: <String, Object?>{
            'protocol_version': 2,
            'outcome': 'accepted',
            'operation_id': opId,
            'entity_type': SyncEntityTypeValues.wallets,
            'entity_id': entityId,
            'payload_hash': validHash,
            'server_version': 1,
            'seq': 1,
            'server_snapshot': <String, Object?>{'id': entityId, 'version': 1},
          },
          expected: env,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );

      expect(
        () => SyncPushReceipt.parseAndVerify(
          rawJson: <String, Object?>{
            'protocol_version': 1,
            'outcome': 'accepted',
            'operation_id': opId,
            'entity_type': SyncEntityTypeValues.wallets,
            'entity_id': entityId,
            'payload_hash': sha256Utf8Hex('tampered'),
            'server_version': 1,
            'seq': 1,
            'server_snapshot': <String, Object?>{'id': entityId, 'version': 1},
          },
          expected: env,
        ),
        throwsA(isA<SyncProtocolFailure>()),
      );
    });
  });

  group('M6A Rollout Policy & Exponential Backoff Full Jitter', () {
    test('SyncPushPolicy enforces Option A release+staging gating and unconditionally denies production and release+local', () {
      final owner = OwnerIdentity.parse('11111111-1111-4111-8111-111111111111');
      final otherOwner = OwnerIdentity.parse(
        '22222222-2222-4222-8222-222222222222',
      );
      final permissive = SyncPushPolicy(
        enableLocalPush: true,
        enableStagingPush: true,
        authorizedStagingOwnerIds: <String>{owner.userId},
      );

      // 1. release + local is ALWAYS denied even with enableLocalPush=true
      expect(
        permissive
            .evaluate(
              buildMode: AppBuildMode.release,
              environment: CashFlowEnvironment.local,
              owner: owner,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.releaseBuildDisabled,
      );

      // 2. production is ALWAYS denied in both debug and release even with flags set
      for (final mode in [AppBuildMode.debug, AppBuildMode.release]) {
        expect(
          permissive
              .evaluate(
                buildMode: mode,
                environment: CashFlowEnvironment.production,
                owner: owner,
                isDebugPreview: false,
                isOnlineAuthenticated: true,
                hasValidSupabaseConfig: true,
              )
              .blockReason,
          SyncPushBlockReason.productionDisabled,
        );
      }

      // 3. release + staging + explicit flag + authorized owner -> ALLOWED
      final releaseStagingOk = permissive.evaluate(
        buildMode: AppBuildMode.release,
        environment: CashFlowEnvironment.staging,
        owner: owner,
        isDebugPreview: false,
        isOnlineAuthenticated: true,
        hasValidSupabaseConfig: true,
      );
      expect(releaseStagingOk.isAuthorized, isTrue);

      // 4. release + staging + unauthorized owner -> DENIED
      expect(
        permissive
            .evaluate(
              buildMode: AppBuildMode.release,
              environment: CashFlowEnvironment.staging,
              owner: otherOwner,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.featureFlagDisabled,
      );

      // 5. release + staging + missing flag (or default policy) -> DENIED
      final unflaggedStaging = SyncPushPolicy(
        enableStagingPush: false,
        authorizedStagingOwnerIds: <String>{owner.userId},
      );
      expect(
        unflaggedStaging
            .evaluate(
              buildMode: AppBuildMode.release,
              environment: CashFlowEnvironment.staging,
              owner: owner,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.featureFlagDisabled,
      );

      // 6. Default policy (and fromEnvironment without defines) fails closed
      const defaultPolicy = SyncPushPolicy();
      expect(
        defaultPolicy
            .evaluate(
              buildMode: AppBuildMode.debug,
              environment: CashFlowEnvironment.local,
              owner: owner,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.featureFlagDisabled,
      );
      final envReleaseDefault = SyncPushPolicy.fromEnvironment(
        buildMode: AppBuildMode.release,
      );
      expect(envReleaseDefault.enableLocalPush, isFalse);
      expect(envReleaseDefault.enableStagingPush, isFalse);
      expect(envReleaseDefault.authorizedStagingOwnerIds, isEmpty);

      // 7. Debug preview is always denied even on staging release candidate
      expect(
        permissive
            .evaluate(
              buildMode: AppBuildMode.release,
              environment: CashFlowEnvironment.staging,
              owner: owner,
              isDebugPreview: true,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .blockReason,
        SyncPushBlockReason.debugPreviewDisabled,
      );

      // 8. Opted-in local online authenticated owner in debug is authorized
      expect(
        permissive
            .evaluate(
              buildMode: AppBuildMode.debug,
              environment: CashFlowEnvironment.local,
              owner: owner,
              isDebugPreview: false,
              isOnlineAuthenticated: true,
              hasValidSupabaseConfig: true,
            )
            .isAuthorized,
        isTrue,
      );
    });

    test('SyncBackoffCalculator enforces random[0, min(300s, 2s * 2^attempt)] and Retry-After', () {
      final maxJitter = SyncBackoffCalculator(nextRandomDouble: () => 1.0);
      final halfJitter = SyncBackoffCalculator(nextRandomDouble: () => 0.5);
      final zeroJitter = SyncBackoffCalculator(nextRandomDouble: () => 0.0);

      expect(maxJitter.computeDelay(attempt: 0), const Duration(seconds: 2));
      expect(maxJitter.computeDelay(attempt: 1), const Duration(seconds: 4));
      expect(maxJitter.computeDelay(attempt: 2), const Duration(seconds: 8));
      expect(maxJitter.computeDelay(attempt: 7), const Duration(seconds: 256));
      expect(maxJitter.computeDelay(attempt: 8), const Duration(seconds: 300));
      expect(maxJitter.computeDelay(attempt: 50), const Duration(seconds: 300));
      expect(halfJitter.computeDelay(attempt: 2), const Duration(seconds: 4));
      expect(zeroJitter.computeDelay(attempt: 5), Duration.zero);

      // Retry-After overrides exponential backoff and clamps safely
      expect(
        zeroJitter.computeDelay(
          attempt: 0,
          retryAfter: const Duration(seconds: 17),
        ),
        const Duration(seconds: 17),
      );
      expect(
        SupabaseSyncPushTransport.parseRetryAfterHeader('42'),
        const Duration(seconds: 42),
      );
      final nowUtc = DateTime.utc(2026, 12, 16, 4, 0, 0);
      final target = HttpDate.format(nowUtc.add(const Duration(seconds: 90)));
      expect(
        SupabaseSyncPushTransport.parseRetryAfterHeader(target, nowUtc: nowUtc),
        const Duration(seconds: 90),
      );
    });
  });
}
