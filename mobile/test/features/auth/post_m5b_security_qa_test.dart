import 'dart:convert';

import 'package:cashflow/app/bootstrap.dart';
import 'package:cashflow/app/debug_preview.dart';
import 'package:cashflow/core/config/supabase_config.dart';
import 'package:cashflow/core/database/database_providers.dart';
import 'package:cashflow/features/auth/application/auth_controllers.dart';
import 'package:cashflow/features/auth/data/secure_auth_storage.dart';
import 'package:cashflow/features/auth/domain/auth_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// The original Post-M5B quality gate assertions run in the default suite.
void main() {
  const publicFixture = 'sb_publishable_qa_fixture_not_a_real_key';
  const unusedUrl = 'https://ccbskebmstxblwzcgaua.supabase.co';

  SupabaseConfigResolution resolve({
    AppBuildMode mode = AppBuildMode.debug,
    String environment = 'staging',
    String url = unusedUrl,
    String key = publicFixture,
  }) => SupabaseConfigResolver.resolve(
    buildMode: mode,
    rawEnvironment: environment,
    rawUrl: url,
    rawPublishableKey: key,
  );

  group('M5B-QA-CANDIDATE-01: hosted configuration fails closed', () {
    for (final environment in ['staging', 'production']) {
      for (final invalidInput in ['invalid HTTPS URL', 'missing key']) {
        test('$environment with $invalidInput has no debug owner', () async {
          final resolution = invalidInput == 'missing key'
              ? resolve(environment: environment, key: '')
              : resolve(environment: environment, url: 'not-a-url');
          expect(resolution, isNot(isA<SupabaseConfigReady>()));
          final container = ProviderContainer(
            overrides: [
              appBuildModeProvider.overrideWithValue(AppBuildMode.debug),
              debugPreviewRequestedProvider.overrideWithValue(true),
              supabaseConfigProvider.overrideWithValue(resolution),
              secureKeyValueStoreProvider.overrideWithValue(
                InMemorySecureKeyValueStore(),
              ),
            ],
          );
          addTearDown(container.dispose);
          await container.read(authControllerProvider.notifier).bootstrap();
          final auth = container.read(authControllerProvider);
          expect(auth.lastFailure, isA<AuthConfigurationFailure>());
          expect(container.read(ownerDatabaseProvider), isNull);
          expect(
            (
              preview: container.read(authDebugPreviewActiveProvider),
              hasOwner: container.read(activeOwnerIdentityProvider) != null,
              financialShell:
                  mapAuthStateToBootstrap(auth) == BootstrapState.previewReady,
            ),
            (preview: false, hasOwner: false, financialShell: false),
          );
        });
      }
    }

    for (final mode in [AppBuildMode.profile, AppBuildMode.release]) {
      test('$mode denies preview with missing configuration', () {
        final container = ProviderContainer(
          overrides: [
            appBuildModeProvider.overrideWithValue(mode),
            debugPreviewRequestedProvider.overrideWithValue(true),
            supabaseConfigProvider.overrideWithValue(
              resolve(mode: mode, key: ''),
            ),
          ],
        );
        addTearDown(container.dispose);
        expect(container.read(authDebugPreviewActiveProvider), isFalse);
      });
    }
  });

  group('Preview authorization is explicit and limited to local', () {
    final localEmpty = resolve(environment: 'local', url: '', key: '');
    final cases = [
      ('local without opt-in', localEmpty, false, false),
      ('local with opt-in', localEmpty, true, true),
      (
        'local with malformed auth',
        resolve(environment: 'local', url: 'invalid'),
        true,
        false,
      ),
      (
        'local with only one auth value',
        resolve(environment: 'local', url: '', key: publicFixture),
        true,
        false,
      ),
      (
        'unknown environment',
        resolve(environment: 'unknown', url: '', key: ''),
        true,
        false,
      ),
      ('valid staging', resolve(), true, false),
      (
        'valid local',
        resolve(environment: 'local', url: 'http://127.0.0.1:54321'),
        true,
        false,
      ),
    ];
    for (final (label, config, requested, enabled) in cases) {
      test(label, () {
        final container = ProviderContainer(
          overrides: [
            debugPreviewRequestedProvider.overrideWithValue(requested),
            supabaseConfigProvider.overrideWithValue(config),
          ],
        );
        addTearDown(container.dispose);
        expect(container.read(authDebugPreviewActiveProvider), enabled);
        expect(container.read(debugPreviewEnabledProvider), enabled);
      });
    }
  });

  group('M5B-QA-CANDIDATE-02: client key validation', () {
    test('accepts a public publishable fixture', () {
      expect(resolve(), isA<SupabaseConfigReady>());
    });

    test('rejects a secret key prefix', () {
      expect(
        resolve(key: 'sb_secret_qa_fixture_not_a_real_key'),
        isA<SupabaseConfigInvalid>(),
      );
    });

    test('rejects a synthetic JWT bearing a privileged role claim', () {
      String segment(Map<String, String> value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      final header = segment({'typ': 'JWT', 'alg': 'HS256'});
      final payload = segment({'role': 'service_role'});
      final invalidSignature = base64Url
          .encode(utf8.encode('unsigned test fixture'))
          .replaceAll('=', '');
      final fixture = [header, payload, invalidSignature].join('.');
      expect(resolve(key: fixture), isA<SupabaseConfigInvalid>());
    });

    test('rejects unsupported key syntax', () {
      expect(resolve(key: 'not-a-client-key'), isA<SupabaseConfigInvalid>());
    });

    test('rejects known placeholders and incomplete publishable keys', () {
      for (final key in [
        'REPLACE_WITH_PUBLIC_SB_PUBLISHABLE_KEY',
        'sb_publishable_your_public_project_api_key',
        'sb_publishable_short',
        'sb_publishable_aaaaaaaaaaaaaaaaaaaa.invalid',
      ]) {
        expect(resolve(key: key), isA<SupabaseConfigInvalid>());
      }
    });

    test('rejects a different staging project or a noncanonical endpoint', () {
      for (final url in [
        'https://wrong-project.example.invalid',
        'https://ccbskebmstxblwzcgaua.supabase.co:444',
        'https://ccbskebmstxblwzcgaua.supabase.co/auth/v1',
      ]) {
        expect(resolve(url: url), isA<SupabaseConfigInvalid>());
      }
    });

    test('production rejects the staging project', () {
      expect(
        resolve(
          environment: 'production',
          url: 'https://ccbskebmstxblwzcgaua.supabase.co',
        ),
        isA<SupabaseConfigInvalid>(),
      );
    });
  });
}
