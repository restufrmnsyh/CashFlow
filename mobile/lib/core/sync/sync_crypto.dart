import 'dart:convert';
import 'dart:typed_data';

/// Cross-runtime canonical JSON serialization and FIPS 180-4 SHA-256 hashing
/// matching PostgreSQL 17 `cashflow_sync.canonical_json` and
/// `cashflow_sync.sha256_canonical` byte-for-byte.
///
/// Rules:
/// - UTF-8 encoding.
/// - Object keys sorted strictly by unsigned UTF-8 byte order (identical to
///   PostgreSQL `ORDER BY k COLLATE "C"`).
/// - Compact output with zero whitespace after `:` or `,`.
/// - Exact integer numbers only; floating-point (`double`) values are rejected.
/// - Strings reject embedded NUL (`\u0000`) to match PostgreSQL `text` rules
///   and escape control characters identically to Dart `jsonEncode` and
///   PostgreSQL `pg_catalog.to_json(text)`.
String encodeSyncCanonicalJson(Object? value) {
  final buffer = StringBuffer();
  _writeCanonicalJson(value, buffer);
  return buffer.toString();
}

void _writeCanonicalJson(Object? value, StringBuffer out) {
  if (value == null) {
    out.write('null');
    return;
  }
  if (value is bool) {
    out.write(value ? 'true' : 'false');
    return;
  }
  if (value is int) {
    out.write(value.toString());
    return;
  }
  if (value is double) {
    throw ArgumentError(
      'Canonical financial sync JSON must not contain floating-point values.',
    );
  }
  if (value is String) {
    if (value.contains('\u0000')) {
      throw ArgumentError(
        'Canonical sync JSON strings must not contain NUL (U+0000) bytes.',
      );
    }
    out.write(jsonEncode(value));
    return;
  }
  if (value is List) {
    out.write('[');
    for (var i = 0; i < value.length; i++) {
      if (i > 0) out.write(',');
      _writeCanonicalJson(value[i], out);
    }
    out.write(']');
    return;
  }
  if (value is Map) {
    final keys = value.keys.map((k) {
      if (k is! String) {
        throw ArgumentError('Canonical sync JSON object keys must be strings.');
      }
      if (k.contains('\u0000')) {
        throw ArgumentError(
          'Canonical sync JSON object keys must not contain NUL bytes.',
        );
      }
      return k;
    }).toList()..sort(_compareUtf8Bytes);
    out.write('{');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) out.write(',');
      final key = keys[i];
      out.write(jsonEncode(key));
      out.write(':');
      _writeCanonicalJson(value[key], out);
    }
    out.write('}');
    return;
  }
  throw ArgumentError(
    'Unsupported type in canonical sync JSON: ${value.runtimeType}',
  );
}

/// Compares two strings strictly by unsigned UTF-8 byte sequence, matching
/// PostgreSQL `COLLATE "C"` ordering across ASCII, BMP, and supplementary
/// Unicode code points.
int _compareUtf8Bytes(String a, String b) {
  final bytesA = utf8.encode(a);
  final bytesB = utf8.encode(b);
  final minLen = bytesA.length < bytesB.length ? bytesA.length : bytesB.length;
  for (var i = 0; i < minLen; i++) {
    final diff = bytesA[i] - bytesB[i];
    if (diff != 0) return diff;
  }
  return bytesA.length - bytesB.length;
}

/// Computes lowercase 64-character hexadecimal SHA-256 over the UTF-8 encoding
/// of [encodeSyncCanonicalJson(value)].
String computeCanonicalJsonSha256(Object? value) =>
    sha256Utf8Hex(encodeSyncCanonicalJson(value));

/// Computes lowercase 64-character hexadecimal SHA-256 over UTF-8 [input].
String sha256Utf8Hex(String input) => sha256BytesHex(utf8.encode(input));

/// Pure-Dart FIPS 180-4 SHA-256 returning 64 lowercase hexadecimal characters.
///
/// Keeps `pubspec.lock` untouched while matching PostgreSQL 17 built-in
/// `pg_catalog.sha256` bit-for-bit.
String sha256BytesHex(List<int> input) {
  const k = <int>[
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];

  final msgLen = input.length;
  final bitLen = msgLen * 8;
  final rem = (msgLen + 9) % 64;
  final paddedLen = msgLen + 9 + (rem == 0 ? 0 : 64 - rem);
  final padded = Uint8List(paddedLen);
  for (var i = 0; i < msgLen; i++) {
    padded[i] = input[i] & 0xff;
  }
  padded[msgLen] = 0x80;
  // Write 64-bit big-endian message bit length.
  final highBits = (bitLen ~/ 0x100000000) & 0xffffffff;
  final lowBits = bitLen & 0xffffffff;
  padded[paddedLen - 8] = (highBits >> 24) & 0xff;
  padded[paddedLen - 7] = (highBits >> 16) & 0xff;
  padded[paddedLen - 6] = (highBits >> 8) & 0xff;
  padded[paddedLen - 5] = highBits & 0xff;
  padded[paddedLen - 4] = (lowBits >> 24) & 0xff;
  padded[paddedLen - 3] = (lowBits >> 16) & 0xff;
  padded[paddedLen - 2] = (lowBits >> 8) & 0xff;
  padded[paddedLen - 1] = lowBits & 0xff;

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final w = Uint32List(64);
  for (var offset = 0; offset < paddedLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final base = offset + i * 4;
      w[i] =
          ((padded[base] << 24) |
              (padded[base + 1] << 16) |
              (padded[base + 2] << 8) |
              padded[base + 3]) &
          0xffffffff;
    }
    for (var i = 16; i < 64; i++) {
      final w15 = w[i - 15];
      final s0 = _rotr32(w15, 7) ^ _rotr32(w15, 18) ^ (w15 >>> 3);
      final w2 = w[i - 2];
      final s1 = _rotr32(w2, 17) ^ _rotr32(w2, 19) ^ (w2 >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;
    var f = h5;
    var g = h6;
    var h = h7;

    for (var i = 0; i < 64; i++) {
      final s1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
    h5 = (h5 + f) & 0xffffffff;
    h6 = (h6 + g) & 0xffffffff;
    h7 = (h7 + h) & 0xffffffff;
  }

  final out = StringBuffer();
  for (final word in [h0, h1, h2, h3, h4, h5, h6, h7]) {
    out.write(word.toRadixString(16).padLeft(8, '0'));
  }
  return out.toString();
}

int _rotr32(int value, int shift) =>
    ((value >>> shift) | ((value << (32 - shift)) & 0xffffffff)) & 0xffffffff;
