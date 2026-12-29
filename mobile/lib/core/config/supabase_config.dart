import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/build_mode.dart';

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

/// Pinned hosted production project host required for production builds.
const String _productionSupabaseHost = 'nmxgucwxxyvhghxwdmou.supabase.co';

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

  CashFlowEnvironment? get environment;
}

final class SupabaseConfigReady extends SupabaseConfigResolution {
  const SupabaseConfigReady(this.config);

  final SupabaseClientConfig config;

  @override
  CashFlowEnvironment get environment => config.environment;
}

final class SupabaseConfigMissing extends SupabaseConfigResolution {
  final bool hasAuthInput;
  final bool explicitEnvironment;
  const SupabaseConfigMissing(
    this.message, {
    required this.environment,
    this.hasAuthInput = true,
    this.explicitEnvironment = true,
  });

  final String message;
  @override
  final CashFlowEnvironment environment;
}

final class SupabaseConfigInvalid extends SupabaseConfigResolution {
  const SupabaseConfigInvalid(this.message, {required this.environment});

  final String message;
  @override
  final CashFlowEnvironment? environment;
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

  static final _publishableKey = RegExp(
    r'^sb_publishable_[A-Za-z0-9_-]{20,128}$',
  );
  static final _placeholderKey = RegExp(
    r'^sb_publishable_(?:your|replace|placeholder|example|paste|fake)(?:[_-]|$)',
    caseSensitive: false,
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
          environment: null,
        );
      }
      environment = parsedEnv;
    }

    SupabaseConfigInvalid invalid(String message) =>
        SupabaseConfigInvalid(message, environment: environment);

    if (buildMode == AppBuildMode.release &&
        environment == CashFlowEnvironment.local) {
      return invalid('Build rilis tidak boleh menggunakan Supabase lokal.');
    }

    final trimmedUrl = rawUrl.trim();
    final trimmedKey = rawPublishableKey.trim();
    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return SupabaseConfigMissing(
        'Layanan autentikasi belum dikonfigurasi pada build ini. Hubungi pengelola aplikasi.',
        environment: environment,
        hasAuthInput: rawUrl.isNotEmpty || rawPublishableKey.isNotEmpty,
        explicitEnvironment: trimmedEnv.isNotEmpty,
      );
    }

    if (!_publishableKey.hasMatch(trimmedKey) ||
        _placeholderKey.hasMatch(trimmedKey)) {
      return invalid(
        'Konfigurasi kunci klien tidak valid. Gunakan publishable key publik Supabase.',
      );
    }

    final parsedUrl = Uri.tryParse(trimmedUrl);
    if (parsedUrl == null ||
        parsedUrl.host.isEmpty ||
        parsedUrl.host.endsWith('.') ||
        parsedUrl.userInfo.isNotEmpty ||
        parsedUrl.hasQuery ||
        parsedUrl.hasFragment ||
        (parsedUrl.path.isNotEmpty && parsedUrl.path != '/')) {
      return invalid('URL layanan autentikasi tidak valid.');
    }

    final isLocalHost =
        parsedUrl.host == '127.0.0.1' ||
        parsedUrl.host == 'localhost' ||
        parsedUrl.host == '10.0.2.2';
    if (environment == CashFlowEnvironment.local) {
      if (!isLocalHost ||
          (parsedUrl.scheme != 'http' && parsedUrl.scheme != 'https')) {
        return invalid(
          'Lingkungan local hanya boleh menggunakan URL HTTP atau HTTPS lokal.',
        );
      }
    } else if (parsedUrl.scheme != 'https' || isLocalHost) {
      return invalid(
        'Lingkungan staging dan production wajib menggunakan URL HTTPS publik.',
      );
    }

    if (environment == CashFlowEnvironment.staging &&
        (parsedUrl.host != _stagingSupabaseHost || parsedUrl.port != 443)) {
      return invalid(
        'Konfigurasi staging harus menggunakan proyek CashFlow staging.',
      );
    }
    if (environment == CashFlowEnvironment.production &&
        parsedUrl.host == _stagingSupabaseHost) {
      return invalid(
        'Konfigurasi production tidak boleh menggunakan proyek staging.',
      );
    }
    if (environment == CashFlowEnvironment.production &&
        (parsedUrl.host != _productionSupabaseHost || parsedUrl.port != 443)) {
      return invalid(
        'Konfigurasi production harus menggunakan proyek CashFlow production.',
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
