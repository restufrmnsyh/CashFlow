import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Minimal, standards-compliant PKZIP archive writer using raw Deflate
/// (`ZLibCodec(raw: true)`) and IEEE 802.3 CRC-32.
///
/// Produces valid `.xlsx` OOXML containers with zero third-party Dart
/// dependencies.
final class XlsxZipWriter {
  XlsxZipWriter();

  final List<_ZipEntry> _entries = [];

  static final List<int> _crc32Table = _buildCrc32Table();

  void addUtf8File(String path, String content) {
    final normalizedPath = path.replaceAll('\\', '/');
    final bytes = Uint8List.fromList(utf8.encode(content));
    final compressed = Uint8List.fromList(
      ZLibCodec(raw: true, level: 6).encode(bytes),
    );
    _entries.add(
      _ZipEntry(
        nameBytes: Uint8List.fromList(utf8.encode(normalizedPath)),
        uncompressedSize: bytes.length,
        compressedBytes: compressed,
        crc32: _computeCrc32(bytes),
      ),
    );
  }

  Uint8List build() {
    final out = BytesBuilder(copy: false);
    final offsets = <int>[];

    // 1. Local file headers + compressed payloads
    for (final entry in _entries) {
      offsets.add(out.length);
      final header = ByteData(30);
      header.setUint32(0, 0x04034b50, Endian.little); // Local file header sig
      header.setUint16(4, 20, Endian.little); // Version needed (2.0)
      header.setUint16(6, 0x0800, Endian.little); // UTF-8 filename flag
      header.setUint16(8, 8, Endian.little); // Deflate compression
      header.setUint16(10, 0, Endian.little); // Mod time
      header.setUint16(12, 0x5421, Endian.little); // Fixed neutral DOS date
      header.setUint32(14, entry.crc32, Endian.little);
      header.setUint32(18, entry.compressedBytes.length, Endian.little);
      header.setUint32(22, entry.uncompressedSize, Endian.little);
      header.setUint16(26, entry.nameBytes.length, Endian.little);
      header.setUint16(28, 0, Endian.little); // Extra field len
      out.add(header.buffer.asUint8List());
      out.add(entry.nameBytes);
      out.add(entry.compressedBytes);
    }

    // 2. Central directory
    final cdStart = out.length;
    for (var i = 0; i < _entries.length; i++) {
      final entry = _entries[i];
      final cd = ByteData(46);
      cd.setUint32(0, 0x02014b50, Endian.little); // Central dir header sig
      cd.setUint16(4, 20, Endian.little); // Version made by
      cd.setUint16(6, 20, Endian.little); // Version needed
      cd.setUint16(8, 0x0800, Endian.little); // UTF-8 filename flag
      cd.setUint16(10, 8, Endian.little); // Deflate
      cd.setUint16(12, 0, Endian.little); // Mod time
      cd.setUint16(14, 0x5421, Endian.little); // Mod date
      cd.setUint32(16, entry.crc32, Endian.little);
      cd.setUint32(20, entry.compressedBytes.length, Endian.little);
      cd.setUint32(24, entry.uncompressedSize, Endian.little);
      cd.setUint16(28, entry.nameBytes.length, Endian.little);
      cd.setUint16(30, 0, Endian.little); // Extra len
      cd.setUint16(32, 0, Endian.little); // Comment len
      cd.setUint16(34, 0, Endian.little); // Disk start
      cd.setUint16(36, 0, Endian.little); // Internal attrs
      cd.setUint32(38, 0, Endian.little); // External attrs
      cd.setUint32(42, offsets[i], Endian.little);
      out.add(cd.buffer.asUint8List());
      out.add(entry.nameBytes);
    }
    final cdSize = out.length - cdStart;

    // 3. End of central directory record
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054b50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, _entries.length, Endian.little);
    eocd.setUint16(10, _entries.length, Endian.little);
    eocd.setUint32(12, cdSize, Endian.little);
    eocd.setUint32(16, cdStart, Endian.little);
    eocd.setUint16(20, 0, Endian.little);
    out.add(eocd.buffer.asUint8List());

    return out.takeBytes();
  }

  static List<int> _buildCrc32Table() {
    final table = List<int>.filled(256, 0);
    for (var i = 0; i < 256; i++) {
      var c = i;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[i] = c;
    }
    return table;
  }

  static int _computeCrc32(Uint8List bytes) {
    var crc = 0xFFFFFFFF;
    for (var i = 0; i < bytes.length; i++) {
      crc = _crc32Table[(crc ^ bytes[i]) & 0xFF] ^ (crc >>> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}

final class _ZipEntry {
  const _ZipEntry({
    required this.nameBytes,
    required this.uncompressedSize,
    required this.compressedBytes,
    required this.crc32,
  });

  final Uint8List nameBytes;
  final int uncompressedSize;
  final Uint8List compressedBytes;
  final int crc32;
}
