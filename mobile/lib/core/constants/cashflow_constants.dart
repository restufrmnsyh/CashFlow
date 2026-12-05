/// Authoritative financial limits, locale constants, and canonical storage
/// enum allowlists shared across the local database schema and domain layer.
///
/// Storage values are stable protocol identifiers, never UI translations or
/// Dart enum ordinals.
library;

const String kCurrencyCodeIdr = 'IDR';
const String kAccountingTimezone = 'Asia/Jakarta';

/// Maximum individual monetary field value: Rp1.000.000.000.000.
const int kMaxIndividualAmount = 1000000000000;

/// Maximum computed balance or aggregate magnitude: Rp1.000.000.000.000.000.
const int kMaxAggregateAmount = 1000000000000000;

const int kMinNameLength = 1;
const int kMaxNameLength = 80;
const int kMaxNoteLength = 500;
const int kMaxSyncErrorCodeLength = 128;

final RegExp _canonicalUuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// Returns `true` iff [value] is a canonical lowercase 36-character UUID.
bool isValidCanonicalUuid(String value) =>
    value.length == 36 && _canonicalUuidPattern.hasMatch(value);

/// Canonical storage values for `profiles.appearance`.
///
/// Device-local `system` mode remains in `AppearancePreference` (M1A) and will
/// be reconciled with cloud profile sync in M5.
abstract final class ProfileAppearanceValues {
  static const String light = 'light';
  static const String dark = 'dark';
  static const List<String> all = [light, dark];
}

/// Canonical storage values for `wallets.type`.
abstract final class WalletTypeValues {
  static const String cash = 'cash';
  static const String bank = 'bank';
  static const String ewallet = 'ewallet';
  static const List<String> all = [cash, bank, ewallet];
}

/// Canonical storage values for `wallets.icon_key`.
///
/// Mapped 1:1 to frozen SVG exports and `CashFlowGlyph`:
/// - `wallet` -> `76-wallet.svg` (`CashFlowGlyph.wallet`, #4487 Dompet)
/// - `bank`   -> `71-card.svg` (`CashFlowGlyph.bank`, #4489 Kartu)
/// - `cash`   -> `81-coins.svg` (`CashFlowGlyph.cash`, #84 Tunai)
abstract final class WalletIconKeyValues {
  static const String wallet = 'wallet';
  static const String bank = 'bank';
  static const String cash = 'cash';
  static const List<String> all = [wallet, bank, cash];
}

/// Canonical storage values for `categories.kind`.
abstract final class CategoryKindValues {
  static const String income = 'income';
  static const String expense = 'expense';
  static const List<String> all = [income, expense];
}

/// Canonical storage values for `categories.icon_key`.
///
/// Mapped 1:1 to frozen SVG exports and `CashFlowGlyph`:
/// - `food`      -> `28-food.svg` (`CashFlowGlyph.food`, #4491 Peralatan makan)
/// - `shopping`  -> `34-bag.svg` (`CashFlowGlyph.shopping`, #4493 Tas belanja)
/// - `transport` -> `36-bus.svg` (`CashFlowGlyph.transport`, #4495 Transportasi)
/// - `briefcase` -> `4498-brief.svg` (`CashFlowGlyph.briefcase`, #4497 Gaji)
/// - `income`    -> `30-down.svg` (`CashFlowGlyph.income`, #4499 Pemasukan)
/// - `expense`   -> `94-up.svg` (`CashFlowGlyph.expense`, Pengeluaran umum)
/// - `transfer`  -> `32-transfer.svg` (`CashFlowGlyph.transfer`, `transfer_fee`)
abstract final class CategoryIconKeyValues {
  static const String food = 'food';
  static const String shopping = 'shopping';
  static const String transport = 'transport';
  static const String briefcase = 'briefcase';
  static const String income = 'income';
  static const String expense = 'expense';
  static const String transfer = 'transfer';
  static const List<String> all = [
    food,
    shopping,
    transport,
    briefcase,
    income,
    expense,
    transfer,
  ];
}

/// Canonical storage values for `categories.system_key`.
abstract final class CategorySystemKeyValues {
  static const String transferFee = 'transfer_fee';
  static const List<String> all = [transferFee];
}

/// Canonical storage values for `wallets.color_key` and `categories.color_key`.
abstract final class ColorKeyValues {
  static const String indigo = 'indigo';
  static const String green = 'green';
  static const String red = 'red';
  static const String amber = 'amber';
  static const List<String> all = [indigo, green, red, amber];
}

/// Canonical storage values for `transactions.kind`.
abstract final class TransactionKindValues {
  static const String income = 'income';
  static const String expense = 'expense';
  static const List<String> all = [income, expense];
}

/// Canonical storage values for `safe_to_spend_configs.selection_mode`.
abstract final class SafeToSpendSelectionModeValues {
  static const String allActive = 'all_active';
  static const String selected = 'selected';
  static const List<String> all = [allActive, selected];
}

/// Canonical domain-root table identifiers for sync metadata tables.
abstract final class SyncEntityTypeValues {
  static const String profiles = 'profiles';
  static const String wallets = 'wallets';
  static const String categories = 'categories';
  static const String transactions = 'transactions';
  static const String transfers = 'transfers';
  static const String budgets = 'budgets';
  static const String safeToSpendConfigs = 'safe_to_spend_configs';
  static const List<String> all = [
    profiles,
    wallets,
    categories,
    transactions,
    transfers,
    budgets,
    safeToSpendConfigs,
  ];
}

/// Canonical storage values for `sync_outbox.action`.
abstract final class OutboxActionValues {
  static const String create = 'create';
  static const String update = 'update';
  static const String delete = 'delete';
  static const String acceptRemote = 'accept_remote';
  static const List<String> all = [create, update, delete, acceptRemote];
}

/// Canonical storage values for `sync_outbox.status`.
abstract final class OutboxStatusValues {
  static const String waiting = 'waiting';
  static const String ready = 'ready';
  static const String sending = 'sending';
  static const String retry = 'retry';
  static const String conflict = 'conflict';
  static const String rejected = 'rejected';
  static const String acknowledged = 'acknowledged';
  static const String superseded = 'superseded';
  static const List<String> all = [
    waiting,
    ready,
    sending,
    retry,
    conflict,
    rejected,
    acknowledged,
    superseded,
  ];
}

/// Canonical storage values for `sync_checkpoints.stream`.
abstract final class SyncStreamValues {
  static const String domain = 'domain';
  static const List<String> all = [domain];
}

/// Canonical storage values for `sync_conflicts.reason`.
abstract final class ConflictReasonValues {
  static const String version = 'version';
  static const String deleted = 'deleted';
  static const String unique = 'unique';
  static const String reference = 'reference';
  static const List<String> all = [version, deleted, unique, reference];
}

/// Canonical storage values for `sync_conflicts.status`.
abstract final class ConflictStatusValues {
  static const String open = 'open';
  static const String resolutionPending = 'resolution_pending';
  static const String resolved = 'resolved';
  static const List<String> all = [open, resolutionPending, resolved];
}

/// Canonical storage values for `sync_conflicts.resolution`.
abstract final class ConflictResolutionValues {
  static const String local = 'local';
  static const String server = 'server';
  static const List<String> all = [local, server];
}
