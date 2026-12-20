import '../constants/cashflow_constants.dart';
import '../database/owner_identity.dart';
import '../errors/financial_failure.dart';
import '../utils/jakarta_date.dart';
import 'sync_protocol.dart';

const syncPullMaxEntries = 200;
const syncPullMaxResponseBytes = 768 * 1024;
const syncPullMaxSequence = 9007199254740991;

final class SyncPullRequest {
  SyncPullRequest({
    required this.owner,
    required this.cursor,
    this.highWater,
    this.pageSize = syncPullMaxEntries,
  }) {
    if (cursor < 0 ||
        cursor > syncPullMaxSequence ||
        (highWater != null &&
            (highWater! < cursor || highWater! > syncPullMaxSequence)) ||
        pageSize < 1 ||
        pageSize > syncPullMaxEntries) {
      _invalid('Jendela pengambilan perubahan tidak valid.');
    }
  }

  final OwnerIdentity owner;
  final int cursor;
  final int? highWater;
  final int pageSize;

  Map<String, Object?> toWireJson() => {
    'protocol_version': 1,
    'owner_id': owner.userId,
    'cursor': cursor,
    'high_water': highWater,
    'page_size': pageSize,
  };
}

final class SyncPullPage {
  const SyncPullPage._({
    required this.request,
    required this.highWater,
    required this.nextCursor,
    required this.entries,
  });

  final SyncPullRequest request;
  final int highWater;
  final int nextCursor;
  final List<SyncJournalEntry> entries;
  bool get complete => nextCursor == highWater;

  factory SyncPullPage.parse(Object? json, SyncPullRequest request) {
    final response = _object(json);
    _keys(response, const {
      'protocol_version',
      'owner_id',
      'high_water',
      'next_cursor',
      'complete',
      'entries',
    });
    final high = _sequence(response['high_water']);
    final next = _sequence(response['next_cursor']);
    final entries = response['entries'];
    if (response['protocol_version'] is! int ||
        response['protocol_version'] != 1 ||
        response['owner_id'] != request.owner.userId ||
        (request.highWater != null && high != request.highWater) ||
        next < request.cursor ||
        next > high ||
        response['complete'] != (next == high) ||
        entries is! List ||
        entries.length > request.pageSize ||
        entries.length != next - request.cursor ||
        (entries.isEmpty && next != high)) {
      _invalid('Halaman perubahan cloud tidak konsisten.');
    }
    final parsed = <SyncJournalEntry>[];
    final versions = <(String, String), int>{};
    for (final (index, value) in entries.indexed) {
      final item = _object(value);
      _keys(item, const {
        'seq',
        'entity_type',
        'entity_id',
        'version',
        'snapshot',
      });
      final seq = _sequence(item['seq']);
      final version = _sequence(item['version']);
      final type = item['entity_type'];
      final id = item['entity_id'];
      if (seq != request.cursor + index + 1 ||
          version == 0 ||
          type is! String ||
          !SyncEntityTypeValues.all.contains(type) ||
          id is! String ||
          !isValidCanonicalUuid(id)) {
        _invalid('Urutan, versi, atau identitas perubahan cloud tidak valid.');
      }
      final previous = versions[(type, id)];
      if (previous != null && version != previous + 1) {
        _invalid('Versi entitas dalam jurnal tidak berurutan.');
      }
      versions[(type, id)] = version;
      final snapshot = _object(item['snapshot']);
      _validateSnapshot(type, id, version, snapshot);
      parsed.add(
        SyncJournalEntry._(seq, type, id, version, Map.unmodifiable(snapshot)),
      );
    }
    return SyncPullPage._(
      request: request,
      highWater: high,
      nextCursor: next,
      entries: List.unmodifiable(parsed),
    );
  }
}

final class SyncJournalEntry {
  const SyncJournalEntry._(
    this.seq,
    this.entityType,
    this.entityId,
    this.version,
    this.snapshot,
  );

