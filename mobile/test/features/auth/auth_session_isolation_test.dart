import 'dart:io';

import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/core/database/owner_database_manager.dart';
import 'package:cashflow/core/database/owner_identity.dart';
import 'package:cashflow/core/routing/app_router.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_adapter.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:cashflow/features/auth/domain/auth_models.dart';
import 'package:cashflow/features/wallets/domain/wallet_models.dart';
import 'package:cashflow/shared/providers/repository_providers.dart';
import 'package:cashflow/shared/widgets/bottom_navigation.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test_support.dart';
import 'auth_fake_adapter.dart';

void main() {
  const ownerAId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const ownerBId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

  group('Session lifecycle, fail-closed recovery & owner DB isolation', () {
    testWidgets(
      'Fail-closed password recovery stays locked across restart and token refresh events, never opening shell or DB',
      (tester) async {
        final secureStore = InMemorySecureKeyValueStore();
        final metadata = AuthMetadataStore(secureStore);
        final recoveryUser = AuthUser(
          owner: OwnerIdentity.parse(ownerAId),
          email: 'pulih@contoh.id',
          emailConfirmed: true,
        );
        final recoverySession = AuthSessionSnapshot(
          user: recoveryUser,
          isRecoverySession: true,
        );

        // Simulate app restart AFTER recovery OTP was verified but BEFORE
        // password update completed.
        await metadata.writeRecoveryContext(
          RecoveryContext(
            email: 'pulih@contoh.id',
            userId: ownerAId,
            verified: true,
            startedAtUtc: DateTime.utc(2026, 12, 11, 9, 0),
          ),
        );

        final adapter =
            FakeAuthAdapter(
              restoreResult: AuthRestoreAuthenticated(recoverySession),
            )..seedAccount(
              userId: ownerAId,
              email: 'pulih@contoh.id',
              password: 'OldPassword123!',
            );
        adapter.activeSignedInEmail = 'pulih@contoh.id';
        adapter.activeIsRecovery = true;

        final container = await pumpCashFlow(
          tester,
          authAdapter: adapter,
          secureStore: secureStore,
        );

        // Must be strictly locked on /auth/reset with ZERO owner DB access.
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.passwordRecoveryVerified,
        );
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(container.read(appRouterProvider).state.uri.path, '/auth/reset');
        expect(find.byType(CashFlowBottomNavigation), findsNothing);

        // Deep-linking /home or /wallets while in recovery must redirect back to /auth/reset.
        container.read(appRouterProvider).go('/home');
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/auth/reset');
        expect(container.read(ownerDatabaseProvider), isNull);

        // Token refresh or signedIn event during recovery MUST NOT unlock shell.
        adapter.emitEvent(
          AuthAdapterEvent(
            kind: AuthAdapterEventKind.tokenRefreshed,
            session: AuthSessionSnapshot(user: recoveryUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.passwordRecoveryVerified,
        );
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(appRouterProvider).state.uri.path, '/auth/reset');

        // Completing password reset clears recovery context and signs out recovery session.
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'NewStrongPass123!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'NewStrongPass123!',
        );
        await tester.tap(find.text('Simpan kata sandi'));
        await tester.pumpAndSettle();

        expect(find.text('Kata sandi diperbarui'), findsOneWidget);
        expect(await metadata.readRecoveryContext(), isNull);
        expect(container.read(activeOwnerIdentityProvider), isNull);
      },
    );

    testWidgets(
      'Owner A UI -> pending outbox -> #2392 Logout closes DB & blocks Back -> Owner B sees zero Owner A UI data',
      (tester) async {
        final secureStore = InMemorySecureKeyValueStore();
        final metadata = AuthMetadataStore(secureStore);
        final ownerA = OwnerIdentity.parse(ownerAId);
        final ownerB = OwnerIdentity.parse(ownerBId);

        await metadata.writeReturningOwner(
          ReturningOwnerRecord(
            owner: ownerA,
            email: 'owner.a@contoh.id',
            localStoreInitialized: true,
            lastAuthenticatedAtUtc: DateTime.utc(2026, 12, 11, 8, 0),
          ),
        );

        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'owner.a@contoh.id',
            password: 'PasswordA123!',
          )
          ..seedAccount(
            userId: ownerBId,
            email: 'owner.b@contoh.id',
            password: 'PasswordB123!',
          );

        final container = await pumpCashFlow(
          tester,
          authAdapter: adapter,
          secureStore: secureStore,
        );

        // Sign in Owner A.
        final errA = await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!');
        expect(errA, isNull);
        await tester.pumpAndSettle();

        expect(container.read(activeOwnerIdentityProvider), ownerA);
        expect(container.read(appRouterProvider).state.uri.path, '/home');

        final dbA = container.read(ownerDatabaseProvider)!;
        expect(dbA.isClosed, isFalse);

        // Create Owner A wallet & durable outbox entry.
        await container
            .read(walletRepositoryProvider)
            .createWallet(
              const CreateWalletCommand(
                walletId: '10000000-0000-4000-8000-000000000001',
                operationId: '20000000-0000-4000-8000-000000000001',
                name: 'Dompet Rahasia A',
                type: 'bank',
                colorKey: 'indigo',
                iconKey: 'bank',
                initialBalance: 1500000,
              ),
            );
        await tester.pumpAndSettle();
        expect(find.text('Dompet Rahasia A'), findsOneWidget);

        // Navigate to Account tab and verify real email + #2392 pending outbox confirmation.
        await tester.tap(find.byKey(const ValueKey('nav-4')));
        await tester.pumpAndSettle();
        expect(find.text('owner.a@contoh.id'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Keluar dari akun'),
          200,
          scrollable: find.descendant(
            of: find.byKey(const PageStorageKey('/account')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.ensureVisible(find.text('Keluar dari akun'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Keluar dari akun'));
        await tester.pumpAndSettle();

        expect(find.text('Keluar dari CashFlow?'), findsOneWidget);
        expect(
          find.textContaining('1 perubahan yang tersimpan di perangkat'),
          findsOneWidget,
        );

        // Confirm logout -> closes Owner A DB, clears owner, navigates to /auth/login.
        await tester.tap(find.text('Tetap keluar'));
        await tester.pumpAndSettle();

        expect(dbA.isClosed, isTrue);
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(ownerDatabaseProvider), isNull);
        expect(container.read(appRouterProvider).state.uri.path, '/auth/login');
        expect(find.byType(CashFlowBottomNavigation), findsNothing);

        // Android Back cannot reopen financial shell after logout.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(CashFlowBottomNavigation), findsNothing);
        expect(container.read(activeOwnerIdentityProvider), isNull);

        // Sign in Owner B -> isolated database with zero Owner A UI data.
        final errB = await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.b@contoh.id', password: 'PasswordB123!');
        expect(errB, isNull);
        await container
            .read(authControllerProvider.notifier)
            .markLocalStoreInitialized();
        await tester.pumpAndSettle();

        expect(container.read(activeOwnerIdentityProvider), ownerB);
        expect(container.read(appRouterProvider).state.uri.path, '/home');
        expect(find.text('Dompet Rahasia A'), findsNothing);
        expect(
          await container.read(walletRepositoryProvider).watchWallets().first,
          isEmpty,
        );
      },
    );

    test('File-backed SQLite isolation: Owner A logout preserves ledger & outbox, Owner B isolated, Owner A re-login restores intact', () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final tempDir = await Directory.systemTemp.createTemp(
        'cashflow_m5b_file_iso_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final secureStore = InMemorySecureKeyValueStore();
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'owner.a@contoh.id',
          password: 'PasswordA123!',
        )
        ..seedAccount(
          userId: ownerBId,
          email: 'owner.b@contoh.id',
          password: 'PasswordB123!',
        );

      final container = ProviderContainer(
        overrides: [
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          authTerminationBarrierProvider.overrideWithValue(
            MemoryAuthTerminationBarrier(),
          ),
          ownerDatabaseFactoryProvider.overrideWithValue(
            FileOwnerDatabaseFactory(tempDir),
          ),
          secureKeyValueStoreProvider.overrideWithValue(secureStore),
          authAdapterOverrideProvider.overrideWithValue(adapter),
        ],
      );
      addTearDown(() async {
        final db = container.read(ownerDatabaseProvider);
        container.dispose();
        if (db != null) await db.close();
      });

      await container.read(authControllerProvider.notifier).bootstrap();

      // Owner A signs in and writes wallet + durable outbox to owner_<uuidA>.sqlite.
      expect(
        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!'),
        isNull,
      );
      final dbA = container.read(requiredOwnerDatabaseProvider);
      await container
          .read(walletRepositoryProvider)
          .createWallet(
            const CreateWalletCommand(
              walletId: '10000000-0000-4000-8000-000000000001',
              operationId: '20000000-0000-4000-8000-000000000001',
              name: 'Dompet File A',
              type: 'bank',
              colorKey: 'indigo',
              iconKey: 'bank',
              initialBalance: 2500000,
            ),
          );
      expect(
        await container
            .read(financialQueryServiceProvider)
            .watchPendingSyncCount()
            .first,
        1,
      );

      // Owner A logs out -> DB closes deterministically, file preserved on disk.
      await container.read(authControllerProvider.notifier).signOut();
      expect(dbA.isClosed, isTrue);
      expect(container.read(ownerDatabaseProvider), isNull);

      // Owner B signs in -> isolated owner_<uuidB>.sqlite has 0 wallets & 0 outbox.
      expect(
        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.b@contoh.id', password: 'PasswordB123!'),
        isNull,
      );
      final dbB = container.read(requiredOwnerDatabaseProvider);
      expect(dbB.owner.userId, ownerBId);
      expect(
        await container.read(walletRepositoryProvider).watchWallets().first,
        isEmpty,
      );
      expect(
        await container
            .read(financialQueryServiceProvider)
            .watchPendingSyncCount()
            .first,
        0,
      );

      // Owner B logs out -> Owner A re-authenticates -> wallet + pending outbox restored!
      await container.read(authControllerProvider.notifier).signOut();
      expect(dbB.isClosed, isTrue);

      expect(
        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'owner.a@contoh.id', password: 'PasswordA123!'),
        isNull,
      );
      final reopenedWallets = await container
          .read(walletRepositoryProvider)
          .watchWallets()
          .first;
      expect(reopenedWallets, hasLength(1));
      expect(reopenedWallets.single.name, 'Dompet File A');
      expect(reopenedWallets.single.initialBalance, 2500000);
      expect(
        await container
            .read(financialQueryServiceProvider)
            .watchPendingSyncCount()
            .first,
        1,
      );
    });

    test('Concurrent auth operations and events serialize safely without exposing wrong owner', () async {
      final secureStore = InMemorySecureKeyValueStore();
      final adapter = FakeAuthAdapter()
        ..seedAccount(
          userId: ownerAId,
          email: 'race.a@contoh.id',
          password: 'PasswordA123!',
        );
      final container = ProviderContainer(
        overrides: [
          appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
          authTerminationBarrierProvider.overrideWithValue(
            MemoryAuthTerminationBarrier(),
          ),
          ownerDatabaseFactoryProvider.overrideWithValue(
            const InMemoryOwnerDatabaseFactory(),
          ),
          secureKeyValueStoreProvider.overrideWithValue(secureStore),
          authAdapterOverrideProvider.overrideWithValue(adapter),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).bootstrap();

      // Fire signIn followed immediately by signOut -> serialized queue guarantees
      // final state is cleanly signed out with null owner.
      final signInFuture = container
          .read(authControllerProvider.notifier)
          .signIn(email: 'race.a@contoh.id', password: 'PasswordA123!');
      final signOutFuture = container
          .read(authControllerProvider.notifier)
          .signOut();

      await Future.wait([signInFuture, signOutFuture]);
      expect(container.read(activeOwnerIdentityProvider), isNull);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
    });

    testWidgets(
      'Offline returning owner keeps access on network error, while server revocation locks shell without deleting local DB',
      (tester) async {
        final secureStore = InMemorySecureKeyValueStore();
        final metadata = AuthMetadataStore(secureStore);
        final ownerA = OwnerIdentity.parse(ownerAId);
        final userA = AuthUser(
          owner: ownerA,
          email: 'offline@contoh.id',
          emailConfirmed: true,
        );

        await metadata.writeReturningOwner(
          ReturningOwnerRecord(
            owner: ownerA,
            email: 'offline@contoh.id',
            localStoreInitialized: true,
            lastAuthenticatedAtUtc: DateTime.utc(2026, 12, 10, 12, 0),
          ),
        );
        final returningRecord = (await metadata.readReturningOwner())!;
        await metadata.writeNormalSession(returningRecord.owner.userId);

        // Cold-start network offline while refreshing returning owner session.
        final adapter = FakeAuthAdapter(
          restoreResult: AuthRestoreNetworkOffline(
            cachedSession: AuthSessionSnapshot(user: userA),
          ),
        );

        final container = await pumpCashFlow(
          tester,
          authAdapter: adapter,
          secureStore: secureStore,
        );

        // Returning initialized owner enters /home in offlineReturningOwner state.
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.offlineReturningOwner,
        );
        expect(container.read(activeOwnerIdentityProvider), ownerA);
        expect(container.read(appRouterProvider).state.uri.path, '/home');

        // Explicit refresh hitting network error stays offlineReturningOwner.
        adapter.nextRefreshResult = const AuthRefreshOffline(
          NetworkAuthFailure(),
        );
        await container.read(authControllerProvider.notifier).refreshSession();
        await tester.pumpAndSettle();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.offlineReturningOwner,
        );
        expect(container.read(activeOwnerIdentityProvider), ownerA);

        // Server revocation locks shell, closes DB, routes to /auth/login with notice.
        final activeDb = container.read(ownerDatabaseProvider)!;
        adapter.nextRefreshResult = const AuthRefreshRevoked(
          SessionRevokedFailure(),
        );
        await container.read(authControllerProvider.notifier).refreshSession();
        await tester.pumpAndSettle();

        expect(activeDb.isClosed, isTrue);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.sessionRevoked,
        );
        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(appRouterProvider).state.uri.path, '/auth/login');
        expect(
          find.textContaining('Sesi akun Anda telah berakhir atau dicabut'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Offline logout clears local session, closes DB, and displays honest remoteLogoutIncomplete banner',
      (tester) async {
        final adapter = FakeAuthAdapter()
          ..seedAccount(
            userId: ownerAId,
            email: 'logout@contoh.id',
            password: 'Password123!',
          );
        final container = await pumpCashFlow(tester, authAdapter: adapter);

        await container
            .read(authControllerProvider.notifier)
            .signIn(email: 'logout@contoh.id', password: 'Password123!');
        await tester.pumpAndSettle();
        expect(container.read(appRouterProvider).state.uri.path, '/onboarding');

        // Simulate remote sign-out network failure.
        adapter.nextSignOutResult = const AuthSignOutResult(
          localCleared: true,
          remoteRevoked: false,
          remoteFailure: NetworkAuthFailure(),
        );

        await tester.tap(find.text('Keluar dari akun'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Keluar'));
        await tester.pumpAndSettle();

        expect(container.read(activeOwnerIdentityProvider), isNull);
        expect(container.read(appRouterProvider).state.uri.path, '/auth/login');
        expect(
          container.read(authControllerProvider).remoteLogoutIncomplete,
          isTrue,
        );
        expect(
          find.textContaining(
            'Pembatalan sesi di server belum dapat dipastikan',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
