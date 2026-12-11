import 'dart:async';
import 'dart:io';

import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/database/database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'database_test_fixtures.dart';

void main() {
  test(
    'provider disposal and concurrent close await one native completion',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'cashflow_close_provider_',
      );
      try {
        final factory = FileOwnerDatabaseFactory(dir);
        for (var i = 0; i < 3; i++) {
          final container = ProviderContainer(
            overrides: [
              debugPreviewRequestedProvider.overrideWithValue(true),
              appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
              ownerDatabaseFactoryProvider.overrideWithValue(factory),
            ],
          );
          final database = container.read(requiredOwnerDatabaseProvider);
          await database.verifyIntegrity();
          final streamDone = Completer<void>();
          final first = Completer<void>();
          final subscription = database.watchOwnerWalletMovements().listen((_) {
            if (!first.isCompleted) first.complete();
          }, onDone: streamDone.complete);
          await first.future;
          container.dispose();
          final closeAfterDispose = database.close();
          expect(identical(closeAfterDispose, database.close()), isTrue);
          await closeAfterDispose;
          await streamDone.future;
          await subscription.cancel();
        }
      } finally {
        await dir.delete(recursive: true);
      }
      expect(await dir.exists(), isFalse);
    },
  );

  test(
    'owner switch waits for an already closing handle with a live stream',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'cashflow_close_switch_',
      );
      final manager = OwnerDatabaseManager(FileOwnerDatabaseFactory(dir));
      try {
        final a = await manager.openForOwner(DbTestFixtures.ownerA);
        final done = Completer<void>();
        final first = Completer<void>();
        final subscription = a.watchOwnerWalletMovements().listen((_) {
          if (!first.isCompleted) first.complete();
        }, onDone: done.complete);
        await first.future;
        final closing = a.close();
        final b = await manager.openForOwner(DbTestFixtures.ownerB);
        expect(done.isCompleted, isTrue);
        await closing;
        await subscription.cancel();
        expect(b.owner, DbTestFixtures.ownerB);
        expect(await b.watchOwnerWalletMovements().first, isEmpty);
      } finally {
        await manager.dispose();
        await dir.delete(recursive: true);
      }
    },
  );
}
