import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/config/onboarding_bootstrap_policy.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/config/sync_push_policy.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/sync/sync_protocol.dart';
import 'package:cashflow/core/sync/sync_pull_protocol.dart';
import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/auth/presentation/auth_handoff_screen.dart';
import 'package:cashflow/features/onboarding/application/onboarding_controllers.dart';
import 'package:cashflow/features/onboarding/domain/onboarding_models.dart';
import 'package:cashflow/features/synchronization/application/sync_push_worker.dart';
import 'package:cashflow/features/synchronization/data/supabase_sync_push_transport.dart';
import 'package:cashflow/shared/widgets/buttons.dart';
import 'package:cashflow/shared/widgets/feedback.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test_support.dart';
import '../auth/auth_fake_adapter.dart';

final class _UnauthorizedProdSyncTransport
    implements SyncPushTransport, SyncPullTransport {
  int pullCalls = 0;
  int pushCalls = 0;

  @override
  Future<SyncPullPage> pullPage({
    required SyncPullRequest request,
    required SyncCancelToken cancelToken,
  }) async {
    pullCalls += 1;
    throw const SyncServerAuthorizationException();
  }

  @override
  Future<SyncPushReceipt> pushOperation({
    required SyncOperationEnvelope envelope,
    required SyncCancelToken cancelToken,
  }) async {
    pushCalls += 1;
    throw const SyncServerAuthorizationException();
  }
}

