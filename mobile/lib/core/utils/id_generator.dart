import 'package:uuid/uuid.dart';

import '../constants/cashflow_constants.dart';
import '../errors/financial_failure.dart';

/// Injectable UUID generator for entities and outbox operations.
abstract interface class IdGenerator {
  /// Generates a canonical lowercase 36-character UUID.
  String newUuid();
}

/// Production UUID v4 generator backed by `package:uuid`.
final class UuidV4Generator implements IdGenerator {
  const UuidV4Generator([this._uuid = const Uuid()]);

  final Uuid _uuid;

  @override
  String newUuid() => _uuid.v4().toLowerCase();
}

/// Deterministic sequential UUID generator for tests.
final class SequentialIdGenerator implements IdGenerator {
  SequentialIdGenerator({
    this._prefix = '00000000-0000-4000-8000-',
    int startAt = 1,
  }) : _counter = startAt;

  final String _prefix;
  int _counter;

  @override
  String newUuid() {
    final suffix = (_counter++).toRadixString(16).padLeft(12, '0');
    final candidate = '$_prefix$suffix';
    if (!isValidCanonicalUuid(candidate)) {
      throw const InvalidInputFailure(
        'Generator UUID menghasilkan format tidak valid.',
      );
    }
    return candidate;
  }
}
