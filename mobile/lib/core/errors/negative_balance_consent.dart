/// The balances shown to the user, bound to the wallet's ledger snapshot.
typedef NegativeBalanceProjection = ({
  String walletId,
  String walletName,
  int currentBalance,
  int projectedBalance,
  String ledgerSnapshot,
});

/// A local, in-memory confirmation context. A repository must compare it
/// against a fresh context inside the same transaction as the write.
final class NegativeBalanceConsent {
  NegativeBalanceConsent({
    required this.ownerId,
    required this.operationId,
    required this.commandFingerprint,
    required Iterable<NegativeBalanceProjection> projections,
  }) : projections = List.unmodifiable(projections);

  final String ownerId;
  final String operationId;
  final String commandFingerprint;
  final List<NegativeBalanceProjection> projections;

  bool matches(NegativeBalanceConsent other) =>
      ownerId == other.ownerId &&
      operationId == other.operationId &&
      commandFingerprint == other.commandFingerprint &&
      projections.length == other.projections.length &&
      projections.indexed.every(
        (item) => item.$2 == other.projections[item.$1],
      );
}
