import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/receipt_scan_models.dart';

final class ReceiptOcrException implements Exception {
  const ReceiptOcrException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'ReceiptOcrException($code): $message';
}

abstract interface class ReceiptOcrGateway {
  Future<ReceiptOcrResult?> captureCamera();
  Future<ReceiptOcrResult?> pickGallery();
  Future<ReceiptOcrResult?> consumePendingSharedImage();
  Stream<ReceiptOcrResult> get sharedResults;
  Stream<String> get sharedErrors;
  void dispose();
}

final class MethodChannelReceiptOcrGateway implements ReceiptOcrGateway {
  MethodChannelReceiptOcrGateway({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const _channelName = 'com.restufrmnsyh.cashflow/receipt_ocr';

  final MethodChannel _channel;
  final _sharedResultsController =
      StreamController<ReceiptOcrResult>.broadcast();
  final _sharedErrorsController = StreamController<String>.broadcast();

  @override
  Stream<ReceiptOcrResult> get sharedResults => _sharedResultsController.stream;

  @override
  Stream<String> get sharedErrors => _sharedErrorsController.stream;

  @override
  Future<ReceiptOcrResult?> captureCamera() =>
      _invokeScan('captureCamera', fallbackSource: ReceiptScanSource.camera);

  @override
  Future<ReceiptOcrResult?> pickGallery() =>
      _invokeScan('pickGallery', fallbackSource: ReceiptScanSource.gallery);

  @override
  Future<ReceiptOcrResult?> consumePendingSharedImage() => _invokeScan(
    'consumePendingSharedImage',
    fallbackSource: ReceiptScanSource.sharedImage,
  );

  Future<ReceiptOcrResult?> _invokeScan(
    String method, {
    required ReceiptScanSource fallbackSource,
  }) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>(method);
      return _decodePayload(raw, fallbackSource: fallbackSource);
    } on MissingPluginException {
      throw const ReceiptOcrException(
        'UNSUPPORTED_PLATFORM',
        'Pemindaian bukti bayar hanya tersedia di perangkat Android.',
      );
    } on PlatformException catch (e) {
      throw ReceiptOcrException(
        e.code,
        e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : 'Gagal memindai bukti bayar. Coba lagi.',
      );
    }
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onSharedOcrResult') {
      final parsed = _decodePayload(
        call.arguments,
        fallbackSource: ReceiptScanSource.sharedImage,
      );
      if (parsed != null && !_sharedResultsController.isClosed) {
        _sharedResultsController.add(parsed);
      }
    } else if (call.method == 'onSharedOcrError') {
      final args = call.arguments;
      final msg = args is Map && args['message'] is String
          ? (args['message'] as String)
          : 'Gagal membaca gambar bukti bayar yang dibagikan.';
      if (!_sharedErrorsController.isClosed) {
        _sharedErrorsController.add(msg);
      }
    }
  }

  ReceiptOcrResult? _decodePayload(
    dynamic raw, {
    required ReceiptScanSource fallbackSource,
  }) {
    if (raw == null || raw is! Map) return null;
    final status = raw['status'] as String?;
    if (status == 'cancelled') return null;

    final rawText = (raw['rawText'] as String?) ?? '';
    final linesRaw = raw['lines'];
    final lines = linesRaw is List
        ? linesRaw.whereType<String>().toList(growable: false)
        : const <String>[];
    final sourceStr = raw['source'] as String?;
    final source = switch (sourceStr) {
      'camera' => ReceiptScanSource.camera,
      'gallery' => ReceiptScanSource.gallery,
      'sharedImage' => ReceiptScanSource.sharedImage,
      _ => fallbackSource,
    };
    return ReceiptOcrResult(rawText: rawText, lines: lines, source: source);
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    _sharedResultsController.close();
    _sharedErrorsController.close();
  }
}

final receiptOcrGatewayProvider = Provider<ReceiptOcrGateway>((ref) {
  final gateway = MethodChannelReceiptOcrGateway();
  ref.onDispose(gateway.dispose);
  return gateway;
});