  final int seq;
  final String entityType;
  final String entityId;
  final int version;
  final Map<String, Object?> snapshot;
  int? get deletedAt => snapshot['deleted_at'] as int?;
}

Never _invalid(String message) => throw SyncProtocolFailure(message);

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, Object?>) {
    _invalid('Objek respons perubahan cloud tidak valid.');
  }
  return Map.of(value);
}

void _keys(Map<String, Object?> data, Set<String> keys) {
  if (data.length != keys.length || !keys.containsAll(data.keys)) {
    _invalid('Kolom perubahan cloud tidak lengkap atau tidak dikenal.');
  }
}

int _sequence(Object? value) {
  if (value is! int || value < 0 || value > syncPullMaxSequence) {
    _invalid('Kursor atau versi perubahan cloud tidak valid.');
  }
  return value;
}

void _validateSnapshot(
  String type,
  String id,
  int version,
  Map<String, Object?> p,
) {
  const metadata = {'id', 'version', 'created_at', 'updated_at', 'deleted_at'};
  final fields = switch (type) {
    SyncEntityTypeValues.profiles => {
      'display_name',
      'currency',
      'accounting_timezone',
      'appearance',
      'onboarding_completed_at',
    },
    SyncEntityTypeValues.wallets => {
      'name',
      'type',
      'initial_balance',
      'opened_on',
      'icon_key',
      'color_key',
      'archived_at',
    },
    SyncEntityTypeValues.categories => {
      'name',
      'kind',
      'icon_key',
      'color_key',
      'system_key',
      'archived_at',
    },
    SyncEntityTypeValues.transactions => {
      'wallet_id',
      'category_id',
      'kind',
      'amount',
      'occurred_at',
      'occurred_on',
      'note',
      'negative_balance_confirmed',
    },
    SyncEntityTypeValues.transfers => {
      'source_wallet_id',
      'destination_wallet_id',
      'amount',
      'fee_amount',
      'fee_category_id',
      'occurred_at',
      'occurred_on',
      'note',
      'negative_balance_confirmed',
    },
    SyncEntityTypeValues.budgets => {
      'category_id',
      'period_start',
      'limit_amount',
    },
    SyncEntityTypeValues.safeToSpendConfigs => {
      'selection_mode',
      'wallet_ids',
      'planned_obligations',
      'emergency_reserve',
      'next_income_on',
    },
    _ => _invalid('Jenis perubahan cloud tidak dikenal.'),
  };
  _keys(p, {...metadata, ...fields});
  if (p['id'] != id ||
      p['version'] is! int ||
      p['version'] != version ||
      !_time(p['created_at']) ||
      !_time(p['updated_at']) ||
      !_nullableTime(p['deleted_at']) ||
      (p['created_at'] as int) > (p['updated_at'] as int)) {
    _invalid('Metadata snapshot cloud tidak valid.');
  }
  final bool good;
  switch (type) {
    case SyncEntityTypeValues.profiles:
      good =
          _name(p['display_name']) &&
          p['currency'] == kCurrencyCodeIdr &&
          p['accounting_timezone'] == kAccountingTimezone &&
          ProfileAppearanceValues.all.contains(p['appearance']) &&
          _nullableTime(p['onboarding_completed_at']);
    case SyncEntityTypeValues.wallets:
      good =
          _name(p['name']) &&
          WalletTypeValues.all.contains(p['type']) &&
          WalletIconKeyValues.all.contains(p['icon_key']) &&
          ColorKeyValues.all.contains(p['color_key']) &&
          _amount(p['initial_balance']) &&
          _date(p['opened_on']) &&
          _nullableTime(p['archived_at']);
    case SyncEntityTypeValues.categories:
      good =
          _name(p['name']) &&
          CategoryKindValues.all.contains(p['kind']) &&
          CategoryIconKeyValues.all.contains(p['icon_key']) &&
          ColorKeyValues.all.contains(p['color_key']) &&
          _nullableTime(p['archived_at']) &&
          (p['system_key'] == null ||
              (p['system_key'] == CategorySystemKeyValues.transferFee &&
                  p['kind'] == CategoryKindValues.expense &&
                  p['archived_at'] == null &&
                  p['deleted_at'] == null));
    case SyncEntityTypeValues.transactions:
      good =
          _uuid(p['wallet_id']) &&
          _uuid(p['category_id']) &&
          TransactionKindValues.all.contains(p['kind']) &&
          _amount(p['amount'], min: 1) &&
          _movement(p);
    case SyncEntityTypeValues.transfers:
      good =
          _uuid(p['source_wallet_id']) &&
          _uuid(p['destination_wallet_id']) &&
          p['source_wallet_id'] != p['destination_wallet_id'] &&
          _amount(p['amount'], min: 1) &&
          _amount(p['fee_amount']) &&
          (p['fee_amount'] == 0
              ? p['fee_category_id'] == null
              : _uuid(p['fee_category_id'])) &&
          _movement(p);
    case SyncEntityTypeValues.budgets:
      good =
          _uuid(p['category_id']) &&
          _date(p['period_start']) &&
          (p['period_start'] as String).endsWith('-01') &&
          _amount(p['limit_amount'], min: 1);
    case SyncEntityTypeValues.safeToSpendConfigs:
      final walletIds = p['wallet_ids'];
      good =
          _walletIds(walletIds) &&
          _amount(p['planned_obligations']) &&
          _amount(p['emergency_reserve']) &&
          _date(p['next_income_on']) &&
          switch (p['selection_mode']) {
            SafeToSpendSelectionModeValues.allActive =>
              (walletIds as List).isEmpty,
            SafeToSpendSelectionModeValues.selected =>
              (walletIds as List).isNotEmpty || p['deleted_at'] != null,
            _ => false,
          };
      if (good) p['wallet_ids'] = List<String>.unmodifiable(walletIds as List);
    default:
      good = false;
  }
  if (!good) _invalid('Nilai snapshot cloud tidak sesuai dengan aturan data.');
}

