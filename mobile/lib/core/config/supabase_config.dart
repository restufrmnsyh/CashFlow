import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/debug_preview.dart';

/// Explicit runtime environment target for Supabase client configuration.
///
/// Production builds never fall back to staging.
enum CashFlowEnvironment {
  local('local'),
  staging('staging'),
  production('production');

  const CashFlowEnvironment(this.wireName);

  final String wireName;

  static CashFlowEnvironment? tryParse(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.wireName == normalized) return value;
    }
    return null;
  }
}

/// Canonical Android custom scheme callback URI configured in AndroidManifest
/// and Supabase Authentication settings.
final Uri cashFlowAuthCallbackUri = Uri(
  scheme: 'com.restufrmnsyh.cashflow',
  host: 'auth-callback',
);

/// Known hosted staging project host, explicitly rejected in production builds.
const String _stagingSupabaseHost = 'ccbskebmstxblwzcgaua.supabase.co';

/// Validated public Supabase client configuration.
///
/// Contains only public project URL and public publishable key. Never stores
/// or exposes secret/service-role keys, database passwords, or tokens.
@immutable
final class SupabaseClientConfig {
  const SupabaseClientConfig({
    required this.environment,
    required this.url,
    required this.publishableKey,
    required this.authCallbackUri,
  });

  final CashFlowEnvironment environment;
  final Uri url;
  final String publishableKey;
  final Uri authCallbackUri;

  /// Safe diagnostic description omitting API keys.
  @override
  String toString() =>
      'SupabaseClientConfig(env: ${environment.wireName}, host: ${url.host})';
}

/// Resolution result for build-time Supabase client configuration.
@immutable
sealed class SupabaseConfigResolution {
  const SupabaseConfigResolution();
}

final class SupabaseConfigReady extends SupabaseConfigResolution {
  const SupabaseConfigReady(this.config);

  final SupabaseClientConfig config;
}

final class SupabaseConfigMissing extends SupabaseConfigResolution {
  const SupabaseConfigMissing(this.message);

  final String message;
}

final class SupabaseConfigInvalid extends SupabaseConfigResolution {
  const SupabaseConfigInvalid(this.message);

  final String message;
}

/// Resolves and validates explicit Supabase client configuration.
///
/// Reads `--dart-define=CASHFLOW_ENV=...`, `--dart-define=SUPABASE_URL=...`,
/// and `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`.
abstract final class SupabaseConfigResolver {
  static const String _envDefine = String.fromEnvironment('CASHFLOW_ENV');
  static const String _urlDefine = String.fromEnvironment('SUPABASE_URL');
  static const String _publishableKeyDefine = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static SupabaseConfigResolution resolveFromEnvironment({
    required AppBuildMode buildMode,
  }) => resolve(
    buildMode: buildMode,
    rawEnvironment: _envDefine,
    rawUrl: _urlDefine,
    rawPublishableKey: _publishableKeyDefine,
  );

  static SupabaseConfigResolution resolve({
    required AppBuildMode buildMode,
    required String rawEnvironment,
    required String rawUrl,
    required String rawPublishableKey,
    Uri? authCallbackUri,
  }) {
    final trimmedEnv = rawEnvironment.trim();
    final CashFlowEnvironment environment;
    if (trimmedEnv.isEmpty) {
      environment = buildMode == AppBuildMode.debug
          ? CashFlowEnvironment.local
          : CashFlowEnvironment.production;
    } else {
      final parsedEnv = CashFlowEnvironment.tryParse(trimmedEnv);
      if (parsedEnv == null) {
        return const SupabaseConfigInvalid(
          'Konfigurasi lingkungan aplikasi tidak valid. Gunakan local, staging, atau production.',
        );
      }
      environment = parsedEnv;
    }

    if (buildMode == AppBuildMode.release &&
        environment == CashFlowEnvironment.local) {
      return const SupabaseConfigInvalid(
        'Build rilis tidak diperbolehkan menggunakan lingkungan Supabase lokal.',
      );
    }

    final trimmedUrl = rawUrl.trim();
    final trimmedKey = rawPublishableKey.trim();
    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return const SupabaseConfigMissing(
        'Layanan autentikasi belum dikonfigurasi pada build ini. Hubungi pengelola aplikasi atau jalankan build dengan SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY.',
      );
    }

    // Defense in depth: reject secret/service-role keys in client builds.
    final loweredKey = trimmedKey.toLowerCase();
    if (loweredKey.startsWith('sb_secret_') ||
        loweredKey.contains('service_role')) {
      return const SupabaseConfigInvalid(
        'Konfigurasi kunci klien tidak valid. Gunakan hanya publishable key publik.',
      );
    }

    final parsedUrl = Uri.tryParse(trimmedUrl);
    if (parsedUrl == null || !parsedUrl.hasScheme || parsedUrl.host.isEmpty) {
      return const SupabaseConfigInvalid(
        'URL layanan autentikasi tidak valid.',
      );
    }

    final isLocalHost =
        parsedUrl.host == '127.0.0.1' ||
        parsedUrl.host == 'localhost' ||
        parsedUrl.host == '10.0.2.2';

    if (environment == CashFlowEnvironment.local) {
      if (parsedUrl.scheme != 'http' && parsedUrl.scheme != 'https') {
        return const SupabaseConfigInvalid(
          'URL Supabase lokal harus menggunakan skema http atau https.',
        );
      }
      if (!isLocalHost) {
        return const SupabaseConfigInvalid(
          'Lingkungan local hanya boleh terhubung ke host lokal (127.0.0.1, localhost, atau 10.0.2.2).',
        );
      }
    } else {
      if (parsedUrl.scheme != 'https' || isLocalHost) {
        return const SupabaseConfigInvalid(
          'Lingkungan staging dan production wajib menggunakan URL HTTPS publik.',
        );
      }
    }

    // Never allow production builds/config to silently point at staging.
    if (environment == CashFlowEnvironment.production &&
        parsedUrl.host.toLowerCase() == _stagingSupabaseHost) {
      return const SupabaseConfigInvalid(
        'Konfigurasi production tidak boleh menggunakan proyek staging.',
      );
    }

    return SupabaseConfigReady(
      SupabaseClientConfig(
        environment: environment,
        url: parsedUrl,
        publishableKey: trimmedKey,
        authCallbackUri: authCallbackUri ?? cashFlowAuthCallbackUri,
      ),
    );
  }
}

/// Active build-time Supabase client configuration resolution.
final supabaseConfigProvider = Provider<SupabaseConfigResolution>((ref) {
  final buildMode = ref.watch(appBuildModeProvider);
  return SupabaseConfigResolver.resolveFromEnvironment(buildMode: buildMode);
});