void main() {
  const prodUrl = 'https://nmxgucwxxyvhghxwdmou.supabase.co';
  const stagingUrl = 'https://ccbskebmstxblwzcgaua.supabase.co';
  const validPubKey = 'sb_publishable_M8BValidTestFixtureKey1234567890';
  final prodOwner = OwnerIdentity.parse('11111111-1111-4111-8111-111111111111');
  final stagingOwner = OwnerIdentity.parse(
    '22222222-2222-4222-8222-222222222222',
  );

  group('M8B.1 Production Configuration Matrix (fail-closed)', () {
    test('accepts pinned production HTTPS URL with valid publishable key', () {
      final res = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.release,
        rawEnvironment: 'production',
        rawUrl: prodUrl,
        rawPublishableKey: validPubKey,
      );
      expect(res, isA<SupabaseConfigReady>());
      final ready = res as SupabaseConfigReady;
      expect(ready.config.environment, CashFlowEnvironment.production);
      expect(ready.config.url.host, 'nmxgucwxxyvhghxwdmou.supabase.co');
      expect(ready.config.url.port, 443);
    });

    test('rejects missing key and missing URL in production', () {
      final missingKey = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.release,
        rawEnvironment: 'production',
        rawUrl: prodUrl,
        rawPublishableKey: '',
      );
      expect(missingKey, isA<SupabaseConfigMissing>());

      final missingUrl = SupabaseConfigResolver.resolve(
        buildMode: AppBuildMode.release,
        rawEnvironment: 'production',
        rawUrl: '',
        rawPublishableKey: validPubKey,
      );
      expect(missingUrl, isA<SupabaseConfigMissing>());
    });

    test('rejects staging host, arbitrary foreign host, HTTP, and non-443 port in production', () {
      for (final badUrl in [
        stagingUrl,
        'https://otherproject.supabase.co',
        'http://nmxgucwxxyvhghxwdmou.supabase.co',
        'https://nmxgucwxxyvhghxwdmou.supabase.co:8443',
        'https://nmxgucwxxyvhghxwdmou.supabase.co/rest/v1',
        'http://127.0.0.1:54321',
      ]) {
        final res = SupabaseConfigResolver.resolve(
          buildMode: AppBuildMode.release,
          rawEnvironment: 'production',
          rawUrl: badUrl,
          rawPublishableKey: validPubKey,
        );
        expect(
          res,
          isA<SupabaseConfigInvalid>(),
          reason: 'Expected invalid production URL for "$badUrl"',
        );
      }
    });

    test('rejects secret keys, legacy JWTs, and placeholder keys', () {
      for (final badKey in [
        'sb_secret_super_dangerous_key_1234567890123456',
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.sig',
        'sb_publishable_replace_me_1234567890123456',
        'sb_publishable_short',
      ]) {
        final res = SupabaseConfigResolver.resolve(
          buildMode: AppBuildMode.release,
          rawEnvironment: 'production',
          rawUrl: prodUrl,
          rawPublishableKey: badKey,
        );
        expect(
          res,
          isA<SupabaseConfigInvalid>(),
          reason: 'Expected invalid key rejection for "$badKey"',
        );
      }
    });
  });

  group('M8B.1 Option C Production Sync Policy & Partial-Sync Fail-Closed', () {
    final prodConfig = SupabaseConfigResolver.resolve(
      buildMode: AppBuildMode.release,
      rawEnvironment: 'production',
      rawUrl: prodUrl,
      rawPublishableKey: validPubKey,
    );

    Future<ProviderContainer> makeProdContainer({
      required SyncPushPolicy pushPolicy,
      required SyncPushPolicy pullPolicy,
      required SyncPushPolicy conflictPolicy,
      required SyncPushPolicy autoSyncPolicy,
    }) async {
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: prodOwner.userId,
          email: 'owner@contoh.id',
          password: 'Password123!',
          confirmed: true,
        );
      final c = ProviderContainer(
        overrides: [
          appBuildModeProvider.overrideWithValue(AppBuildMode.release),
          supabaseConfigProvider.overrideWithValue(prodConfig),
          secureKeyValueStoreProvider.overrideWithValue(
            InMemorySecureKeyValueStore(),
          ),
          authTerminationBarrierProvider.overrideWithValue(
            MemoryAuthTerminationBarrier(),
          ),
          authAdapterOverrideProvider.overrideWithValue(adapter),
          syncPushPolicyProvider.overrideWithValue(pushPolicy),
          syncPullPolicyProvider.overrideWithValue(pullPolicy),
          syncConflictResolutionPolicyProvider.overrideWithValue(
            conflictPolicy,
          ),
          syncAutoSyncPolicyProvider.overrideWithValue(autoSyncPolicy),
        ],
      );
      await c
          .read(authControllerProvider.notifier)
          .signIn(email: 'owner@contoh.id', password: 'Password123!');
      return c;
    }

    test('missing CASHFLOW_ENABLE_PRODUCTION_SYNC fails closed even if staging flags are set', () async {
      final stagingOnly = SyncPushPolicy(
        enableStagingPush: true,
        authorizedStagingOwnerIds: <String>{prodOwner.userId},
      );
      final c = await makeProdContainer(
        pushPolicy: stagingOnly,
        pullPolicy: stagingOnly,
        conflictPolicy: stagingOnly,
        autoSyncPolicy: stagingOnly,
      );
      addTearDown(c.dispose);

      final pushDecision = c.read(syncPushAuthorizationProvider);
      expect(pushDecision.isAuthorized, isFalse);
      expect(pushDecision.blockReason, SyncPushBlockReason.productionDisabled);
      expect(c.read(syncPullEnabledProvider), isFalse);
      expect(c.read(syncConflictResolutionEnabledProvider), isFalse);
      expect(c.read(syncAutoSyncEnabledProvider), isFalse);
    });

    test('full Option C production opt-in enables M6A-M6D atomically', () async {
      const enabled = SyncPushPolicy(enableProductionSync: true);
      final c = await makeProdContainer(
        pushPolicy: enabled,
        pullPolicy: enabled,
        conflictPolicy: enabled,
        autoSyncPolicy: enabled,
      );
      addTearDown(c.dispose);

      expect(c.read(syncPushAuthorizationProvider).isAuthorized, isTrue);
      expect(c.read(syncPullEnabledProvider), isTrue);
      expect(c.read(syncConflictResolutionEnabledProvider), isTrue);
      expect(c.read(syncAutoSyncEnabledProvider), isTrue);

      // Local-only onboarding bypass remains permanently denied in production.
      final localBypass = c
          .read(localOnboardingAuthorizationPolicyProvider)
          .evaluate(
            buildMode: AppBuildMode.release,
            environment: CashFlowEnvironment.production,
            owner: prodOwner,
          );
      expect(localBypass.isAuthorized, isFalse);
      expect(localBypass.blockReason, BootstrapBlockReason.productionNoBypass);
    });

    test(
      'any partial production sync combination fails closed across all 4 gates',
      () async {
        const on = SyncPushPolicy(enableProductionSync: true);
        const off = SyncPushPolicy(enableProductionSync: false);
        final partialCombos =
            <
              ({
                String name,
                SyncPushPolicy push,
                SyncPushPolicy pull,
                SyncPushPolicy m6c,
                SyncPushPolicy m6d,
              })
            >[
              (name: 'push only', push: on, pull: off, m6c: off, m6d: off),
              (name: 'pull only', push: off, pull: on, m6c: off, m6d: off),
              (
                name: 'push+pull without m6c/m6d',
                push: on,
                pull: on,
                m6c: off,
                m6d: off,
              ),
              (
                name: 'push+pull+m6c without m6d',
                push: on,
                pull: on,
                m6c: on,
                m6d: off,
              ),
              (
                name: 'm6c+m6d without push/pull',
                push: off,
                pull: off,
                m6c: on,
                m6d: on,
              ),
            ];

        for (final combo in partialCombos) {
          final c = await makeProdContainer(
            pushPolicy: combo.push,
            pullPolicy: combo.pull,
            conflictPolicy: combo.m6c,
            autoSyncPolicy: combo.m6d,
          );
          expect(
            c.read(syncPushAuthorizationProvider).isAuthorized,
            isFalse,
            reason: '${combo.name}: push must fail closed',
          );
          expect(
            c.read(syncPullEnabledProvider),
            isFalse,
            reason: '${combo.name}: pull must fail closed',
          );
          expect(
            c.read(syncConflictResolutionEnabledProvider),
            isFalse,
            reason: '${combo.name}: m6c must fail closed',
          );
          expect(
            c.read(syncAutoSyncEnabledProvider),
            isFalse,
            reason: '${combo.name}: m6d must fail closed',
          );
          c.dispose();
        }
      },
    );
  });

  group(
    'M8B.1 Environment Storage Isolation (staging never leaks into production)',
    () {
      test('production namespace isolates session, PKCE, lifecycle, returning owner, and termination barrier without deleting staging data', () async {
        final sharedStore = InMemorySecureKeyValueStore();

        final stagingRes = SupabaseConfigResolver.resolve(
          buildMode: AppBuildMode.release,
          rawEnvironment: 'staging',
          rawUrl: stagingUrl,
          rawPublishableKey: validPubKey,
        ) as SupabaseConfigReady;
        final prodRes = SupabaseConfigResolver.resolve(
          buildMode: AppBuildMode.release,
          rawEnvironment: 'production',
          rawUrl: prodUrl,
          rawPublishableKey: validPubKey,
        ) as SupabaseConfigReady;

        final stagingNs = authStorageNamespaceForConfig(stagingRes);
        final prodNs = authStorageNamespaceForConfig(prodRes);
        expect(stagingNs, isEmpty);
        expect(prodNs, 'nmxgucwxxyvhghxwdmou');
        expect(
          AuthTerminationBarrier.keyForNamespace(stagingNs),
          'cashflow.auth.termination_pending',
        );
        expect(
          AuthTerminationBarrier.keyForNamespace(prodNs),
          'cashflow.auth.nmxgucwxxyvhghxwdmou.termination_pending',
        );

        // Populate full staging state (session, PKCE, lifecycle, returning owner, pending PKCE).
        final stagingSession = SecureSupabaseLocalStorage(
          store: sharedStore,
          persistSessionKey: SecureSupabaseLocalStorage.sessionKeyForUrl(
            stagingRes.config.url,
          ),
        );
        final stagingPkce = SecureGotrueAsyncStorage(
          store: sharedStore,
          keyNamespace: stagingNs,
        );
        final stagingMeta = AuthMetadataStore(
          sharedStore,
          keyNamespace: stagingNs,
        );

        await stagingSession.persistSession('{"access_token":"staging_tok"}');
        await stagingPkce.setItem(
          key: 'supabase.auth.token-code-verifier',
          value: 'staging_verifier',
        );
        await stagingMeta.writeNormalSession(stagingOwner.userId);
        await stagingMeta.writeReturningOwner(
          ReturningOwnerRecord(
            owner: stagingOwner,
            email: 'staging@contoh.id',
            localStoreInitialized: true,
            lastAuthenticatedAtUtc: DateTime.utc(2026, 12, 25),
          ),
        );
        await stagingMeta.setPendingPkceFlow(true);

        // Production readers MUST see completely clean empty state (zero staging bleed).
        final prodSession = SecureSupabaseLocalStorage(
          store: sharedStore,
          persistSessionKey: SecureSupabaseLocalStorage.sessionKeyForUrl(
            prodRes.config.url,
          ),
        );
        final prodPkce = SecureGotrueAsyncStorage(
          store: sharedStore,
          keyNamespace: prodNs,
        );
        final prodMeta = AuthMetadataStore(sharedStore, keyNamespace: prodNs);

        expect(await prodSession.hasAccessToken(), isFalse);
        expect(
          await prodPkce.getItem(key: 'supabase.auth.token-code-verifier'),
          isNull,
        );
        expect(await prodMeta.readLifecycle(), isA<NoStoredAuthLifecycle>());
        expect(await prodMeta.readReturningOwner(), isNull);
        expect(await prodMeta.readPendingPkceFlow(), isFalse);

        // Writing production state must NOT delete or mutate staging state.
        await prodSession.persistSession('{"access_token":"prod_tok"}');
        await prodPkce.setItem(
          key: 'supabase.auth.token-code-verifier',
          value: 'prod_verifier',
        );
        await prodMeta.writeNormalSession(prodOwner.userId);
        await prodMeta.writeReturningOwner(
          ReturningOwnerRecord(
            owner: prodOwner,
            email: 'prod@contoh.id',
            localStoreInitialized: true,
            lastAuthenticatedAtUtc: DateTime.utc(2026, 12, 28),
          ),
        );

        expect(
          await stagingSession.accessToken(),
          '{"access_token":"staging_tok"}',
        );
        expect(
          await stagingPkce.getItem(key: 'supabase.auth.token-code-verifier'),
          'staging_verifier',
        );
        final stagingLifecycle = await stagingMeta.readLifecycle();
        expect(stagingLifecycle, isA<StoredNormalSession>());
        expect(
          (stagingLifecycle as StoredNormalSession).userId,
          stagingOwner.userId,
        );
        expect((await stagingMeta.readReturningOwner())?.owner, stagingOwner);

        // Production reads back its own isolated values cleanly.
        expect(await prodSession.accessToken(), '{"access_token":"prod_tok"}');
        expect(
          await prodPkce.getItem(key: 'supabase.auth.token-code-verifier'),
          'prod_verifier',
        );
        final prodLifecycle = await prodMeta.readLifecycle();
        expect((prodLifecycle as StoredNormalSession).userId, prodOwner.userId);
        expect((await prodMeta.readReturningOwner())?.owner, prodOwner);
      });
    },
  );

  group('M8B.1 Unauthorized Production User UX (end-to-end AuthHandoffScreen)', () {
    testWidgets(
      'authenticated owner denied by server allowlist lands on clear Indonesian AuthHandoffScreen with working retry and logout',
      (tester) async {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        final prodConfig = SupabaseConfigResolver.resolve(
          buildMode: AppBuildMode.release,
          rawEnvironment: 'production',
          rawUrl: prodUrl,
          rawPublishableKey: validPubKey,
        );
        const optIn = SyncPushPolicy(enableProductionSync: true);
        final transport = _UnauthorizedProdSyncTransport();
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: prodOwner.userId,
            email: 'pengguna@contoh.id',
            password: 'Password123!',
            confirmed: true,
          );

        final prodContainer = ProviderContainer(
          overrides: [
            appBuildModeProvider.overrideWithValue(AppBuildMode.release),
            supabaseConfigProvider.overrideWithValue(prodConfig),
            debugPreviewRequestedProvider.overrideWithValue(false),
            authTerminationBarrierProvider.overrideWithValue(
              MemoryAuthTerminationBarrier(),
            ),
            ownerDatabaseFactoryProvider.overrideWithValue(
              InMemoryOwnerDatabaseFactory(),
            ),
            secureKeyValueStoreProvider.overrideWithValue(
              InMemorySecureKeyValueStore(),
            ),
            authAdapterOverrideProvider.overrideWithValue(adapter),
            syncPushPolicyProvider.overrideWithValue(optIn),
            syncPullPolicyProvider.overrideWithValue(optIn),
            syncConflictResolutionPolicyProvider.overrideWithValue(optIn),
            syncAutoSyncPolicyProvider.overrideWithValue(optIn),
            syncPushTransportOverrideProvider.overrideWithValue(transport),
          ],
        );
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          prodContainer.dispose();
        });

        await prodContainer
            .read(authControllerProvider.notifier)
            .signIn(email: 'pengguna@contoh.id', password: 'Password123!');

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: prodContainer,
            child: MaterialApp(
              theme: CashFlowTheme.light,
              home: const AuthHandoffScreen(),
            ),
          ),
        );
        await tester.runAsync(() async {
          for (var i = 0; i < 80; i++) {
            final st = prodContainer.read(ownerBootstrapControllerProvider);
            if (st.status != OwnerBootstrapStatus.loading) break;
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pumpAndSettle();

        final bootstrap = prodContainer.read(ownerBootstrapControllerProvider);
        expect(bootstrap.status, OwnerBootstrapStatus.bootstrapBlocked);
        expect(
          bootstrap.blockReason,
          BootstrapBlockReason.syncOwnerNotAuthorized,
        );
        expect(transport.pullCalls, greaterThanOrEqualTo(1));

        expect(find.text('Akun terverifikasi'), findsOneWidget);
        expect(find.text('pengguna@contoh.id'), findsOneWidget);
        expect(
          find.textContaining(
            'Akun Anda berhasil masuk, tetapi akses sinkronisasi cloud belum diotorisasi',
          ),
          findsOneWidget,
        );
        // No misleading red error banner for expected Option C allowlist hold.
        expect(find.byType(CashFlowValidationBanner), findsNothing);
        // Zero milestone jargon.
        expect(find.textContaining('M5'), findsNothing);
        expect(find.textContaining('M6'), findsNothing);
        expect(find.textContaining('M8'), findsNothing);

        final retryFinder = find.text('Periksa ulang');
        final logoutFinder = find.text('Keluar dari akun');
        expect(retryFinder, findsOneWidget);
        expect(logoutFinder, findsOneWidget);
        for (final button in find.byType(CashFlowButton).evaluate()) {
          final size = tester.getSize(find.byWidget(button.widget));
          expect(size.height, greaterThanOrEqualTo(48));
        }

        final callsBeforeRetry = transport.pullCalls;
        await tester.tap(retryFinder);
        await tester.pump();
        await tester.runAsync(() async {
          for (var i = 0; i < 80; i++) {
            if (transport.pullCalls > callsBeforeRetry &&
                prodContainer.read(ownerBootstrapControllerProvider).status ==
                    OwnerBootstrapStatus.bootstrapBlocked) {
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pumpAndSettle();
        expect(transport.pullCalls, greaterThan(callsBeforeRetry));
      },
    );
  });
}
