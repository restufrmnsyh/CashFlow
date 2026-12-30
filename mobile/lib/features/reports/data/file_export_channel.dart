import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum FileExportOutcome { saved, shared, cancelled }

final class FileExportException implements Exception {
  const FileExportException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'FileExportException($code): $message';
}

abstract interface class FileExportGateway {
  Future<FileExportOutcome> saveXlsx({
    required String fileName,
    required Uint8List bytes,
  });

  Future<FileExportOutcome> shareXlsx({
    required String fileName,
    required Uint8List bytes,
  });
}

final class MethodChannelFileExportGateway implements FileExportGateway {
  const MethodChannelFileExportGateway({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'com.restufrmnsyh.cashflow/file_export';
  static const _xlsxMimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  final MethodChannel _channel;

  @override
  Future<FileExportOutcome> saveXlsx({
    required String fileName,
    required Uint8List bytes,
  }) => _invoke('saveFile', fileName: fileName, bytes: bytes);

  @override
  Future<FileExportOutcome> shareXlsx({
    required String fileName,
    required Uint8List bytes,
  }) => _invoke('shareFile', fileName: fileName, bytes: bytes);

  Future<FileExportOutcome> _invoke(
    String method, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>(method, {
        'fileName': fileName,
        'mimeType': _xlsxMimeType,
        'bytes': bytes,
      });
      if (raw is Map) {
        final status = raw['status'] as String?;
        if (status == 'saved') return FileExportOutcome.saved;
        if (status == 'shared') return FileExportOutcome.shared;
      }
      return FileExportOutcome.cancelled;
    } on MissingPluginException {
      throw const FileExportException(
        'UNSUPPORTED_PLATFORM',
        'Ekspor berkas Excel hanya tersedia di perangkat Android.',
      );
    } on PlatformException catch (e) {
      throw FileExportException(
        e.code,
        e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : 'Gagal mengekspor berkas Excel. Coba lagi.',
      );
    }
  }
}

final fileExportGatewayProvider = Provider<FileExportGateway>(
  (ref) => const MethodChannelFileExportGateway(),
);
