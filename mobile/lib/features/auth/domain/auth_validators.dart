import '../../../core/config/supabase_config.dart';

/// Pure validation helpers for authentication forms and deep-link callbacks.
abstract final class AuthValidators {
  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 128;
  static const int otpLength = 6;

  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  /// Normalizes user-entered email without throwing.
  static String normalizeEmail(String raw) => raw.trim().toLowerCase();

  /// Validates email format for login, registration, and recovery forms.
  static String? validateEmail(String? raw) {
    final normalized = normalizeEmail(raw ?? '');
    if (normalized.isEmpty) {
      return 'Masukkan alamat email.';
    }
    if (normalized.length > 254 || !_emailPattern.hasMatch(normalized)) {
      return 'Format email belum valid.';
    }
    return null;
  }

  /// Validates login password presence (does not enforce new-password policy).
  static String? validateLoginPassword(String? raw) {
    if (raw == null || raw.isEmpty) {
      return 'Masukkan kata sandi.';
    }
    return null;
  }

  /// Validates new password for registration or password reset (>= 8 chars).
  static String? validateNewPassword(String? raw) {
    if (raw == null || raw.isEmpty) {
      return 'Masukkan kata sandi.';
    }
    if (raw.length < minPasswordLength) {
      return 'Kata sandi minimal $minPasswordLength karakter.';
    }
    if (raw.length > maxPasswordLength) {
      return 'Kata sandi terlalu panjang.';
    }
    return null;
  }

  /// Validates confirmation password matches [password].
  static String? validatePasswordConfirmation(String? raw, String password) {
    if (raw == null || raw.isEmpty) {
      return 'Konfirmasi kata sandi baru.';
    }
    if (raw != password) {
      return 'Konfirmasi kata sandi tidak cocok.';
    }
    return null;
  }

  /// Strips spaces and hyphens from pasted OTP strings while preserving digits.
  static String sanitizeOtp(String raw) =>
      raw.replaceAll(RegExp(r'[\s\-]'), '').trim();

  /// Validates a 6-digit numeric OTP code.
  static String? validateOtp(String? raw) {
    final cleaned = sanitizeOtp(raw ?? '');
    if (cleaned.isEmpty) {
      return 'Masukkan kode verifikasi 6 digit.';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(cleaned)) {
      return 'Kode harus terdiri dari 6 angka.';
    }
    return null;
  }
}

/// Validates incoming Android auth callback URIs before Supabase exchanges them.
///
/// Enforces:
/// 1. Exact scheme (`com.restufrmnsyh.cashflow`) and host (`auth-callback`).
/// 2. No implicit token injection via URL fragments (`access_token`,
///    `refresh_token`).
/// 3. PKCE authorization code (`?code=...`) is only accepted when an explicit
///    in-app PKCE auth context is active.
final class AuthCallbackValidator {
  const AuthCallbackValidator({
    this.expectedCallbackUri,
    required this.hasPendingAuthContext,
  });

  final Uri? expectedCallbackUri;
  final bool Function() hasPendingAuthContext;

  Uri get expectedUri => expectedCallbackUri ?? cashFlowAuthCallbackUri;

  /// Returns `true` only if [uri] is a legitimate, expected PKCE auth callback.
  bool isAllowedCallback(Uri uri) {
    if (uri.scheme.toLowerCase() != expectedUri.scheme.toLowerCase()) {
      return false;
    }
    if (uri.host.toLowerCase() != expectedUri.host.toLowerCase()) {
      return false;
    }
    if (uri.path.isNotEmpty && uri.path != '/') {
      return false;
    }

    // Reject implicit token injection via query or fragment.
    final fragmentParams = uri.fragment.isEmpty
        ? const <String, String>{}
        : Uri.splitQueryString(uri.fragment);
    if (uri.queryParameters.containsKey('access_token') ||
        uri.queryParameters.containsKey('refresh_token') ||
        fragmentParams.containsKey('access_token') ||
        fragmentParams.containsKey('refresh_token')) {
      return false;
    }

    // Only accept PKCE authorization code when app initiated a PKCE flow.
    final code = uri.queryParameters['code']?.trim() ?? '';
    if (code.isNotEmpty) {
      return hasPendingAuthContext();
    }

    // Allow explicit error callbacks only if an auth flow was pending.
    final hasError =
        uri.queryParameters.containsKey('error') ||
        uri.queryParameters.containsKey('error_code');
    if (hasError) {
      return hasPendingAuthContext();
    }

    return false;
  }
}
