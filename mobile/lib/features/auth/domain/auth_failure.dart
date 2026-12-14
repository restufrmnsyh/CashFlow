import 'package:flutter/foundation.dart';

/// Typed authentication and session failures mapped to safe Indonesian copy.
///
/// Never exposes raw SDK stack traces, JWTs, OTPs, passwords, or foreign IDs.
@immutable
sealed class AuthFailure implements Exception {
  const AuthFailure(this.userMessage);

  /// User-facing Indonesian explanation safe to display in UI.
  final String userMessage;

  @override
  String toString() => '$runtimeType($userMessage)';
}

final class AuthConfigurationFailure extends AuthFailure {
  const AuthConfigurationFailure(super.userMessage);
}

final class InvalidCredentialsFailure extends AuthFailure {
  const InvalidCredentialsFailure([
    super.userMessage =
        'Email atau kata sandi tidak sesuai. Periksa kembali lalu coba lagi.',
  ]);
}

final class EmailNotConfirmedFailure extends AuthFailure {
  const EmailNotConfirmedFailure([
    super.userMessage = 'Email belum diverifikasi. Masukkan kode verifikasi 6 digit dari email Anda.',
  ]);
}

final class InvalidOrExpiredOtpFailure extends AuthFailure {
  const InvalidOrExpiredOtpFailure([
    super.userMessage = 'Kode verifikasi tidak valid atau sudah kedaluwarsa. Minta kode baru jika diperlukan.',
  ]);
}

final class RateLimitFailure extends AuthFailure {
  const RateLimitFailure({this.retryAfterSeconds = 60, String? message})
    : super(
        message ??
            'Terlalu banyak percobaan. Tunggu sebentar sebelum mencoba lagi.',
      );

  final int retryAfterSeconds;
}

final class NetworkAuthFailure extends AuthFailure {
  const NetworkAuthFailure([
    super.userMessage = 'Tidak dapat terhubung ke layanan autentikasi. Periksa koneksi internet Anda lalu coba lagi.',
  ]);
}

final class SessionRevokedFailure extends AuthFailure {
  const SessionRevokedFailure([
    super.userMessage = 'Sesi akun Anda telah berakhir atau dicabut. Masuk kembali untuk melanjutkan. Data lokal Anda tetap tersimpan aman di perangkat.',
  ]);
}

final class RecoveryContextInvalidFailure extends AuthFailure {
  const RecoveryContextInvalidFailure([
    super.userMessage = 'Sesi pemulihan kata sandi tidak valid atau sudah kedaluwarsa. Minta kode pemulihan baru.',
  ]);
}

final class PasswordPolicyFailure extends AuthFailure {
  const PasswordPolicyFailure([
    super.userMessage = 'Kata sandi harus terdiri dari minimal 8 karakter dan berbeda dari kata sandi sebelumnya.',
  ]);
}

final class CallbackRejectedFailure extends AuthFailure {
  const CallbackRejectedFailure([
    super.userMessage = 'Tautan autentikasi tidak valid atau sudah tidak aktif. Ulangi proses dari aplikasi CashFlow.',
  ]);
}

final class AuthUnknownFailure extends AuthFailure {
  const AuthUnknownFailure([
    super.userMessage = 'Proses autentikasi belum dapat diselesaikan saat ini. Coba lagi beberapa saat lagi.',
  ]);
}

final class AuthStorageFailure extends AuthFailure {
  const AuthStorageFailure()
    : super(
        'Status sesi tidak dapat dipastikan. Coba lagi atau bersihkan sesi untuk masuk kembali.',
      );
}

final class CredentialCleanupFailure extends AuthFailure {
  const CredentialCleanupFailure()
    : super(
        'Akses akun diblokir di perangkat ini. Sesi belum dapat dibersihkan. Coba lagi.',
      );
}

final class CurrentPasswordIncorrectFailure extends AuthFailure {
  const CurrentPasswordIncorrectFailure([
    super.userMessage =
        'Kata sandi saat ini tidak sesuai. Periksa kembali lalu coba lagi.',
  ]);
}

final class ReauthenticationRequiredFailure extends AuthFailure {
  const ReauthenticationRequiredFailure([
    super.userMessage = 'Untuk keamanan, masukkan kode verifikasi 6 digit yang telah dikirim ke email akun Anda.',
  ]);
}
