import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../core/config/supabase_config.dart';
import '../../../core/database/owner_identity.dart';
import '../../../core/sync/sync_protocol.dart';

/// Synchronous cancellation token allowing logout, account switching, or
/// bounded transport timeouts to forcibly abort an in-flight HTTP socket.
final class SyncCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final copy = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in copy) {
      try {
        listener();
      } on Object {
        // Cancellation listeners must not prevent full teardown.
      }
    }
  }
}

/// Narrow read-only access-token snapshot bound to an owner and session
/// generation so stale tokens from another owner can never be sent.
final class OwnerAccessTokenSnapshot {
  const OwnerAccessTokenSnapshot({
    required this.owner,
    required this.accessToken,
    required this.sessionGeneration,
  });

  final OwnerIdentity owner;
  final String accessToken;
  final int sessionGeneration;
}

/// Optional capability implemented by real auth adapters (such as
/// `SupabaseAuthAdapter`) to supply the active owner's verified access token
/// without exposing raw SDK internals to financial repositories.
abstract interface class SyncAccessTokenSource {
  OwnerAccessTokenSnapshot? readActiveAccessTokenForOwner(
    OwnerIdentity expectedOwner,
  );
}

/// Abstract network transport for pushing a single sealed operation envelope
/// to `public.push_sync_operation`.
abstract interface class SyncPushTransport {
  Future<SyncPushReceipt> pushOperation({
    required SyncOperationEnvelope envelope,
    required SyncCancelToken cancelToken,
  });
}

/// Real PostgREST RPC transport calling `POST /rest/v1/rpc/push_sync_operation`
/// with true socket-level bounded timeout (default 30 seconds) and immediate
/// cancellation on logout/account switch.
///
/// Never logs access tokens, publishable keys, or sensitive payloads.
final class SupabaseSyncPushTransport implements SyncPushTransport {
  static const Duration defaultRequestTimeout = Duration(seconds: 30);

  SupabaseSyncPushTransport({
    required this.config,
    required this.readAccessToken,
    this.requestTimeout = defaultRequestTimeout,
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final SupabaseClientConfig config;
  final OwnerAccessTokenSnapshot? Function(OwnerIdentity expectedOwner)
  readAccessToken;
  final Duration requestTimeout;
  final HttpClient Function() _httpClientFactory;

  @override
  Future<SyncPushReceipt> pushOperation({
    required SyncOperationEnvelope envelope,
    required SyncCancelToken cancelToken,
  }) async {
    if (cancelToken.isCancelled) {
      throw const SyncCancelledException();
    }

    final expectedOwner = OwnerIdentity.parse(envelope.ownerId);
    final tokenSnapshot = readAccessToken(expectedOwner);
    if (tokenSnapshot == null ||
        tokenSnapshot.owner != expectedOwner ||
        tokenSnapshot.accessToken.isEmpty) {
      throw const SyncAuthExpiredException();
    }

    final endpoint = config.url.resolve('/rest/v1/rpc/push_sync_operation');
    final bodyBytes = utf8.encode(
      jsonEncode(<String, Object?>{'p_envelope': envelope.toWireJson()}),
    );

    final rawClient = _httpClientFactory()..connectionTimeout = requestTimeout;
    var timedOut = false;
    var cancelled = false;

    void abortSocket() {
      rawClient.close(force: true);
    }

    void onCancel() {
      cancelled = true;
      abortSocket();
    }

    cancelToken.addListener(onCancel);
    final timer = Timer(requestTimeout, () {
      timedOut = true;
      abortSocket();
    });

    try {
      final request = await rawClient.postUrl(endpoint);
      request.headers.set('apikey', config.publishableKey);
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${tokenSnapshot.accessToken}',
      );
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.contentLength = bodyBytes.length;
      request.add(bodyBytes);

      final response = await request.close();
      const maxResponseBytes = 1024 * 1024;
      final responseBytes = <int>[];
      await for (final chunk in response) {
        if (responseBytes.length + chunk.length > maxResponseBytes) {
          timer.cancel();
          cancelToken.removeListener(onCancel);
          rawClient.close(force: true);
          throw const SyncProtocolFailure(
            'Respons server sinkronisasi melebihi batas ukuran aman.',
          );
        }
        responseBytes.addAll(chunk);
      }
      final statusCode = response.statusCode;
      final retryAfterHeader = response.headers.value(
        HttpHeaders.retryAfterHeader,
      );

      timer.cancel();
      cancelToken.removeListener(onCancel);
      rawClient.close(force: true);

      if (cancelled || cancelToken.isCancelled) {
        throw const SyncCancelledException();
      }

      final responseText = utf8.decode(responseBytes, allowMalformed: true);
      final dynamic decoded = _tryDecodeJson(responseText);

      if (statusCode == HttpStatus.unauthorized ||
          statusCode == HttpStatus.forbidden) {
        throw const SyncAuthExpiredException();
      }
      if (statusCode == HttpStatus.tooManyRequests) {
        throw SyncRateLimitedException(
          retryAfter: parseRetryAfterHeader(retryAfterHeader),
        );
      }
      if (statusCode >= 500) {
        throw const SyncNetworkException(
          'Server sinkronisasi sedang tidak tersedia. Akan dicoba kembali.',
        );
      }
      if (statusCode < 200 || statusCode >= 300) {
        if (decoded is Map) {
          final pgCode = (decoded['code'] ?? '').toString().toUpperCase();
          if (pgCode == '42501' ||
              pgCode == 'PGRST301' ||
              pgCode == 'PGRST302') {
            throw const SyncAuthExpiredException();
          }
        }
        throw SyncProtocolFailure(
          'Permintaan unggah ditolak server (HTTP $statusCode).',
        );
      }

      return SyncPushReceipt.parseAndVerify(
        rawJson: decoded,
        expected: envelope,
      );
    } on SyncPushException {
      rethrow;
    } on Object catch (error) {
      timer.cancel();
      cancelToken.removeListener(onCancel);
      rawClient.close(force: true);

      if (cancelled || cancelToken.isCancelled) {
        throw const SyncCancelledException();
      }
      if (timedOut || error is TimeoutException) {
        throw SyncTimeoutException(
          'Permintaan unggah melebihi batas waktu ${requestTimeout.inSeconds} detik.',
          error,
        );
      }
      if (error is SocketException ||
          error is HandshakeException ||
          error is HttpException ||
          error is TlsException) {
        throw SyncNetworkException(
          'Koneksi ke server sinkronisasi gagal. Perubahan tetap aman di perangkat.',
          error,
        );
      }
      throw SyncNetworkException(
        'Terjadi gangguan transportasi saat mengunggah perubahan.',
        error,
      );
    }
  }

  static dynamic _tryDecodeJson(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      return jsonDecode(trimmed);
    } on Object {
      return null;
    }
  }

  /// Parses an HTTP `Retry-After` header (integer seconds or HTTP-date).
  static Duration? parseRetryAfterHeader(String? raw, {DateTime? nowUtc}) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final seconds = int.tryParse(trimmed);
    if (seconds != null) {
      return Duration(seconds: seconds < 0 ? 0 : seconds);
    }
    try {
      final target = HttpDate.parse(trimmed).toUtc();
      final now = (nowUtc ?? DateTime.now().toUtc());
      final diff = target.difference(now);
      return diff.isNegative ? Duration.zero : diff;
    } on Object {
      return null;
    }
  }
}
