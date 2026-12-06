import 'dart:convert';

/// Encodes a JSON-compatible map or value with deterministic lexicographical
/// key ordering for outbox payloads and idempotency payload comparison.
///
/// Preserves exact integer values and never introduces floating-point numbers.
String encodeCanonicalJson(Object? value) => jsonEncode(_canonicalize(value));

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return <String, Object?>{
      for (final key in keys) key: _canonicalize(value[key]),
    };
  }
  if (value is List) {
    return [for (final item in value) _canonicalize(item)];
  }
  if (value is double) {
    throw ArgumentError(
      'Canonical financial JSON payloads must not contain floating-point values.',
    );
  }
  return value;
}