bool _time(Object? value) =>
    value is int && value >= -8640000000000000 && value <= 8640000000000000;
bool _nullableTime(Object? value) => value == null || _time(value);
bool _uuid(Object? value) => value is String && isValidCanonicalUuid(value);
bool _amount(Object? value, {int min = 0}) =>
    value is int && value >= min && value <= kMaxIndividualAmount;
bool _text(Object? value, int limit) =>
    value is String && !value.contains('\u0000') && value.runes.length <= limit;
bool _name(Object? value) =>
    value is String &&
    value.isNotEmpty &&
    value.trim() == value &&
    _text(value, kMaxNameLength);

bool _date(Object? value) {
  if (value is! String) return false;
  try {
    return JakartaDate.parse(value).toIsoDate() == value;
  } on InvalidDateFailure {
    return false;
  }
}

bool _movement(Map<String, Object?> data) {
  final timestamp = data['occurred_at'];
  if (!_time(timestamp) ||
      !_date(data['occurred_on']) ||
      !_text(data['note'], kMaxNoteLength) ||
      data['negative_balance_confirmed'] is! bool) {
    return false;
  }
  // Use Jakarta's fixed UTC+7 projection, also used by the source schema.
  final jakartaMillis =
      (timestamp as int) + const Duration(hours: 7).inMilliseconds;
  if (!_time(jakartaMillis)) return false;
  try {
    return JakartaDate.fromUtcEpochMs(timestamp).toIsoDate() ==
        data['occurred_on'];
  } on InvalidDateFailure {
    return false;
  }
}

bool _walletIds(Object? value) {
  if (value is! List || value.length > 200) return false;
  var previous = '';
  for (final id in value) {
    if (id is! String || !_uuid(id) || id.compareTo(previous) <= 0) {
      return false;
    }
    previous = id;
  }
  return true;
}
