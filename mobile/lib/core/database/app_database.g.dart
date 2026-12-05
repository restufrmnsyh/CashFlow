// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class Wallets extends Table with TableInfo<Wallets, Wallet> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Wallets(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(name) = \'text\' AND trim(name) = name AND length(name) BETWEEN 1 AND 80)',
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(type) = \'text\' AND type IN (\'cash\', \'bank\', \'ewallet\'))',
  );
  static const VerificationMeta _initialBalanceMeta = const VerificationMeta(
    'initialBalance',
  );
  late final GeneratedColumn<int> initialBalance = GeneratedColumn<int>(
    'initial_balance',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(initial_balance) = \'integer\' AND initial_balance >= 0 AND initial_balance <= 1000000000000)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _openedOnMeta = const VerificationMeta(
    'openedOn',
  );
  late final GeneratedColumn<String> openedOn = GeneratedColumn<String>(
    'opened_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(opened_on) = \'text\' AND length(opened_on) = 10 AND opened_on GLOB \'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\' AND date(opened_on) = opened_on)',
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(icon_key) = \'text\' AND icon_key IN (\'wallet\', \'bank\', \'cash\'))',
  );
  static const VerificationMeta _colorKeyMeta = const VerificationMeta(
    'colorKey',
  );
  late final GeneratedColumn<String> colorKey = GeneratedColumn<String>(
    'color_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(color_key) = \'text\' AND color_key IN (\'indigo\', \'green\', \'red\', \'amber\'))',
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  late final GeneratedColumn<int> archivedAt = GeneratedColumn<int>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (archived_at IS NULL OR typeof(archived_at) = \'integer\')',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (deleted_at IS NULL OR typeof(deleted_at) = \'integer\')',
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(version) = \'integer\' AND version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    name,
    type,
    initialBalance,
    openedOn,
    iconKey,
    colorKey,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'wallets';
  @override
  VerificationContext validateIntegrity(
    Insertable<Wallet> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('initial_balance')) {
      context.handle(
        _initialBalanceMeta,
        initialBalance.isAcceptableOrUnknown(
          data['initial_balance']!,
          _initialBalanceMeta,
        ),
      );
    }
    if (data.containsKey('opened_on')) {
      context.handle(
        _openedOnMeta,
        openedOn.isAcceptableOrUnknown(data['opened_on']!, _openedOnMeta),
      );
    } else if (isInserting) {
      context.missing(_openedOnMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_iconKeyMeta);
    }
    if (data.containsKey('color_key')) {
      context.handle(
        _colorKeyMeta,
        colorKey.isAcceptableOrUnknown(data['color_key']!, _colorKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_colorKeyMeta);
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, id},
  ];
  @override
  Wallet map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Wallet(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      initialBalance: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}initial_balance'],
      )!,
      openedOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}opened_on'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      colorKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_key'],
      )!,
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}archived_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  Wallets createAlias(String alias) {
    return Wallets(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const ['UNIQUE(user_id, id)'];
  @override
  bool get dontWriteConstraints => true;
}

class Wallet extends DataClass implements Insertable<Wallet> {
  final String id;
  final String userId;
  final String name;
  final String type;
  final int initialBalance;
  final String openedOn;
  final String iconKey;
  final String colorKey;
  final int? archivedAt;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  const Wallet({
    required this.id,
    required this.userId,
    required this.name,
    required this.type,
    required this.initialBalance,
    required this.openedOn,
    required this.iconKey,
    required this.colorKey,
    this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['name'] = Variable<String>(name);
    map['type'] = Variable<String>(type);
    map['initial_balance'] = Variable<int>(initialBalance);
    map['opened_on'] = Variable<String>(openedOn);
    map['icon_key'] = Variable<String>(iconKey);
    map['color_key'] = Variable<String>(colorKey);
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<int>(archivedAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['version'] = Variable<int>(version);
    return map;
  }

  WalletsCompanion toCompanion(bool nullToAbsent) {
    return WalletsCompanion(
      id: Value(id),
      userId: Value(userId),
      name: Value(name),
      type: Value(type),
      initialBalance: Value(initialBalance),
      openedOn: Value(openedOn),
      iconKey: Value(iconKey),
      colorKey: Value(colorKey),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      version: Value(version),
    );
  }

  factory Wallet.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Wallet(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      name: serializer.fromJson<String>(json['name']),
      type: serializer.fromJson<String>(json['type']),
      initialBalance: serializer.fromJson<int>(json['initial_balance']),
      openedOn: serializer.fromJson<String>(json['opened_on']),
      iconKey: serializer.fromJson<String>(json['icon_key']),
      colorKey: serializer.fromJson<String>(json['color_key']),
      archivedAt: serializer.fromJson<int?>(json['archived_at']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'name': serializer.toJson<String>(name),
      'type': serializer.toJson<String>(type),
      'initial_balance': serializer.toJson<int>(initialBalance),
      'opened_on': serializer.toJson<String>(openedOn),
      'icon_key': serializer.toJson<String>(iconKey),
      'color_key': serializer.toJson<String>(colorKey),
      'archived_at': serializer.toJson<int?>(archivedAt),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  Wallet copyWith({
    String? id,
    String? userId,
    String? name,
    String? type,
    int? initialBalance,
    String? openedOn,
    String? iconKey,
    String? colorKey,
    Value<int?> archivedAt = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? version,
  }) => Wallet(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    name: name ?? this.name,
    type: type ?? this.type,
    initialBalance: initialBalance ?? this.initialBalance,
    openedOn: openedOn ?? this.openedOn,
    iconKey: iconKey ?? this.iconKey,
    colorKey: colorKey ?? this.colorKey,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    version: version ?? this.version,
  );
  Wallet copyWithCompanion(WalletsCompanion data) {
    return Wallet(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      name: data.name.present ? data.name.value : this.name,
      type: data.type.present ? data.type.value : this.type,
      initialBalance: data.initialBalance.present
          ? data.initialBalance.value
          : this.initialBalance,
      openedOn: data.openedOn.present ? data.openedOn.value : this.openedOn,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorKey: data.colorKey.present ? data.colorKey.value : this.colorKey,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Wallet(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('initialBalance: $initialBalance, ')
          ..write('openedOn: $openedOn, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorKey: $colorKey, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    name,
    type,
    initialBalance,
    openedOn,
    iconKey,
    colorKey,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Wallet &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.name == this.name &&
          other.type == this.type &&
          other.initialBalance == this.initialBalance &&
          other.openedOn == this.openedOn &&
          other.iconKey == this.iconKey &&
          other.colorKey == this.colorKey &&
          other.archivedAt == this.archivedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.version == this.version);
}

class WalletsCompanion extends UpdateCompanion<Wallet> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> name;
  final Value<String> type;
  final Value<int> initialBalance;
  final Value<String> openedOn;
  final Value<String> iconKey;
  final Value<String> colorKey;
  final Value<int?> archivedAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> version;
  final Value<int> rowid;
  const WalletsCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.name = const Value.absent(),
    this.type = const Value.absent(),
    this.initialBalance = const Value.absent(),
    this.openedOn = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorKey = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WalletsCompanion.insert({
    required String id,
    required String userId,
    required String name,
    required String type,
    this.initialBalance = const Value.absent(),
    required String openedOn,
    required String iconKey,
    required String colorKey,
    this.archivedAt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       name = Value(name),
       type = Value(type),
       openedOn = Value(openedOn),
       iconKey = Value(iconKey),
       colorKey = Value(colorKey),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Wallet> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? name,
    Expression<String>? type,
    Expression<int>? initialBalance,
    Expression<String>? openedOn,
    Expression<String>? iconKey,
    Expression<String>? colorKey,
    Expression<int>? archivedAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (name != null) 'name': name,
      if (type != null) 'type': type,
      if (initialBalance != null) 'initial_balance': initialBalance,
      if (openedOn != null) 'opened_on': openedOn,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorKey != null) 'color_key': colorKey,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WalletsCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? name,
    Value<String>? type,
    Value<int>? initialBalance,
    Value<String>? openedOn,
    Value<String>? iconKey,
    Value<String>? colorKey,
    Value<int?>? archivedAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return WalletsCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      type: type ?? this.type,
      initialBalance: initialBalance ?? this.initialBalance,
      openedOn: openedOn ?? this.openedOn,
      iconKey: iconKey ?? this.iconKey,
      colorKey: colorKey ?? this.colorKey,
      archivedAt: archivedAt ?? this.archivedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (initialBalance.present) {
      map['initial_balance'] = Variable<int>(initialBalance.value);
    }
    if (openedOn.present) {
      map['opened_on'] = Variable<String>(openedOn.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorKey.present) {
      map['color_key'] = Variable<String>(colorKey.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<int>(archivedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WalletsCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('initialBalance: $initialBalance, ')
          ..write('openedOn: $openedOn, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorKey: $colorKey, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Categories extends Table with TableInfo<Categories, Category> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Categories(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(name) = \'text\' AND trim(name) = name AND length(name) BETWEEN 1 AND 80)',
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(kind) = \'text\' AND kind IN (\'income\', \'expense\'))',
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(icon_key) = \'text\' AND icon_key IN (\'food\', \'shopping\', \'transport\', \'briefcase\', \'income\', \'expense\', \'transfer\'))',
  );
  static const VerificationMeta _colorKeyMeta = const VerificationMeta(
    'colorKey',
  );
  late final GeneratedColumn<String> colorKey = GeneratedColumn<String>(
    'color_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(color_key) = \'text\' AND color_key IN (\'indigo\', \'green\', \'red\', \'amber\'))',
  );
  static const VerificationMeta _systemKeyMeta = const VerificationMeta(
    'systemKey',
  );
  late final GeneratedColumn<String> systemKey = GeneratedColumn<String>(
    'system_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (system_key IS NULL OR(typeof(system_key) = \'text\' AND system_key IN (\'transfer_fee\')))',
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  late final GeneratedColumn<int> archivedAt = GeneratedColumn<int>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (archived_at IS NULL OR typeof(archived_at) = \'integer\')',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (deleted_at IS NULL OR typeof(deleted_at) = \'integer\')',
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(version) = \'integer\' AND version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    name,
    kind,
    iconKey,
    colorKey,
    systemKey,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<Category> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_iconKeyMeta);
    }
    if (data.containsKey('color_key')) {
      context.handle(
        _colorKeyMeta,
        colorKey.isAcceptableOrUnknown(data['color_key']!, _colorKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_colorKeyMeta);
    }
    if (data.containsKey('system_key')) {
      context.handle(
        _systemKeyMeta,
        systemKey.isAcceptableOrUnknown(data['system_key']!, _systemKeyMeta),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, id},
  ];
  @override
  Category map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Category(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      colorKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_key'],
      )!,
      systemKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}system_key'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}archived_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  Categories createAlias(String alias) {
    return Categories(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'CHECK(system_key IS NULL OR(kind = \'expense\' AND archived_at IS NULL AND deleted_at IS NULL))',
    'UNIQUE(user_id, id)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Category extends DataClass implements Insertable<Category> {
  final String id;
  final String userId;
  final String name;
  final String kind;
  final String iconKey;
  final String colorKey;
  final String? systemKey;
  final int? archivedAt;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  const Category({
    required this.id,
    required this.userId,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorKey,
    this.systemKey,
    this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['name'] = Variable<String>(name);
    map['kind'] = Variable<String>(kind);
    map['icon_key'] = Variable<String>(iconKey);
    map['color_key'] = Variable<String>(colorKey);
    if (!nullToAbsent || systemKey != null) {
      map['system_key'] = Variable<String>(systemKey);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<int>(archivedAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['version'] = Variable<int>(version);
    return map;
  }

  CategoriesCompanion toCompanion(bool nullToAbsent) {
    return CategoriesCompanion(
      id: Value(id),
      userId: Value(userId),
      name: Value(name),
      kind: Value(kind),
      iconKey: Value(iconKey),
      colorKey: Value(colorKey),
      systemKey: systemKey == null && nullToAbsent
          ? const Value.absent()
          : Value(systemKey),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      version: Value(version),
    );
  }

  factory Category.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Category(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      name: serializer.fromJson<String>(json['name']),
      kind: serializer.fromJson<String>(json['kind']),
      iconKey: serializer.fromJson<String>(json['icon_key']),
      colorKey: serializer.fromJson<String>(json['color_key']),
      systemKey: serializer.fromJson<String?>(json['system_key']),
      archivedAt: serializer.fromJson<int?>(json['archived_at']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'name': serializer.toJson<String>(name),
      'kind': serializer.toJson<String>(kind),
      'icon_key': serializer.toJson<String>(iconKey),
      'color_key': serializer.toJson<String>(colorKey),
      'system_key': serializer.toJson<String?>(systemKey),
      'archived_at': serializer.toJson<int?>(archivedAt),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  Category copyWith({
    String? id,
    String? userId,
    String? name,
    String? kind,
    String? iconKey,
    String? colorKey,
    Value<String?> systemKey = const Value.absent(),
    Value<int?> archivedAt = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? version,
  }) => Category(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    iconKey: iconKey ?? this.iconKey,
    colorKey: colorKey ?? this.colorKey,
    systemKey: systemKey.present ? systemKey.value : this.systemKey,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    version: version ?? this.version,
  );
  Category copyWithCompanion(CategoriesCompanion data) {
    return Category(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      name: data.name.present ? data.name.value : this.name,
      kind: data.kind.present ? data.kind.value : this.kind,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorKey: data.colorKey.present ? data.colorKey.value : this.colorKey,
      systemKey: data.systemKey.present ? data.systemKey.value : this.systemKey,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Category(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorKey: $colorKey, ')
          ..write('systemKey: $systemKey, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    name,
    kind,
    iconKey,
    colorKey,
    systemKey,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Category &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.name == this.name &&
          other.kind == this.kind &&
          other.iconKey == this.iconKey &&
          other.colorKey == this.colorKey &&
          other.systemKey == this.systemKey &&
          other.archivedAt == this.archivedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.version == this.version);
}

class CategoriesCompanion extends UpdateCompanion<Category> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> name;
  final Value<String> kind;
  final Value<String> iconKey;
  final Value<String> colorKey;
  final Value<String?> systemKey;
  final Value<int?> archivedAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> version;
  final Value<int> rowid;
  const CategoriesCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.name = const Value.absent(),
    this.kind = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorKey = const Value.absent(),
    this.systemKey = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CategoriesCompanion.insert({
    required String id,
    required String userId,
    required String name,
    required String kind,
    required String iconKey,
    required String colorKey,
    this.systemKey = const Value.absent(),
    this.archivedAt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       name = Value(name),
       kind = Value(kind),
       iconKey = Value(iconKey),
       colorKey = Value(colorKey),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Category> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? name,
    Expression<String>? kind,
    Expression<String>? iconKey,
    Expression<String>? colorKey,
    Expression<String>? systemKey,
    Expression<int>? archivedAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (name != null) 'name': name,
      if (kind != null) 'kind': kind,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorKey != null) 'color_key': colorKey,
      if (systemKey != null) 'system_key': systemKey,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CategoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? name,
    Value<String>? kind,
    Value<String>? iconKey,
    Value<String>? colorKey,
    Value<String?>? systemKey,
    Value<int?>? archivedAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return CategoriesCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      iconKey: iconKey ?? this.iconKey,
      colorKey: colorKey ?? this.colorKey,
      systemKey: systemKey ?? this.systemKey,
      archivedAt: archivedAt ?? this.archivedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorKey.present) {
      map['color_key'] = Variable<String>(colorKey.value);
    }
    if (systemKey.present) {
      map['system_key'] = Variable<String>(systemKey.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<int>(archivedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoriesCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorKey: $colorKey, ')
          ..write('systemKey: $systemKey, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Transactions extends Table with TableInfo<Transactions, Transaction> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Transactions(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _walletIdMeta = const VerificationMeta(
    'walletId',
  );
  late final GeneratedColumn<String> walletId = GeneratedColumn<String>(
    'wallet_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(wallet_id) = \'text\' AND length(wallet_id) = 36 AND wallet_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(category_id) = \'text\' AND length(category_id) = 36 AND category_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(kind) = \'text\' AND kind IN (\'income\', \'expense\'))',
  );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  late final GeneratedColumn<int> amount = GeneratedColumn<int>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(amount) = \'integer\' AND amount >= 1 AND amount <= 1000000000000)',
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(occurred_at) = \'integer\')',
  );
  static const VerificationMeta _occurredOnMeta = const VerificationMeta(
    'occurredOn',
  );
  late final GeneratedColumn<String> occurredOn = GeneratedColumn<String>(
    'occurred_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(occurred_on) = \'text\' AND length(occurred_on) = 10 AND occurred_on GLOB \'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\' AND date(occurred_on) = occurred_on)',
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\' CHECK (typeof(note) = \'text\' AND length(note) <= 500)',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _negativeBalanceConfirmedMeta =
      const VerificationMeta('negativeBalanceConfirmed');
  late final GeneratedColumn<bool> negativeBalanceConfirmed =
      GeneratedColumn<bool>(
        'negative_balance_confirmed',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(negative_balance_confirmed) = \'integer\' AND negative_balance_confirmed IN (0, 1))',
        defaultValue: const CustomExpression('0'),
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (deleted_at IS NULL OR typeof(deleted_at) = \'integer\')',
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(version) = \'integer\' AND version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    walletId,
    categoryId,
    kind,
    amount,
    occurredAt,
    occurredOn,
    note,
    negativeBalanceConfirmed,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<Transaction> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('wallet_id')) {
      context.handle(
        _walletIdMeta,
        walletId.isAcceptableOrUnknown(data['wallet_id']!, _walletIdMeta),
      );
    } else if (isInserting) {
      context.missing(_walletIdMeta);
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('occurred_on')) {
      context.handle(
        _occurredOnMeta,
        occurredOn.isAcceptableOrUnknown(data['occurred_on']!, _occurredOnMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredOnMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('negative_balance_confirmed')) {
      context.handle(
        _negativeBalanceConfirmedMeta,
        negativeBalanceConfirmed.isAcceptableOrUnknown(
          data['negative_balance_confirmed']!,
          _negativeBalanceConfirmedMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, id},
  ];
  @override
  Transaction map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Transaction(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      walletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wallet_id'],
      )!,
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      occurredOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurred_on'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      negativeBalanceConfirmed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}negative_balance_confirmed'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  Transactions createAlias(String alias) {
    return Transactions(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(user_id, id)',
    'FOREIGN KEY(user_id, wallet_id)REFERENCES wallets(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
    'FOREIGN KEY(user_id, category_id)REFERENCES categories(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Transaction extends DataClass implements Insertable<Transaction> {
  final String id;
  final String userId;
  final String walletId;
  final String categoryId;
  final String kind;
  final int amount;
  final int occurredAt;
  final String occurredOn;
  final String note;
  final bool negativeBalanceConfirmed;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  const Transaction({
    required this.id,
    required this.userId,
    required this.walletId,
    required this.categoryId,
    required this.kind,
    required this.amount,
    required this.occurredAt,
    required this.occurredOn,
    required this.note,
    required this.negativeBalanceConfirmed,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['wallet_id'] = Variable<String>(walletId);
    map['category_id'] = Variable<String>(categoryId);
    map['kind'] = Variable<String>(kind);
    map['amount'] = Variable<int>(amount);
    map['occurred_at'] = Variable<int>(occurredAt);
    map['occurred_on'] = Variable<String>(occurredOn);
    map['note'] = Variable<String>(note);
    map['negative_balance_confirmed'] = Variable<bool>(
      negativeBalanceConfirmed,
    );
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['version'] = Variable<int>(version);
    return map;
  }

  TransactionsCompanion toCompanion(bool nullToAbsent) {
    return TransactionsCompanion(
      id: Value(id),
      userId: Value(userId),
      walletId: Value(walletId),
      categoryId: Value(categoryId),
      kind: Value(kind),
      amount: Value(amount),
      occurredAt: Value(occurredAt),
      occurredOn: Value(occurredOn),
      note: Value(note),
      negativeBalanceConfirmed: Value(negativeBalanceConfirmed),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      version: Value(version),
    );
  }

  factory Transaction.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Transaction(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      walletId: serializer.fromJson<String>(json['wallet_id']),
      categoryId: serializer.fromJson<String>(json['category_id']),
      kind: serializer.fromJson<String>(json['kind']),
      amount: serializer.fromJson<int>(json['amount']),
      occurredAt: serializer.fromJson<int>(json['occurred_at']),
      occurredOn: serializer.fromJson<String>(json['occurred_on']),
      note: serializer.fromJson<String>(json['note']),
      negativeBalanceConfirmed: serializer.fromJson<bool>(
        json['negative_balance_confirmed'],
      ),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'wallet_id': serializer.toJson<String>(walletId),
      'category_id': serializer.toJson<String>(categoryId),
      'kind': serializer.toJson<String>(kind),
      'amount': serializer.toJson<int>(amount),
      'occurred_at': serializer.toJson<int>(occurredAt),
      'occurred_on': serializer.toJson<String>(occurredOn),
      'note': serializer.toJson<String>(note),
      'negative_balance_confirmed': serializer.toJson<bool>(
        negativeBalanceConfirmed,
      ),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  Transaction copyWith({
    String? id,
    String? userId,
    String? walletId,
    String? categoryId,
    String? kind,
    int? amount,
    int? occurredAt,
    String? occurredOn,
    String? note,
    bool? negativeBalanceConfirmed,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? version,
  }) => Transaction(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    walletId: walletId ?? this.walletId,
    categoryId: categoryId ?? this.categoryId,
    kind: kind ?? this.kind,
    amount: amount ?? this.amount,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
    note: note ?? this.note,
    negativeBalanceConfirmed:
        negativeBalanceConfirmed ?? this.negativeBalanceConfirmed,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    version: version ?? this.version,
  );
  Transaction copyWithCompanion(TransactionsCompanion data) {
    return Transaction(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      walletId: data.walletId.present ? data.walletId.value : this.walletId,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      kind: data.kind.present ? data.kind.value : this.kind,
      amount: data.amount.present ? data.amount.value : this.amount,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      occurredOn: data.occurredOn.present
          ? data.occurredOn.value
          : this.occurredOn,
      note: data.note.present ? data.note.value : this.note,
      negativeBalanceConfirmed: data.negativeBalanceConfirmed.present
          ? data.negativeBalanceConfirmed.value
          : this.negativeBalanceConfirmed,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Transaction(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('walletId: $walletId, ')
          ..write('categoryId: $categoryId, ')
          ..write('kind: $kind, ')
          ..write('amount: $amount, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('occurredOn: $occurredOn, ')
          ..write('note: $note, ')
          ..write('negativeBalanceConfirmed: $negativeBalanceConfirmed, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    walletId,
    categoryId,
    kind,
    amount,
    occurredAt,
    occurredOn,
    note,
    negativeBalanceConfirmed,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Transaction &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.walletId == this.walletId &&
          other.categoryId == this.categoryId &&
          other.kind == this.kind &&
          other.amount == this.amount &&
          other.occurredAt == this.occurredAt &&
          other.occurredOn == this.occurredOn &&
          other.note == this.note &&
          other.negativeBalanceConfirmed == this.negativeBalanceConfirmed &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.version == this.version);
}

class TransactionsCompanion extends UpdateCompanion<Transaction> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> walletId;
  final Value<String> categoryId;
  final Value<String> kind;
  final Value<int> amount;
  final Value<int> occurredAt;
  final Value<String> occurredOn;
  final Value<String> note;
  final Value<bool> negativeBalanceConfirmed;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> version;
  final Value<int> rowid;
  const TransactionsCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.walletId = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.kind = const Value.absent(),
    this.amount = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.occurredOn = const Value.absent(),
    this.note = const Value.absent(),
    this.negativeBalanceConfirmed = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionsCompanion.insert({
    required String id,
    required String userId,
    required String walletId,
    required String categoryId,
    required String kind,
    required int amount,
    required int occurredAt,
    required String occurredOn,
    this.note = const Value.absent(),
    this.negativeBalanceConfirmed = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       walletId = Value(walletId),
       categoryId = Value(categoryId),
       kind = Value(kind),
       amount = Value(amount),
       occurredAt = Value(occurredAt),
       occurredOn = Value(occurredOn),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Transaction> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? walletId,
    Expression<String>? categoryId,
    Expression<String>? kind,
    Expression<int>? amount,
    Expression<int>? occurredAt,
    Expression<String>? occurredOn,
    Expression<String>? note,
    Expression<bool>? negativeBalanceConfirmed,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (walletId != null) 'wallet_id': walletId,
      if (categoryId != null) 'category_id': categoryId,
      if (kind != null) 'kind': kind,
      if (amount != null) 'amount': amount,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (occurredOn != null) 'occurred_on': occurredOn,
      if (note != null) 'note': note,
      if (negativeBalanceConfirmed != null)
        'negative_balance_confirmed': negativeBalanceConfirmed,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionsCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? walletId,
    Value<String>? categoryId,
    Value<String>? kind,
    Value<int>? amount,
    Value<int>? occurredAt,
    Value<String>? occurredOn,
    Value<String>? note,
    Value<bool>? negativeBalanceConfirmed,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return TransactionsCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      walletId: walletId ?? this.walletId,
      categoryId: categoryId ?? this.categoryId,
      kind: kind ?? this.kind,
      amount: amount ?? this.amount,
      occurredAt: occurredAt ?? this.occurredAt,
      occurredOn: occurredOn ?? this.occurredOn,
      note: note ?? this.note,
      negativeBalanceConfirmed:
          negativeBalanceConfirmed ?? this.negativeBalanceConfirmed,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (walletId.present) {
      map['wallet_id'] = Variable<String>(walletId.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (amount.present) {
      map['amount'] = Variable<int>(amount.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<int>(occurredAt.value);
    }
    if (occurredOn.present) {
      map['occurred_on'] = Variable<String>(occurredOn.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (negativeBalanceConfirmed.present) {
      map['negative_balance_confirmed'] = Variable<bool>(
        negativeBalanceConfirmed.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionsCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('walletId: $walletId, ')
          ..write('categoryId: $categoryId, ')
          ..write('kind: $kind, ')
          ..write('amount: $amount, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('occurredOn: $occurredOn, ')
          ..write('note: $note, ')
          ..write('negativeBalanceConfirmed: $negativeBalanceConfirmed, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Transfers extends Table with TableInfo<Transfers, Transfer> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Transfers(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _sourceWalletIdMeta = const VerificationMeta(
    'sourceWalletId',
  );
  late final GeneratedColumn<String> sourceWalletId = GeneratedColumn<String>(
    'source_wallet_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(source_wallet_id) = \'text\' AND length(source_wallet_id) = 36 AND source_wallet_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _destinationWalletIdMeta =
      const VerificationMeta('destinationWalletId');
  late final GeneratedColumn<String> destinationWalletId =
      GeneratedColumn<String>(
        'destination_wallet_id',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL CHECK (typeof(destination_wallet_id) = \'text\' AND length(destination_wallet_id) = 36 AND destination_wallet_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
      );
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  late final GeneratedColumn<int> amount = GeneratedColumn<int>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(amount) = \'integer\' AND amount >= 1 AND amount <= 1000000000000)',
  );
  static const VerificationMeta _feeAmountMeta = const VerificationMeta(
    'feeAmount',
  );
  late final GeneratedColumn<int> feeAmount = GeneratedColumn<int>(
    'fee_amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(fee_amount) = \'integer\' AND fee_amount >= 0 AND fee_amount <= 1000000000000)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _feeCategoryIdMeta = const VerificationMeta(
    'feeCategoryId',
  );
  late final GeneratedColumn<String> feeCategoryId = GeneratedColumn<String>(
    'fee_category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (fee_category_id IS NULL OR(typeof(fee_category_id) = \'text\' AND length(fee_category_id) = 36 AND fee_category_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\'))',
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(occurred_at) = \'integer\')',
  );
  static const VerificationMeta _occurredOnMeta = const VerificationMeta(
    'occurredOn',
  );
  late final GeneratedColumn<String> occurredOn = GeneratedColumn<String>(
    'occurred_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(occurred_on) = \'text\' AND length(occurred_on) = 10 AND occurred_on GLOB \'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\' AND date(occurred_on) = occurred_on)',
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\' CHECK (typeof(note) = \'text\' AND length(note) <= 500)',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _negativeBalanceConfirmedMeta =
      const VerificationMeta('negativeBalanceConfirmed');
  late final GeneratedColumn<bool> negativeBalanceConfirmed =
      GeneratedColumn<bool>(
        'negative_balance_confirmed',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(negative_balance_confirmed) = \'integer\' AND negative_balance_confirmed IN (0, 1))',
        defaultValue: const CustomExpression('0'),
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (deleted_at IS NULL OR typeof(deleted_at) = \'integer\')',
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(version) = \'integer\' AND version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    sourceWalletId,
    destinationWalletId,
    amount,
    feeAmount,
    feeCategoryId,
    occurredAt,
    occurredOn,
    note,
    negativeBalanceConfirmed,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transfers';
  @override
  VerificationContext validateIntegrity(
    Insertable<Transfer> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('source_wallet_id')) {
      context.handle(
        _sourceWalletIdMeta,
        sourceWalletId.isAcceptableOrUnknown(
          data['source_wallet_id']!,
          _sourceWalletIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sourceWalletIdMeta);
    }
    if (data.containsKey('destination_wallet_id')) {
      context.handle(
        _destinationWalletIdMeta,
        destinationWalletId.isAcceptableOrUnknown(
          data['destination_wallet_id']!,
          _destinationWalletIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_destinationWalletIdMeta);
    }
    if (data.containsKey('amount')) {
      context.handle(
        _amountMeta,
        amount.isAcceptableOrUnknown(data['amount']!, _amountMeta),
      );
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('fee_amount')) {
      context.handle(
        _feeAmountMeta,
        feeAmount.isAcceptableOrUnknown(data['fee_amount']!, _feeAmountMeta),
      );
    }
    if (data.containsKey('fee_category_id')) {
      context.handle(
        _feeCategoryIdMeta,
        feeCategoryId.isAcceptableOrUnknown(
          data['fee_category_id']!,
          _feeCategoryIdMeta,
        ),
      );
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('occurred_on')) {
      context.handle(
        _occurredOnMeta,
        occurredOn.isAcceptableOrUnknown(data['occurred_on']!, _occurredOnMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredOnMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('negative_balance_confirmed')) {
      context.handle(
        _negativeBalanceConfirmedMeta,
        negativeBalanceConfirmed.isAcceptableOrUnknown(
          data['negative_balance_confirmed']!,
          _negativeBalanceConfirmedMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, id},
  ];
  @override
  Transfer map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Transfer(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      sourceWalletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_wallet_id'],
      )!,
      destinationWalletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}destination_wallet_id'],
      )!,
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount'],
      )!,
      feeAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fee_amount'],
      )!,
      feeCategoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fee_category_id'],
      ),
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      occurredOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurred_on'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      negativeBalanceConfirmed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}negative_balance_confirmed'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  Transfers createAlias(String alias) {
    return Transfers(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(user_id, id)',
    'CHECK(source_wallet_id <> destination_wallet_id)',
    'CHECK((fee_amount = 0 AND fee_category_id IS NULL)OR(fee_amount > 0 AND fee_category_id IS NOT NULL))',
    'FOREIGN KEY(user_id, source_wallet_id)REFERENCES wallets(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
    'FOREIGN KEY(user_id, destination_wallet_id)REFERENCES wallets(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
    'FOREIGN KEY(user_id, fee_category_id)REFERENCES categories(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Transfer extends DataClass implements Insertable<Transfer> {
  final String id;
  final String userId;
  final String sourceWalletId;
  final String destinationWalletId;
  final int amount;
  final int feeAmount;
  final String? feeCategoryId;
  final int occurredAt;
  final String occurredOn;
  final String note;
  final bool negativeBalanceConfirmed;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  const Transfer({
    required this.id,
    required this.userId,
    required this.sourceWalletId,
    required this.destinationWalletId,
    required this.amount,
    required this.feeAmount,
    this.feeCategoryId,
    required this.occurredAt,
    required this.occurredOn,
    required this.note,
    required this.negativeBalanceConfirmed,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['source_wallet_id'] = Variable<String>(sourceWalletId);
    map['destination_wallet_id'] = Variable<String>(destinationWalletId);
    map['amount'] = Variable<int>(amount);
    map['fee_amount'] = Variable<int>(feeAmount);
    if (!nullToAbsent || feeCategoryId != null) {
      map['fee_category_id'] = Variable<String>(feeCategoryId);
    }
    map['occurred_at'] = Variable<int>(occurredAt);
    map['occurred_on'] = Variable<String>(occurredOn);
    map['note'] = Variable<String>(note);
    map['negative_balance_confirmed'] = Variable<bool>(
      negativeBalanceConfirmed,
    );
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['version'] = Variable<int>(version);
    return map;
  }

  TransfersCompanion toCompanion(bool nullToAbsent) {
    return TransfersCompanion(
      id: Value(id),
      userId: Value(userId),
      sourceWalletId: Value(sourceWalletId),
      destinationWalletId: Value(destinationWalletId),
      amount: Value(amount),
      feeAmount: Value(feeAmount),
      feeCategoryId: feeCategoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(feeCategoryId),
      occurredAt: Value(occurredAt),
      occurredOn: Value(occurredOn),
      note: Value(note),
      negativeBalanceConfirmed: Value(negativeBalanceConfirmed),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      version: Value(version),
    );
  }

  factory Transfer.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Transfer(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      sourceWalletId: serializer.fromJson<String>(json['source_wallet_id']),
      destinationWalletId: serializer.fromJson<String>(
        json['destination_wallet_id'],
      ),
      amount: serializer.fromJson<int>(json['amount']),
      feeAmount: serializer.fromJson<int>(json['fee_amount']),
      feeCategoryId: serializer.fromJson<String?>(json['fee_category_id']),
      occurredAt: serializer.fromJson<int>(json['occurred_at']),
      occurredOn: serializer.fromJson<String>(json['occurred_on']),
      note: serializer.fromJson<String>(json['note']),
      negativeBalanceConfirmed: serializer.fromJson<bool>(
        json['negative_balance_confirmed'],
      ),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'source_wallet_id': serializer.toJson<String>(sourceWalletId),
      'destination_wallet_id': serializer.toJson<String>(destinationWalletId),
      'amount': serializer.toJson<int>(amount),
      'fee_amount': serializer.toJson<int>(feeAmount),
      'fee_category_id': serializer.toJson<String?>(feeCategoryId),
      'occurred_at': serializer.toJson<int>(occurredAt),
      'occurred_on': serializer.toJson<String>(occurredOn),
      'note': serializer.toJson<String>(note),
      'negative_balance_confirmed': serializer.toJson<bool>(
        negativeBalanceConfirmed,
      ),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  Transfer copyWith({
    String? id,
    String? userId,
    String? sourceWalletId,
    String? destinationWalletId,
    int? amount,
    int? feeAmount,
    Value<String?> feeCategoryId = const Value.absent(),
    int? occurredAt,
    String? occurredOn,
    String? note,
    bool? negativeBalanceConfirmed,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? version,
  }) => Transfer(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    sourceWalletId: sourceWalletId ?? this.sourceWalletId,
    destinationWalletId: destinationWalletId ?? this.destinationWalletId,
    amount: amount ?? this.amount,
    feeAmount: feeAmount ?? this.feeAmount,
    feeCategoryId: feeCategoryId.present
        ? feeCategoryId.value
        : this.feeCategoryId,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
    note: note ?? this.note,
    negativeBalanceConfirmed:
        negativeBalanceConfirmed ?? this.negativeBalanceConfirmed,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    version: version ?? this.version,
  );
  Transfer copyWithCompanion(TransfersCompanion data) {
    return Transfer(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      sourceWalletId: data.sourceWalletId.present
          ? data.sourceWalletId.value
          : this.sourceWalletId,
      destinationWalletId: data.destinationWalletId.present
          ? data.destinationWalletId.value
          : this.destinationWalletId,
      amount: data.amount.present ? data.amount.value : this.amount,
      feeAmount: data.feeAmount.present ? data.feeAmount.value : this.feeAmount,
      feeCategoryId: data.feeCategoryId.present
          ? data.feeCategoryId.value
          : this.feeCategoryId,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      occurredOn: data.occurredOn.present
          ? data.occurredOn.value
          : this.occurredOn,
      note: data.note.present ? data.note.value : this.note,
      negativeBalanceConfirmed: data.negativeBalanceConfirmed.present
          ? data.negativeBalanceConfirmed.value
          : this.negativeBalanceConfirmed,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Transfer(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('sourceWalletId: $sourceWalletId, ')
          ..write('destinationWalletId: $destinationWalletId, ')
          ..write('amount: $amount, ')
          ..write('feeAmount: $feeAmount, ')
          ..write('feeCategoryId: $feeCategoryId, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('occurredOn: $occurredOn, ')
          ..write('note: $note, ')
          ..write('negativeBalanceConfirmed: $negativeBalanceConfirmed, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    sourceWalletId,
    destinationWalletId,
    amount,
    feeAmount,
    feeCategoryId,
    occurredAt,
    occurredOn,
    note,
    negativeBalanceConfirmed,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Transfer &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.sourceWalletId == this.sourceWalletId &&
          other.destinationWalletId == this.destinationWalletId &&
          other.amount == this.amount &&
          other.feeAmount == this.feeAmount &&
          other.feeCategoryId == this.feeCategoryId &&
          other.occurredAt == this.occurredAt &&
          other.occurredOn == this.occurredOn &&
          other.note == this.note &&
          other.negativeBalanceConfirmed == this.negativeBalanceConfirmed &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.version == this.version);
}

class TransfersCompanion extends UpdateCompanion<Transfer> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> sourceWalletId;
  final Value<String> destinationWalletId;
  final Value<int> amount;
  final Value<int> feeAmount;
  final Value<String?> feeCategoryId;
  final Value<int> occurredAt;
  final Value<String> occurredOn;
  final Value<String> note;
  final Value<bool> negativeBalanceConfirmed;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> version;
  final Value<int> rowid;
  const TransfersCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.sourceWalletId = const Value.absent(),
    this.destinationWalletId = const Value.absent(),
    this.amount = const Value.absent(),
    this.feeAmount = const Value.absent(),
    this.feeCategoryId = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.occurredOn = const Value.absent(),
    this.note = const Value.absent(),
    this.negativeBalanceConfirmed = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransfersCompanion.insert({
    required String id,
    required String userId,
    required String sourceWalletId,
    required String destinationWalletId,
    required int amount,
    this.feeAmount = const Value.absent(),
    this.feeCategoryId = const Value.absent(),
    required int occurredAt,
    required String occurredOn,
    this.note = const Value.absent(),
    this.negativeBalanceConfirmed = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       sourceWalletId = Value(sourceWalletId),
       destinationWalletId = Value(destinationWalletId),
       amount = Value(amount),
       occurredAt = Value(occurredAt),
       occurredOn = Value(occurredOn),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Transfer> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? sourceWalletId,
    Expression<String>? destinationWalletId,
    Expression<int>? amount,
    Expression<int>? feeAmount,
    Expression<String>? feeCategoryId,
    Expression<int>? occurredAt,
    Expression<String>? occurredOn,
    Expression<String>? note,
    Expression<bool>? negativeBalanceConfirmed,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (sourceWalletId != null) 'source_wallet_id': sourceWalletId,
      if (destinationWalletId != null)
        'destination_wallet_id': destinationWalletId,
      if (amount != null) 'amount': amount,
      if (feeAmount != null) 'fee_amount': feeAmount,
      if (feeCategoryId != null) 'fee_category_id': feeCategoryId,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (occurredOn != null) 'occurred_on': occurredOn,
      if (note != null) 'note': note,
      if (negativeBalanceConfirmed != null)
        'negative_balance_confirmed': negativeBalanceConfirmed,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransfersCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? sourceWalletId,
    Value<String>? destinationWalletId,
    Value<int>? amount,
    Value<int>? feeAmount,
    Value<String?>? feeCategoryId,
    Value<int>? occurredAt,
    Value<String>? occurredOn,
    Value<String>? note,
    Value<bool>? negativeBalanceConfirmed,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return TransfersCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      sourceWalletId: sourceWalletId ?? this.sourceWalletId,
      destinationWalletId: destinationWalletId ?? this.destinationWalletId,
      amount: amount ?? this.amount,
      feeAmount: feeAmount ?? this.feeAmount,
      feeCategoryId: feeCategoryId ?? this.feeCategoryId,
      occurredAt: occurredAt ?? this.occurredAt,
      occurredOn: occurredOn ?? this.occurredOn,
      note: note ?? this.note,
      negativeBalanceConfirmed:
          negativeBalanceConfirmed ?? this.negativeBalanceConfirmed,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (sourceWalletId.present) {
      map['source_wallet_id'] = Variable<String>(sourceWalletId.value);
    }
    if (destinationWalletId.present) {
      map['destination_wallet_id'] = Variable<String>(
        destinationWalletId.value,
      );
    }
    if (amount.present) {
      map['amount'] = Variable<int>(amount.value);
    }
    if (feeAmount.present) {
      map['fee_amount'] = Variable<int>(feeAmount.value);
    }
    if (feeCategoryId.present) {
      map['fee_category_id'] = Variable<String>(feeCategoryId.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<int>(occurredAt.value);
    }
    if (occurredOn.present) {
      map['occurred_on'] = Variable<String>(occurredOn.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (negativeBalanceConfirmed.present) {
      map['negative_balance_confirmed'] = Variable<bool>(
        negativeBalanceConfirmed.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransfersCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('sourceWalletId: $sourceWalletId, ')
          ..write('destinationWalletId: $destinationWalletId, ')
          ..write('amount: $amount, ')
          ..write('feeAmount: $feeAmount, ')
          ..write('feeCategoryId: $feeCategoryId, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('occurredOn: $occurredOn, ')
          ..write('note: $note, ')
          ..write('negativeBalanceConfirmed: $negativeBalanceConfirmed, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class WalletMovement extends DataClass {
  final String userId;
  final String walletId;
  final String sourceKind;
  final String sourceId;
  final String movementKind;
  final int signedAmount;
  final int occurredAt;
  final String occurredOn;
  const WalletMovement({
    required this.userId,
    required this.walletId,
    required this.sourceKind,
    required this.sourceId,
    required this.movementKind,
    required this.signedAmount,
    required this.occurredAt,
    required this.occurredOn,
  });
  factory WalletMovement.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WalletMovement(
      userId: serializer.fromJson<String>(json['user_id']),
      walletId: serializer.fromJson<String>(json['wallet_id']),
      sourceKind: serializer.fromJson<String>(json['source_kind']),
      sourceId: serializer.fromJson<String>(json['source_id']),
      movementKind: serializer.fromJson<String>(json['movement_kind']),
      signedAmount: serializer.fromJson<int>(json['signed_amount']),
      occurredAt: serializer.fromJson<int>(json['occurred_at']),
      occurredOn: serializer.fromJson<String>(json['occurred_on']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'user_id': serializer.toJson<String>(userId),
      'wallet_id': serializer.toJson<String>(walletId),
      'source_kind': serializer.toJson<String>(sourceKind),
      'source_id': serializer.toJson<String>(sourceId),
      'movement_kind': serializer.toJson<String>(movementKind),
      'signed_amount': serializer.toJson<int>(signedAmount),
      'occurred_at': serializer.toJson<int>(occurredAt),
      'occurred_on': serializer.toJson<String>(occurredOn),
    };
  }

  WalletMovement copyWith({
    String? userId,
    String? walletId,
    String? sourceKind,
    String? sourceId,
    String? movementKind,
    int? signedAmount,
    int? occurredAt,
    String? occurredOn,
  }) => WalletMovement(
    userId: userId ?? this.userId,
    walletId: walletId ?? this.walletId,
    sourceKind: sourceKind ?? this.sourceKind,
    sourceId: sourceId ?? this.sourceId,
    movementKind: movementKind ?? this.movementKind,
    signedAmount: signedAmount ?? this.signedAmount,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
  );
  @override
  String toString() {
    return (StringBuffer('WalletMovement(')
          ..write('userId: $userId, ')
          ..write('walletId: $walletId, ')
          ..write('sourceKind: $sourceKind, ')
          ..write('sourceId: $sourceId, ')
          ..write('movementKind: $movementKind, ')
          ..write('signedAmount: $signedAmount, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('occurredOn: $occurredOn')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    userId,
    walletId,
    sourceKind,
    sourceId,
    movementKind,
    signedAmount,
    occurredAt,
    occurredOn,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WalletMovement &&
          other.userId == this.userId &&
          other.walletId == this.walletId &&
          other.sourceKind == this.sourceKind &&
          other.sourceId == this.sourceId &&
          other.movementKind == this.movementKind &&
          other.signedAmount == this.signedAmount &&
          other.occurredAt == this.occurredAt &&
          other.occurredOn == this.occurredOn);
}

class WalletMovements extends ViewInfo<WalletMovements, WalletMovement>
    implements HasResultSet {
  final String? _alias;
  @override
  final _$AppDatabase attachedDatabase;
  WalletMovements(this.attachedDatabase, [this._alias]);
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    walletId,
    sourceKind,
    sourceId,
    movementKind,
    signedAmount,
    occurredAt,
    occurredOn,
  ];
  @override
  String get aliasedName => _alias ?? entityName;
  @override
  String get entityName => 'wallet_movements';
  @override
  Map<SqlDialect, String> get createViewStatements => {
    SqlDialect.sqlite: 'CREATE VIEW wallet_movements AS SELECT user_id, wallet_id, \'transaction\' AS source_kind, id AS source_id, \'income\' AS movement_kind, amount AS signed_amount, occurred_at, occurred_on FROM transactions WHERE deleted_at IS NULL AND kind = \'income\' UNION ALL SELECT user_id, wallet_id, \'transaction\' AS source_kind, id AS source_id, \'expense\' AS movement_kind, -amount AS signed_amount, occurred_at, occurred_on FROM transactions WHERE deleted_at IS NULL AND kind = \'expense\' UNION ALL SELECT user_id, source_wallet_id AS wallet_id, \'transfer\' AS source_kind, id AS source_id, \'transfer_out\' AS movement_kind, -(amount + fee_amount)AS signed_amount, occurred_at, occurred_on FROM transfers WHERE deleted_at IS NULL UNION ALL SELECT user_id, destination_wallet_id AS wallet_id, \'transfer\' AS source_kind, id AS source_id, \'transfer_in\' AS movement_kind, amount AS signed_amount, occurred_at, occurred_on FROM transfers WHERE deleted_at IS NULL',
  };
  @override
  WalletMovements get asDslTable => this;
  @override
  WalletMovement map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WalletMovement(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      walletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wallet_id'],
      )!,
      sourceKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_kind'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      movementKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}movement_kind'],
      )!,
      signedAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}signed_amount'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      occurredOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurred_on'],
      )!,
    );
  }

  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> walletId = GeneratedColumn<String>(
    'wallet_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> sourceKind = GeneratedColumn<String>(
    'source_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> movementKind = GeneratedColumn<String>(
    'movement_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<int> signedAmount = GeneratedColumn<int>(
    'signed_amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<String> occurredOn = GeneratedColumn<String>(
    'occurred_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  @override
  WalletMovements createAlias(String alias) {
    return WalletMovements(attachedDatabase, alias);
  }

  @override
  Query? get query => null;
  @override
  Set<String> get readTables => const {
    'transactions',
    'transfers',
    'wallets',
    'categories',
  };
}

class ExpenseEvent extends DataClass {
  final String userId;
  final String sourceKind;
  final String sourceId;
  final String walletId;
  final String? categoryId;
  final int amount;
  final int occurredAt;
  final String occurredOn;
  const ExpenseEvent({
    required this.userId,
    required this.sourceKind,
    required this.sourceId,
    required this.walletId,
    this.categoryId,
    required this.amount,
    required this.occurredAt,
    required this.occurredOn,
  });
  factory ExpenseEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExpenseEvent(
      userId: serializer.fromJson<String>(json['user_id']),
      sourceKind: serializer.fromJson<String>(json['source_kind']),
      sourceId: serializer.fromJson<String>(json['source_id']),
      walletId: serializer.fromJson<String>(json['wallet_id']),
      categoryId: serializer.fromJson<String?>(json['category_id']),
      amount: serializer.fromJson<int>(json['amount']),
      occurredAt: serializer.fromJson<int>(json['occurred_at']),
      occurredOn: serializer.fromJson<String>(json['occurred_on']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'user_id': serializer.toJson<String>(userId),
      'source_kind': serializer.toJson<String>(sourceKind),
      'source_id': serializer.toJson<String>(sourceId),
      'wallet_id': serializer.toJson<String>(walletId),
      'category_id': serializer.toJson<String?>(categoryId),
      'amount': serializer.toJson<int>(amount),
      'occurred_at': serializer.toJson<int>(occurredAt),
      'occurred_on': serializer.toJson<String>(occurredOn),
    };
  }

  ExpenseEvent copyWith({
    String? userId,
    String? sourceKind,
    String? sourceId,
    String? walletId,
    Value<String?> categoryId = const Value.absent(),
    int? amount,
    int? occurredAt,
    String? occurredOn,
  }) => ExpenseEvent(
    userId: userId ?? this.userId,
    sourceKind: sourceKind ?? this.sourceKind,
    sourceId: sourceId ?? this.sourceId,
    walletId: walletId ?? this.walletId,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    amount: amount ?? this.amount,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
  );
  @override
  String toString() {
    return (StringBuffer('ExpenseEvent(')
          ..write('userId: $userId, ')
          ..write('sourceKind: $sourceKind, ')
          ..write('sourceId: $sourceId, ')
          ..write('walletId: $walletId, ')
          ..write('categoryId: $categoryId, ')
          ..write('amount: $amount, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('occurredOn: $occurredOn')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    userId,
    sourceKind,
    sourceId,
    walletId,
    categoryId,
    amount,
    occurredAt,
    occurredOn,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExpenseEvent &&
          other.userId == this.userId &&
          other.sourceKind == this.sourceKind &&
          other.sourceId == this.sourceId &&
          other.walletId == this.walletId &&
          other.categoryId == this.categoryId &&
          other.amount == this.amount &&
          other.occurredAt == this.occurredAt &&
          other.occurredOn == this.occurredOn);
}

class ExpenseEvents extends ViewInfo<ExpenseEvents, ExpenseEvent>
    implements HasResultSet {
  final String? _alias;
  @override
  final _$AppDatabase attachedDatabase;
  ExpenseEvents(this.attachedDatabase, [this._alias]);
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    sourceKind,
    sourceId,
    walletId,
    categoryId,
    amount,
    occurredAt,
    occurredOn,
  ];
  @override
  String get aliasedName => _alias ?? entityName;
  @override
  String get entityName => 'expense_events';
  @override
  Map<SqlDialect, String> get createViewStatements => {
    SqlDialect.sqlite: 'CREATE VIEW expense_events AS SELECT user_id, \'transaction\' AS source_kind, id AS source_id, wallet_id, category_id, amount, occurred_at, occurred_on FROM transactions WHERE deleted_at IS NULL AND kind = \'expense\' UNION ALL SELECT user_id, \'transfer_fee\' AS source_kind, id AS source_id, source_wallet_id AS wallet_id, fee_category_id AS category_id, fee_amount AS amount, occurred_at, occurred_on FROM transfers WHERE deleted_at IS NULL AND fee_amount > 0',
  };
  @override
  ExpenseEvents get asDslTable => this;
  @override
  ExpenseEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExpenseEvent(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      sourceKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_kind'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      walletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wallet_id'],
      )!,
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      ),
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      occurredOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurred_on'],
      )!,
    );
  }

  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> sourceKind = GeneratedColumn<String>(
    'source_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> walletId = GeneratedColumn<String>(
    'wallet_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<int> amount = GeneratedColumn<int>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<String> occurredOn = GeneratedColumn<String>(
    'occurred_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  @override
  ExpenseEvents createAlias(String alias) {
    return ExpenseEvents(attachedDatabase, alias);
  }

  @override
  Query? get query => null;
  @override
  Set<String> get readTables => const {
    'transactions',
    'transfers',
    'wallets',
    'categories',
  };
}

class ActivityEvent extends DataClass {
  final String userId;
  final String eventKind;
  final String sourceId;
  final String walletId;
  final String? destinationWalletId;
  final String? categoryId;
  final int amount;
  final int feeAmount;
  final String? feeCategoryId;
  final int occurredAt;
  final String occurredOn;
  final String note;
  final int createdAt;
  final int updatedAt;
  const ActivityEvent({
    required this.userId,
    required this.eventKind,
    required this.sourceId,
    required this.walletId,
    this.destinationWalletId,
    this.categoryId,
    required this.amount,
    required this.feeAmount,
    this.feeCategoryId,
    required this.occurredAt,
    required this.occurredOn,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
  });
  factory ActivityEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ActivityEvent(
      userId: serializer.fromJson<String>(json['user_id']),
      eventKind: serializer.fromJson<String>(json['event_kind']),
      sourceId: serializer.fromJson<String>(json['source_id']),
      walletId: serializer.fromJson<String>(json['wallet_id']),
      destinationWalletId: serializer.fromJson<String?>(
        json['destination_wallet_id'],
      ),
      categoryId: serializer.fromJson<String?>(json['category_id']),
      amount: serializer.fromJson<int>(json['amount']),
      feeAmount: serializer.fromJson<int>(json['fee_amount']),
      feeCategoryId: serializer.fromJson<String?>(json['fee_category_id']),
      occurredAt: serializer.fromJson<int>(json['occurred_at']),
      occurredOn: serializer.fromJson<String>(json['occurred_on']),
      note: serializer.fromJson<String>(json['note']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'user_id': serializer.toJson<String>(userId),
      'event_kind': serializer.toJson<String>(eventKind),
      'source_id': serializer.toJson<String>(sourceId),
      'wallet_id': serializer.toJson<String>(walletId),
      'destination_wallet_id': serializer.toJson<String?>(destinationWalletId),
      'category_id': serializer.toJson<String?>(categoryId),
      'amount': serializer.toJson<int>(amount),
      'fee_amount': serializer.toJson<int>(feeAmount),
      'fee_category_id': serializer.toJson<String?>(feeCategoryId),
      'occurred_at': serializer.toJson<int>(occurredAt),
      'occurred_on': serializer.toJson<String>(occurredOn),
      'note': serializer.toJson<String>(note),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
    };
  }

  ActivityEvent copyWith({
    String? userId,
    String? eventKind,
    String? sourceId,
    String? walletId,
    Value<String?> destinationWalletId = const Value.absent(),
    Value<String?> categoryId = const Value.absent(),
    int? amount,
    int? feeAmount,
    Value<String?> feeCategoryId = const Value.absent(),
    int? occurredAt,
    String? occurredOn,
    String? note,
    int? createdAt,
    int? updatedAt,
  }) => ActivityEvent(
    userId: userId ?? this.userId,
    eventKind: eventKind ?? this.eventKind,
    sourceId: sourceId ?? this.sourceId,
    walletId: walletId ?? this.walletId,
    destinationWalletId: destinationWalletId.present
        ? destinationWalletId.value
        : this.destinationWalletId,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    amount: amount ?? this.amount,
    feeAmount: feeAmount ?? this.feeAmount,
    feeCategoryId: feeCategoryId.present
        ? feeCategoryId.value
        : this.feeCategoryId,
    occurredAt: occurredAt ?? this.occurredAt,
    occurredOn: occurredOn ?? this.occurredOn,
    note: note ?? this.note,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  @override
  String toString() {
    return (StringBuffer('ActivityEvent(')
          ..write('userId: $userId, ')
          ..write('eventKind: $eventKind, ')
          ..write('sourceId: $sourceId, ')
          ..write('walletId: $walletId, ')
          ..write('destinationWalletId: $destinationWalletId, ')
          ..write('categoryId: $categoryId, ')
          ..write('amount: $amount, ')
          ..write('feeAmount: $feeAmount, ')
          ..write('feeCategoryId: $feeCategoryId, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('occurredOn: $occurredOn, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    userId,
    eventKind,
    sourceId,
    walletId,
    destinationWalletId,
    categoryId,
    amount,
    feeAmount,
    feeCategoryId,
    occurredAt,
    occurredOn,
    note,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ActivityEvent &&
          other.userId == this.userId &&
          other.eventKind == this.eventKind &&
          other.sourceId == this.sourceId &&
          other.walletId == this.walletId &&
          other.destinationWalletId == this.destinationWalletId &&
          other.categoryId == this.categoryId &&
          other.amount == this.amount &&
          other.feeAmount == this.feeAmount &&
          other.feeCategoryId == this.feeCategoryId &&
          other.occurredAt == this.occurredAt &&
          other.occurredOn == this.occurredOn &&
          other.note == this.note &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ActivityEvents extends ViewInfo<ActivityEvents, ActivityEvent>
    implements HasResultSet {
  final String? _alias;
  @override
  final _$AppDatabase attachedDatabase;
  ActivityEvents(this.attachedDatabase, [this._alias]);
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    eventKind,
    sourceId,
    walletId,
    destinationWalletId,
    categoryId,
    amount,
    feeAmount,
    feeCategoryId,
    occurredAt,
    occurredOn,
    note,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? entityName;
  @override
  String get entityName => 'activity_events';
  @override
  Map<SqlDialect, String> get createViewStatements => {
    SqlDialect.sqlite: 'CREATE VIEW activity_events AS SELECT user_id, kind AS event_kind, id AS source_id, wallet_id, NULL AS destination_wallet_id, category_id, amount, 0 AS fee_amount, NULL AS fee_category_id, occurred_at, occurred_on, note, created_at, updated_at FROM transactions WHERE deleted_at IS NULL UNION ALL SELECT user_id, \'transfer\' AS event_kind, id AS source_id, source_wallet_id AS wallet_id, destination_wallet_id, NULL AS category_id, amount, fee_amount, fee_category_id, occurred_at, occurred_on, note, created_at, updated_at FROM transfers WHERE deleted_at IS NULL',
  };
  @override
  ActivityEvents get asDslTable => this;
  @override
  ActivityEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ActivityEvent(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      eventKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}event_kind'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      walletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wallet_id'],
      )!,
      destinationWalletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}destination_wallet_id'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      ),
      amount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount'],
      )!,
      feeAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fee_amount'],
      )!,
      feeCategoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fee_category_id'],
      ),
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      occurredOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurred_on'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> eventKind = GeneratedColumn<String>(
    'event_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> walletId = GeneratedColumn<String>(
    'wallet_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> destinationWalletId =
      GeneratedColumn<String>(
        'destination_wallet_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
      );
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<int> amount = GeneratedColumn<int>(
    'amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<int> feeAmount = GeneratedColumn<int>(
    'fee_amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<String> feeCategoryId = GeneratedColumn<String>(
    'fee_category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<String> occurredOn = GeneratedColumn<String>(
    'occurred_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  @override
  ActivityEvents createAlias(String alias) {
    return ActivityEvents(attachedDatabase, alias);
  }

  @override
  Query? get query => null;
  @override
  Set<String> get readTables => const {
    'transactions',
    'transfers',
    'wallets',
    'categories',
  };
}

class EntitySyncState extends Table
    with TableInfo<EntitySyncState, EntitySyncStateData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  EntitySyncState(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(entity_type) = \'text\' AND entity_type IN (\'profiles\', \'wallets\', \'categories\', \'transactions\', \'transfers\', \'budgets\', \'safe_to_spend_configs\'))',
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(entity_id) = \'text\' AND length(entity_id) = 36 AND entity_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _localRevisionMeta = const VerificationMeta(
    'localRevision',
  );
  late final GeneratedColumn<int> localRevision = GeneratedColumn<int>(
    'local_revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(local_revision) = \'integer\' AND local_revision >= 1)',
  );
  static const VerificationMeta _acknowledgedLocalRevisionMeta =
      const VerificationMeta('acknowledgedLocalRevision');
  late final GeneratedColumn<int> acknowledgedLocalRevision =
      GeneratedColumn<int>(
        'acknowledged_local_revision',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(acknowledged_local_revision) = \'integer\' AND acknowledged_local_revision >= 0)',
        defaultValue: const CustomExpression('0'),
      );
  static const VerificationMeta _serverVersionMeta = const VerificationMeta(
    'serverVersion',
  );
  late final GeneratedColumn<int> serverVersion = GeneratedColumn<int>(
    'server_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(server_version) = \'integer\' AND server_version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _remotePayloadMeta = const VerificationMeta(
    'remotePayload',
  );
  late final GeneratedColumn<String> remotePayload = GeneratedColumn<String>(
    'remote_payload',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (remote_payload IS NULL OR(typeof(remote_payload) = \'text\' AND json_valid(remote_payload) = 1))',
  );
  static const VerificationMeta _remoteDeletedAtMeta = const VerificationMeta(
    'remoteDeletedAt',
  );
  late final GeneratedColumn<int> remoteDeletedAt = GeneratedColumn<int>(
    'remote_deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (remote_deleted_at IS NULL OR typeof(remote_deleted_at) = \'integer\')',
  );
  static const VerificationMeta _dirtyMeta = const VerificationMeta('dirty');
  late final GeneratedColumn<bool> dirty = GeneratedColumn<bool>(
    'dirty',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (typeof(dirty) = \'integer\' AND dirty IN (0, 1))',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    entityType,
    entityId,
    localRevision,
    acknowledgedLocalRevision,
    serverVersion,
    remotePayload,
    remoteDeletedAt,
    dirty,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entity_sync_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntitySyncStateData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('local_revision')) {
      context.handle(
        _localRevisionMeta,
        localRevision.isAcceptableOrUnknown(
          data['local_revision']!,
          _localRevisionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localRevisionMeta);
    }
    if (data.containsKey('acknowledged_local_revision')) {
      context.handle(
        _acknowledgedLocalRevisionMeta,
        acknowledgedLocalRevision.isAcceptableOrUnknown(
          data['acknowledged_local_revision']!,
          _acknowledgedLocalRevisionMeta,
        ),
      );
    }
    if (data.containsKey('server_version')) {
      context.handle(
        _serverVersionMeta,
        serverVersion.isAcceptableOrUnknown(
          data['server_version']!,
          _serverVersionMeta,
        ),
      );
    }
    if (data.containsKey('remote_payload')) {
      context.handle(
        _remotePayloadMeta,
        remotePayload.isAcceptableOrUnknown(
          data['remote_payload']!,
          _remotePayloadMeta,
        ),
      );
    }
    if (data.containsKey('remote_deleted_at')) {
      context.handle(
        _remoteDeletedAtMeta,
        remoteDeletedAt.isAcceptableOrUnknown(
          data['remote_deleted_at']!,
          _remoteDeletedAtMeta,
        ),
      );
    }
    if (data.containsKey('dirty')) {
      context.handle(
        _dirtyMeta,
        dirty.isAcceptableOrUnknown(data['dirty']!, _dirtyMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {userId, entityType, entityId};
  @override
  EntitySyncStateData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntitySyncStateData(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      localRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_revision'],
      )!,
      acknowledgedLocalRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}acknowledged_local_revision'],
      )!,
      serverVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_version'],
      )!,
      remotePayload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remote_payload'],
      ),
      remoteDeletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}remote_deleted_at'],
      ),
      dirty: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}dirty'],
      )!,
    );
  }

  @override
  EntitySyncState createAlias(String alias) {
    return EntitySyncState(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'PRIMARY KEY(user_id, entity_type, entity_id)',
    'CHECK(acknowledged_local_revision <= local_revision)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class EntitySyncStateData extends DataClass
    implements Insertable<EntitySyncStateData> {
  final String userId;
  final String entityType;
  final String entityId;
  final int localRevision;
  final int acknowledgedLocalRevision;
  final int serverVersion;
  final String? remotePayload;
  final int? remoteDeletedAt;
  final bool dirty;
  const EntitySyncStateData({
    required this.userId,
    required this.entityType,
    required this.entityId,
    required this.localRevision,
    required this.acknowledgedLocalRevision,
    required this.serverVersion,
    this.remotePayload,
    this.remoteDeletedAt,
    required this.dirty,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<String>(userId);
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<String>(entityId);
    map['local_revision'] = Variable<int>(localRevision);
    map['acknowledged_local_revision'] = Variable<int>(
      acknowledgedLocalRevision,
    );
    map['server_version'] = Variable<int>(serverVersion);
    if (!nullToAbsent || remotePayload != null) {
      map['remote_payload'] = Variable<String>(remotePayload);
    }
    if (!nullToAbsent || remoteDeletedAt != null) {
      map['remote_deleted_at'] = Variable<int>(remoteDeletedAt);
    }
    map['dirty'] = Variable<bool>(dirty);
    return map;
  }

  EntitySyncStateCompanion toCompanion(bool nullToAbsent) {
    return EntitySyncStateCompanion(
      userId: Value(userId),
      entityType: Value(entityType),
      entityId: Value(entityId),
      localRevision: Value(localRevision),
      acknowledgedLocalRevision: Value(acknowledgedLocalRevision),
      serverVersion: Value(serverVersion),
      remotePayload: remotePayload == null && nullToAbsent
          ? const Value.absent()
          : Value(remotePayload),
      remoteDeletedAt: remoteDeletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(remoteDeletedAt),
      dirty: Value(dirty),
    );
  }

  factory EntitySyncStateData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntitySyncStateData(
      userId: serializer.fromJson<String>(json['user_id']),
      entityType: serializer.fromJson<String>(json['entity_type']),
      entityId: serializer.fromJson<String>(json['entity_id']),
      localRevision: serializer.fromJson<int>(json['local_revision']),
      acknowledgedLocalRevision: serializer.fromJson<int>(
        json['acknowledged_local_revision'],
      ),
      serverVersion: serializer.fromJson<int>(json['server_version']),
      remotePayload: serializer.fromJson<String?>(json['remote_payload']),
      remoteDeletedAt: serializer.fromJson<int?>(json['remote_deleted_at']),
      dirty: serializer.fromJson<bool>(json['dirty']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'user_id': serializer.toJson<String>(userId),
      'entity_type': serializer.toJson<String>(entityType),
      'entity_id': serializer.toJson<String>(entityId),
      'local_revision': serializer.toJson<int>(localRevision),
      'acknowledged_local_revision': serializer.toJson<int>(
        acknowledgedLocalRevision,
      ),
      'server_version': serializer.toJson<int>(serverVersion),
      'remote_payload': serializer.toJson<String?>(remotePayload),
      'remote_deleted_at': serializer.toJson<int?>(remoteDeletedAt),
      'dirty': serializer.toJson<bool>(dirty),
    };
  }

  EntitySyncStateData copyWith({
    String? userId,
    String? entityType,
    String? entityId,
    int? localRevision,
    int? acknowledgedLocalRevision,
    int? serverVersion,
    Value<String?> remotePayload = const Value.absent(),
    Value<int?> remoteDeletedAt = const Value.absent(),
    bool? dirty,
  }) => EntitySyncStateData(
    userId: userId ?? this.userId,
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    localRevision: localRevision ?? this.localRevision,
    acknowledgedLocalRevision:
        acknowledgedLocalRevision ?? this.acknowledgedLocalRevision,
    serverVersion: serverVersion ?? this.serverVersion,
    remotePayload: remotePayload.present
        ? remotePayload.value
        : this.remotePayload,
    remoteDeletedAt: remoteDeletedAt.present
        ? remoteDeletedAt.value
        : this.remoteDeletedAt,
    dirty: dirty ?? this.dirty,
  );
  EntitySyncStateData copyWithCompanion(EntitySyncStateCompanion data) {
    return EntitySyncStateData(
      userId: data.userId.present ? data.userId.value : this.userId,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      localRevision: data.localRevision.present
          ? data.localRevision.value
          : this.localRevision,
      acknowledgedLocalRevision: data.acknowledgedLocalRevision.present
          ? data.acknowledgedLocalRevision.value
          : this.acknowledgedLocalRevision,
      serverVersion: data.serverVersion.present
          ? data.serverVersion.value
          : this.serverVersion,
      remotePayload: data.remotePayload.present
          ? data.remotePayload.value
          : this.remotePayload,
      remoteDeletedAt: data.remoteDeletedAt.present
          ? data.remoteDeletedAt.value
          : this.remoteDeletedAt,
      dirty: data.dirty.present ? data.dirty.value : this.dirty,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntitySyncStateData(')
          ..write('userId: $userId, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('localRevision: $localRevision, ')
          ..write('acknowledgedLocalRevision: $acknowledgedLocalRevision, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('remotePayload: $remotePayload, ')
          ..write('remoteDeletedAt: $remoteDeletedAt, ')
          ..write('dirty: $dirty')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    userId,
    entityType,
    entityId,
    localRevision,
    acknowledgedLocalRevision,
    serverVersion,
    remotePayload,
    remoteDeletedAt,
    dirty,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntitySyncStateData &&
          other.userId == this.userId &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.localRevision == this.localRevision &&
          other.acknowledgedLocalRevision == this.acknowledgedLocalRevision &&
          other.serverVersion == this.serverVersion &&
          other.remotePayload == this.remotePayload &&
          other.remoteDeletedAt == this.remoteDeletedAt &&
          other.dirty == this.dirty);
}

class EntitySyncStateCompanion extends UpdateCompanion<EntitySyncStateData> {
  final Value<String> userId;
  final Value<String> entityType;
  final Value<String> entityId;
  final Value<int> localRevision;
  final Value<int> acknowledgedLocalRevision;
  final Value<int> serverVersion;
  final Value<String?> remotePayload;
  final Value<int?> remoteDeletedAt;
  final Value<bool> dirty;
  final Value<int> rowid;
  const EntitySyncStateCompanion({
    this.userId = const Value.absent(),
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.localRevision = const Value.absent(),
    this.acknowledgedLocalRevision = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.remotePayload = const Value.absent(),
    this.remoteDeletedAt = const Value.absent(),
    this.dirty = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EntitySyncStateCompanion.insert({
    required String userId,
    required String entityType,
    required String entityId,
    required int localRevision,
    this.acknowledgedLocalRevision = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.remotePayload = const Value.absent(),
    this.remoteDeletedAt = const Value.absent(),
    this.dirty = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : userId = Value(userId),
       entityType = Value(entityType),
       entityId = Value(entityId),
       localRevision = Value(localRevision);
  static Insertable<EntitySyncStateData> custom({
    Expression<String>? userId,
    Expression<String>? entityType,
    Expression<String>? entityId,
    Expression<int>? localRevision,
    Expression<int>? acknowledgedLocalRevision,
    Expression<int>? serverVersion,
    Expression<String>? remotePayload,
    Expression<int>? remoteDeletedAt,
    Expression<bool>? dirty,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (localRevision != null) 'local_revision': localRevision,
      if (acknowledgedLocalRevision != null)
        'acknowledged_local_revision': acknowledgedLocalRevision,
      if (serverVersion != null) 'server_version': serverVersion,
      if (remotePayload != null) 'remote_payload': remotePayload,
      if (remoteDeletedAt != null) 'remote_deleted_at': remoteDeletedAt,
      if (dirty != null) 'dirty': dirty,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EntitySyncStateCompanion copyWith({
    Value<String>? userId,
    Value<String>? entityType,
    Value<String>? entityId,
    Value<int>? localRevision,
    Value<int>? acknowledgedLocalRevision,
    Value<int>? serverVersion,
    Value<String?>? remotePayload,
    Value<int?>? remoteDeletedAt,
    Value<bool>? dirty,
    Value<int>? rowid,
  }) {
    return EntitySyncStateCompanion(
      userId: userId ?? this.userId,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      localRevision: localRevision ?? this.localRevision,
      acknowledgedLocalRevision:
          acknowledgedLocalRevision ?? this.acknowledgedLocalRevision,
      serverVersion: serverVersion ?? this.serverVersion,
      remotePayload: remotePayload ?? this.remotePayload,
      remoteDeletedAt: remoteDeletedAt ?? this.remoteDeletedAt,
      dirty: dirty ?? this.dirty,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (localRevision.present) {
      map['local_revision'] = Variable<int>(localRevision.value);
    }
    if (acknowledgedLocalRevision.present) {
      map['acknowledged_local_revision'] = Variable<int>(
        acknowledgedLocalRevision.value,
      );
    }
    if (serverVersion.present) {
      map['server_version'] = Variable<int>(serverVersion.value);
    }
    if (remotePayload.present) {
      map['remote_payload'] = Variable<String>(remotePayload.value);
    }
    if (remoteDeletedAt.present) {
      map['remote_deleted_at'] = Variable<int>(remoteDeletedAt.value);
    }
    if (dirty.present) {
      map['dirty'] = Variable<bool>(dirty.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntitySyncStateCompanion(')
          ..write('userId: $userId, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('localRevision: $localRevision, ')
          ..write('acknowledgedLocalRevision: $acknowledgedLocalRevision, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('remotePayload: $remotePayload, ')
          ..write('remoteDeletedAt: $remoteDeletedAt, ')
          ..write('dirty: $dirty, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class SyncOutbox extends Table with TableInfo<SyncOutbox, SyncOutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  SyncOutbox(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _operationIdMeta = const VerificationMeta(
    'operationId',
  );
  late final GeneratedColumn<String> operationId = GeneratedColumn<String>(
    'operation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(operation_id) = \'text\' AND length(operation_id) = 36 AND operation_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(entity_type) = \'text\' AND entity_type IN (\'profiles\', \'wallets\', \'categories\', \'transactions\', \'transfers\', \'budgets\', \'safe_to_spend_configs\'))',
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(entity_id) = \'text\' AND length(entity_id) = 36 AND entity_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _actionMeta = const VerificationMeta('action');
  late final GeneratedColumn<String> action = GeneratedColumn<String>(
    'action',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof("action") = \'text\' AND "action" IN (\'create\', \'update\', \'delete\', \'accept_remote\'))',
  );
  static const VerificationMeta _localRevisionMeta = const VerificationMeta(
    'localRevision',
  );
  late final GeneratedColumn<int> localRevision = GeneratedColumn<int>(
    'local_revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(local_revision) = \'integer\' AND local_revision >= 1)',
  );
  static const VerificationMeta _predecessorOperationIdMeta =
      const VerificationMeta('predecessorOperationId');
  late final GeneratedColumn<String> predecessorOperationId =
      GeneratedColumn<String>(
        'predecessor_operation_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: 'CHECK (predecessor_operation_id IS NULL OR(typeof(predecessor_operation_id) = \'text\' AND length(predecessor_operation_id) = 36 AND predecessor_operation_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\'))',
      );
  static const VerificationMeta _baseVersionMeta = const VerificationMeta(
    'baseVersion',
  );
  late final GeneratedColumn<int> baseVersion = GeneratedColumn<int>(
    'base_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (base_version IS NULL OR(typeof(base_version) = \'integer\' AND base_version >= 0))',
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(payload) = \'text\' AND json_valid(payload) = 1)',
  );
  static const VerificationMeta _payloadHashMeta = const VerificationMeta(
    'payloadHash',
  );
  late final GeneratedColumn<String> payloadHash = GeneratedColumn<String>(
    'payload_hash',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (payload_hash IS NULL OR(typeof(payload_hash) = \'text\' AND length(payload_hash) = 64 AND payload_hash NOT GLOB \'*[^0-9a-f]*\'))',
  );
  static const VerificationMeta _sealedAtMeta = const VerificationMeta(
    'sealedAt',
  );
  late final GeneratedColumn<int> sealedAt = GeneratedColumn<int>(
    'sealed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (sealed_at IS NULL OR typeof(sealed_at) = \'integer\')',
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(status) = \'text\' AND status IN (\'waiting\', \'ready\', \'sending\', \'retry\', \'conflict\', \'rejected\', \'acknowledged\', \'superseded\'))',
  );
  static const VerificationMeta _attemptCountMeta = const VerificationMeta(
    'attemptCount',
  );
  late final GeneratedColumn<int> attemptCount = GeneratedColumn<int>(
    'attempt_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(attempt_count) = \'integer\' AND attempt_count >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _nextAttemptAtMeta = const VerificationMeta(
    'nextAttemptAt',
  );
  late final GeneratedColumn<int> nextAttemptAt = GeneratedColumn<int>(
    'next_attempt_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (next_attempt_at IS NULL OR typeof(next_attempt_at) = \'integer\')',
  );
  static const VerificationMeta _leaseUntilMeta = const VerificationMeta(
    'leaseUntil',
  );
  late final GeneratedColumn<int> leaseUntil = GeneratedColumn<int>(
    'lease_until',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (lease_until IS NULL OR typeof(lease_until) = \'integer\')',
  );
  static const VerificationMeta _lastErrorCodeMeta = const VerificationMeta(
    'lastErrorCode',
  );
  late final GeneratedColumn<String> lastErrorCode = GeneratedColumn<String>(
    'last_error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (last_error_code IS NULL OR(typeof(last_error_code) = \'text\' AND length(last_error_code) <= 128))',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _acknowledgedAtMeta = const VerificationMeta(
    'acknowledgedAt',
  );
  late final GeneratedColumn<int> acknowledgedAt = GeneratedColumn<int>(
    'acknowledged_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (acknowledged_at IS NULL OR typeof(acknowledged_at) = \'integer\')',
  );
  @override
  List<GeneratedColumn> get $columns => [
    operationId,
    userId,
    entityType,
    entityId,
    action,
    localRevision,
    predecessorOperationId,
    baseVersion,
    payload,
    payloadHash,
    sealedAt,
    status,
    attemptCount,
    nextAttemptAt,
    leaseUntil,
    lastErrorCode,
    createdAt,
    acknowledgedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncOutboxData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('operation_id')) {
      context.handle(
        _operationIdMeta,
        operationId.isAcceptableOrUnknown(
          data['operation_id']!,
          _operationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('action')) {
      context.handle(
        _actionMeta,
        action.isAcceptableOrUnknown(data['action']!, _actionMeta),
      );
    } else if (isInserting) {
      context.missing(_actionMeta);
    }
    if (data.containsKey('local_revision')) {
      context.handle(
        _localRevisionMeta,
        localRevision.isAcceptableOrUnknown(
          data['local_revision']!,
          _localRevisionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localRevisionMeta);
    }
    if (data.containsKey('predecessor_operation_id')) {
      context.handle(
        _predecessorOperationIdMeta,
        predecessorOperationId.isAcceptableOrUnknown(
          data['predecessor_operation_id']!,
          _predecessorOperationIdMeta,
        ),
      );
    }
    if (data.containsKey('base_version')) {
      context.handle(
        _baseVersionMeta,
        baseVersion.isAcceptableOrUnknown(
          data['base_version']!,
          _baseVersionMeta,
        ),
      );
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('payload_hash')) {
      context.handle(
        _payloadHashMeta,
        payloadHash.isAcceptableOrUnknown(
          data['payload_hash']!,
          _payloadHashMeta,
        ),
      );
    }
    if (data.containsKey('sealed_at')) {
      context.handle(
        _sealedAtMeta,
        sealedAt.isAcceptableOrUnknown(data['sealed_at']!, _sealedAtMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('attempt_count')) {
      context.handle(
        _attemptCountMeta,
        attemptCount.isAcceptableOrUnknown(
          data['attempt_count']!,
          _attemptCountMeta,
        ),
      );
    }
    if (data.containsKey('next_attempt_at')) {
      context.handle(
        _nextAttemptAtMeta,
        nextAttemptAt.isAcceptableOrUnknown(
          data['next_attempt_at']!,
          _nextAttemptAtMeta,
        ),
      );
    }
    if (data.containsKey('lease_until')) {
      context.handle(
        _leaseUntilMeta,
        leaseUntil.isAcceptableOrUnknown(data['lease_until']!, _leaseUntilMeta),
      );
    }
    if (data.containsKey('last_error_code')) {
      context.handle(
        _lastErrorCodeMeta,
        lastErrorCode.isAcceptableOrUnknown(
          data['last_error_code']!,
          _lastErrorCodeMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('acknowledged_at')) {
      context.handle(
        _acknowledgedAtMeta,
        acknowledgedAt.isAcceptableOrUnknown(
          data['acknowledged_at']!,
          _acknowledgedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {operationId};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, operationId},
    {userId, entityType, entityId, localRevision},
  ];
  @override
  SyncOutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncOutboxData(
      operationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      action: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}action'],
      )!,
      localRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_revision'],
      )!,
      predecessorOperationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}predecessor_operation_id'],
      ),
      baseVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_version'],
      ),
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      payloadHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_hash'],
      ),
      sealedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sealed_at'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      attemptCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempt_count'],
      )!,
      nextAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}next_attempt_at'],
      ),
      leaseUntil: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}lease_until'],
      ),
      lastErrorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error_code'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      acknowledgedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}acknowledged_at'],
      ),
    );
  }

  @override
  SyncOutbox createAlias(String alias) {
    return SyncOutbox(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(user_id, operation_id)',
    'UNIQUE(user_id, entity_type, entity_id, local_revision)',
    'CHECK(predecessor_operation_id IS NULL OR predecessor_operation_id <> operation_id)',
    'CHECK(sealed_at IS NULL OR(base_version IS NOT NULL AND payload_hash IS NOT NULL))',
    'FOREIGN KEY(user_id, predecessor_operation_id)REFERENCES sync_outbox(user_id, operation_id)ON UPDATE RESTRICT ON DELETE RESTRICT',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class SyncOutboxData extends DataClass implements Insertable<SyncOutboxData> {
  final String operationId;
  final String userId;
  final String entityType;
  final String entityId;
  final String action;
  final int localRevision;
  final String? predecessorOperationId;
  final int? baseVersion;
  final String payload;
  final String? payloadHash;
  final int? sealedAt;
  final String status;
  final int attemptCount;
  final int? nextAttemptAt;
  final int? leaseUntil;
  final String? lastErrorCode;
  final int createdAt;
  final int? acknowledgedAt;
  const SyncOutboxData({
    required this.operationId,
    required this.userId,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.localRevision,
    this.predecessorOperationId,
    this.baseVersion,
    required this.payload,
    this.payloadHash,
    this.sealedAt,
    required this.status,
    required this.attemptCount,
    this.nextAttemptAt,
    this.leaseUntil,
    this.lastErrorCode,
    required this.createdAt,
    this.acknowledgedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['operation_id'] = Variable<String>(operationId);
    map['user_id'] = Variable<String>(userId);
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<String>(entityId);
    map['action'] = Variable<String>(action);
    map['local_revision'] = Variable<int>(localRevision);
    if (!nullToAbsent || predecessorOperationId != null) {
      map['predecessor_operation_id'] = Variable<String>(
        predecessorOperationId,
      );
    }
    if (!nullToAbsent || baseVersion != null) {
      map['base_version'] = Variable<int>(baseVersion);
    }
    map['payload'] = Variable<String>(payload);
    if (!nullToAbsent || payloadHash != null) {
      map['payload_hash'] = Variable<String>(payloadHash);
    }
    if (!nullToAbsent || sealedAt != null) {
      map['sealed_at'] = Variable<int>(sealedAt);
    }
    map['status'] = Variable<String>(status);
    map['attempt_count'] = Variable<int>(attemptCount);
    if (!nullToAbsent || nextAttemptAt != null) {
      map['next_attempt_at'] = Variable<int>(nextAttemptAt);
    }
    if (!nullToAbsent || leaseUntil != null) {
      map['lease_until'] = Variable<int>(leaseUntil);
    }
    if (!nullToAbsent || lastErrorCode != null) {
      map['last_error_code'] = Variable<String>(lastErrorCode);
    }
    map['created_at'] = Variable<int>(createdAt);
    if (!nullToAbsent || acknowledgedAt != null) {
      map['acknowledged_at'] = Variable<int>(acknowledgedAt);
    }
    return map;
  }

  SyncOutboxCompanion toCompanion(bool nullToAbsent) {
    return SyncOutboxCompanion(
      operationId: Value(operationId),
      userId: Value(userId),
      entityType: Value(entityType),
      entityId: Value(entityId),
      action: Value(action),
      localRevision: Value(localRevision),
      predecessorOperationId: predecessorOperationId == null && nullToAbsent
          ? const Value.absent()
          : Value(predecessorOperationId),
      baseVersion: baseVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(baseVersion),
      payload: Value(payload),
      payloadHash: payloadHash == null && nullToAbsent
          ? const Value.absent()
          : Value(payloadHash),
      sealedAt: sealedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(sealedAt),
      status: Value(status),
      attemptCount: Value(attemptCount),
      nextAttemptAt: nextAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(nextAttemptAt),
      leaseUntil: leaseUntil == null && nullToAbsent
          ? const Value.absent()
          : Value(leaseUntil),
      lastErrorCode: lastErrorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(lastErrorCode),
      createdAt: Value(createdAt),
      acknowledgedAt: acknowledgedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(acknowledgedAt),
    );
  }

  factory SyncOutboxData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncOutboxData(
      operationId: serializer.fromJson<String>(json['operation_id']),
      userId: serializer.fromJson<String>(json['user_id']),
      entityType: serializer.fromJson<String>(json['entity_type']),
      entityId: serializer.fromJson<String>(json['entity_id']),
      action: serializer.fromJson<String>(json['action']),
      localRevision: serializer.fromJson<int>(json['local_revision']),
      predecessorOperationId: serializer.fromJson<String?>(
        json['predecessor_operation_id'],
      ),
      baseVersion: serializer.fromJson<int?>(json['base_version']),
      payload: serializer.fromJson<String>(json['payload']),
      payloadHash: serializer.fromJson<String?>(json['payload_hash']),
      sealedAt: serializer.fromJson<int?>(json['sealed_at']),
      status: serializer.fromJson<String>(json['status']),
      attemptCount: serializer.fromJson<int>(json['attempt_count']),
      nextAttemptAt: serializer.fromJson<int?>(json['next_attempt_at']),
      leaseUntil: serializer.fromJson<int?>(json['lease_until']),
      lastErrorCode: serializer.fromJson<String?>(json['last_error_code']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      acknowledgedAt: serializer.fromJson<int?>(json['acknowledged_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'operation_id': serializer.toJson<String>(operationId),
      'user_id': serializer.toJson<String>(userId),
      'entity_type': serializer.toJson<String>(entityType),
      'entity_id': serializer.toJson<String>(entityId),
      'action': serializer.toJson<String>(action),
      'local_revision': serializer.toJson<int>(localRevision),
      'predecessor_operation_id': serializer.toJson<String?>(
        predecessorOperationId,
      ),
      'base_version': serializer.toJson<int?>(baseVersion),
      'payload': serializer.toJson<String>(payload),
      'payload_hash': serializer.toJson<String?>(payloadHash),
      'sealed_at': serializer.toJson<int?>(sealedAt),
      'status': serializer.toJson<String>(status),
      'attempt_count': serializer.toJson<int>(attemptCount),
      'next_attempt_at': serializer.toJson<int?>(nextAttemptAt),
      'lease_until': serializer.toJson<int?>(leaseUntil),
      'last_error_code': serializer.toJson<String?>(lastErrorCode),
      'created_at': serializer.toJson<int>(createdAt),
      'acknowledged_at': serializer.toJson<int?>(acknowledgedAt),
    };
  }

  SyncOutboxData copyWith({
    String? operationId,
    String? userId,
    String? entityType,
    String? entityId,
    String? action,
    int? localRevision,
    Value<String?> predecessorOperationId = const Value.absent(),
    Value<int?> baseVersion = const Value.absent(),
    String? payload,
    Value<String?> payloadHash = const Value.absent(),
    Value<int?> sealedAt = const Value.absent(),
    String? status,
    int? attemptCount,
    Value<int?> nextAttemptAt = const Value.absent(),
    Value<int?> leaseUntil = const Value.absent(),
    Value<String?> lastErrorCode = const Value.absent(),
    int? createdAt,
    Value<int?> acknowledgedAt = const Value.absent(),
  }) => SyncOutboxData(
    operationId: operationId ?? this.operationId,
    userId: userId ?? this.userId,
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    action: action ?? this.action,
    localRevision: localRevision ?? this.localRevision,
    predecessorOperationId: predecessorOperationId.present
        ? predecessorOperationId.value
        : this.predecessorOperationId,
    baseVersion: baseVersion.present ? baseVersion.value : this.baseVersion,
    payload: payload ?? this.payload,
    payloadHash: payloadHash.present ? payloadHash.value : this.payloadHash,
    sealedAt: sealedAt.present ? sealedAt.value : this.sealedAt,
    status: status ?? this.status,
    attemptCount: attemptCount ?? this.attemptCount,
    nextAttemptAt: nextAttemptAt.present
        ? nextAttemptAt.value
        : this.nextAttemptAt,
    leaseUntil: leaseUntil.present ? leaseUntil.value : this.leaseUntil,
    lastErrorCode: lastErrorCode.present
        ? lastErrorCode.value
        : this.lastErrorCode,
    createdAt: createdAt ?? this.createdAt,
    acknowledgedAt: acknowledgedAt.present
        ? acknowledgedAt.value
        : this.acknowledgedAt,
  );
  SyncOutboxData copyWithCompanion(SyncOutboxCompanion data) {
    return SyncOutboxData(
      operationId: data.operationId.present
          ? data.operationId.value
          : this.operationId,
      userId: data.userId.present ? data.userId.value : this.userId,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      action: data.action.present ? data.action.value : this.action,
      localRevision: data.localRevision.present
          ? data.localRevision.value
          : this.localRevision,
      predecessorOperationId: data.predecessorOperationId.present
          ? data.predecessorOperationId.value
          : this.predecessorOperationId,
      baseVersion: data.baseVersion.present
          ? data.baseVersion.value
          : this.baseVersion,
      payload: data.payload.present ? data.payload.value : this.payload,
      payloadHash: data.payloadHash.present
          ? data.payloadHash.value
          : this.payloadHash,
      sealedAt: data.sealedAt.present ? data.sealedAt.value : this.sealedAt,
      status: data.status.present ? data.status.value : this.status,
      attemptCount: data.attemptCount.present
          ? data.attemptCount.value
          : this.attemptCount,
      nextAttemptAt: data.nextAttemptAt.present
          ? data.nextAttemptAt.value
          : this.nextAttemptAt,
      leaseUntil: data.leaseUntil.present
          ? data.leaseUntil.value
          : this.leaseUntil,
      lastErrorCode: data.lastErrorCode.present
          ? data.lastErrorCode.value
          : this.lastErrorCode,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      acknowledgedAt: data.acknowledgedAt.present
          ? data.acknowledgedAt.value
          : this.acknowledgedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxData(')
          ..write('operationId: $operationId, ')
          ..write('userId: $userId, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('action: $action, ')
          ..write('localRevision: $localRevision, ')
          ..write('predecessorOperationId: $predecessorOperationId, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payload: $payload, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('sealedAt: $sealedAt, ')
          ..write('status: $status, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('leaseUntil: $leaseUntil, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('createdAt: $createdAt, ')
          ..write('acknowledgedAt: $acknowledgedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    operationId,
    userId,
    entityType,
    entityId,
    action,
    localRevision,
    predecessorOperationId,
    baseVersion,
    payload,
    payloadHash,
    sealedAt,
    status,
    attemptCount,
    nextAttemptAt,
    leaseUntil,
    lastErrorCode,
    createdAt,
    acknowledgedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncOutboxData &&
          other.operationId == this.operationId &&
          other.userId == this.userId &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.action == this.action &&
          other.localRevision == this.localRevision &&
          other.predecessorOperationId == this.predecessorOperationId &&
          other.baseVersion == this.baseVersion &&
          other.payload == this.payload &&
          other.payloadHash == this.payloadHash &&
          other.sealedAt == this.sealedAt &&
          other.status == this.status &&
          other.attemptCount == this.attemptCount &&
          other.nextAttemptAt == this.nextAttemptAt &&
          other.leaseUntil == this.leaseUntil &&
          other.lastErrorCode == this.lastErrorCode &&
          other.createdAt == this.createdAt &&
          other.acknowledgedAt == this.acknowledgedAt);
}

class SyncOutboxCompanion extends UpdateCompanion<SyncOutboxData> {
  final Value<String> operationId;
  final Value<String> userId;
  final Value<String> entityType;
  final Value<String> entityId;
  final Value<String> action;
  final Value<int> localRevision;
  final Value<String?> predecessorOperationId;
  final Value<int?> baseVersion;
  final Value<String> payload;
  final Value<String?> payloadHash;
  final Value<int?> sealedAt;
  final Value<String> status;
  final Value<int> attemptCount;
  final Value<int?> nextAttemptAt;
  final Value<int?> leaseUntil;
  final Value<String?> lastErrorCode;
  final Value<int> createdAt;
  final Value<int?> acknowledgedAt;
  final Value<int> rowid;
  const SyncOutboxCompanion({
    this.operationId = const Value.absent(),
    this.userId = const Value.absent(),
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.action = const Value.absent(),
    this.localRevision = const Value.absent(),
    this.predecessorOperationId = const Value.absent(),
    this.baseVersion = const Value.absent(),
    this.payload = const Value.absent(),
    this.payloadHash = const Value.absent(),
    this.sealedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.attemptCount = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.leaseUntil = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.acknowledgedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncOutboxCompanion.insert({
    required String operationId,
    required String userId,
    required String entityType,
    required String entityId,
    required String action,
    required int localRevision,
    this.predecessorOperationId = const Value.absent(),
    this.baseVersion = const Value.absent(),
    required String payload,
    this.payloadHash = const Value.absent(),
    this.sealedAt = const Value.absent(),
    required String status,
    this.attemptCount = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.leaseUntil = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    required int createdAt,
    this.acknowledgedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : operationId = Value(operationId),
       userId = Value(userId),
       entityType = Value(entityType),
       entityId = Value(entityId),
       action = Value(action),
       localRevision = Value(localRevision),
       payload = Value(payload),
       status = Value(status),
       createdAt = Value(createdAt);
  static Insertable<SyncOutboxData> custom({
    Expression<String>? operationId,
    Expression<String>? userId,
    Expression<String>? entityType,
    Expression<String>? entityId,
    Expression<String>? action,
    Expression<int>? localRevision,
    Expression<String>? predecessorOperationId,
    Expression<int>? baseVersion,
    Expression<String>? payload,
    Expression<String>? payloadHash,
    Expression<int>? sealedAt,
    Expression<String>? status,
    Expression<int>? attemptCount,
    Expression<int>? nextAttemptAt,
    Expression<int>? leaseUntil,
    Expression<String>? lastErrorCode,
    Expression<int>? createdAt,
    Expression<int>? acknowledgedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (operationId != null) 'operation_id': operationId,
      if (userId != null) 'user_id': userId,
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (action != null) 'action': action,
      if (localRevision != null) 'local_revision': localRevision,
      if (predecessorOperationId != null)
        'predecessor_operation_id': predecessorOperationId,
      if (baseVersion != null) 'base_version': baseVersion,
      if (payload != null) 'payload': payload,
      if (payloadHash != null) 'payload_hash': payloadHash,
      if (sealedAt != null) 'sealed_at': sealedAt,
      if (status != null) 'status': status,
      if (attemptCount != null) 'attempt_count': attemptCount,
      if (nextAttemptAt != null) 'next_attempt_at': nextAttemptAt,
      if (leaseUntil != null) 'lease_until': leaseUntil,
      if (lastErrorCode != null) 'last_error_code': lastErrorCode,
      if (createdAt != null) 'created_at': createdAt,
      if (acknowledgedAt != null) 'acknowledged_at': acknowledgedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncOutboxCompanion copyWith({
    Value<String>? operationId,
    Value<String>? userId,
    Value<String>? entityType,
    Value<String>? entityId,
    Value<String>? action,
    Value<int>? localRevision,
    Value<String?>? predecessorOperationId,
    Value<int?>? baseVersion,
    Value<String>? payload,
    Value<String?>? payloadHash,
    Value<int?>? sealedAt,
    Value<String>? status,
    Value<int>? attemptCount,
    Value<int?>? nextAttemptAt,
    Value<int?>? leaseUntil,
    Value<String?>? lastErrorCode,
    Value<int>? createdAt,
    Value<int?>? acknowledgedAt,
    Value<int>? rowid,
  }) {
    return SyncOutboxCompanion(
      operationId: operationId ?? this.operationId,
      userId: userId ?? this.userId,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      action: action ?? this.action,
      localRevision: localRevision ?? this.localRevision,
      predecessorOperationId:
          predecessorOperationId ?? this.predecessorOperationId,
      baseVersion: baseVersion ?? this.baseVersion,
      payload: payload ?? this.payload,
      payloadHash: payloadHash ?? this.payloadHash,
      sealedAt: sealedAt ?? this.sealedAt,
      status: status ?? this.status,
      attemptCount: attemptCount ?? this.attemptCount,
      nextAttemptAt: nextAttemptAt ?? this.nextAttemptAt,
      leaseUntil: leaseUntil ?? this.leaseUntil,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      createdAt: createdAt ?? this.createdAt,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (operationId.present) {
      map['operation_id'] = Variable<String>(operationId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (action.present) {
      map['action'] = Variable<String>(action.value);
    }
    if (localRevision.present) {
      map['local_revision'] = Variable<int>(localRevision.value);
    }
    if (predecessorOperationId.present) {
      map['predecessor_operation_id'] = Variable<String>(
        predecessorOperationId.value,
      );
    }
    if (baseVersion.present) {
      map['base_version'] = Variable<int>(baseVersion.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (payloadHash.present) {
      map['payload_hash'] = Variable<String>(payloadHash.value);
    }
    if (sealedAt.present) {
      map['sealed_at'] = Variable<int>(sealedAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (attemptCount.present) {
      map['attempt_count'] = Variable<int>(attemptCount.value);
    }
    if (nextAttemptAt.present) {
      map['next_attempt_at'] = Variable<int>(nextAttemptAt.value);
    }
    if (leaseUntil.present) {
      map['lease_until'] = Variable<int>(leaseUntil.value);
    }
    if (lastErrorCode.present) {
      map['last_error_code'] = Variable<String>(lastErrorCode.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (acknowledgedAt.present) {
      map['acknowledged_at'] = Variable<int>(acknowledgedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxCompanion(')
          ..write('operationId: $operationId, ')
          ..write('userId: $userId, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('action: $action, ')
          ..write('localRevision: $localRevision, ')
          ..write('predecessorOperationId: $predecessorOperationId, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('payload: $payload, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('sealedAt: $sealedAt, ')
          ..write('status: $status, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('leaseUntil: $leaseUntil, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('createdAt: $createdAt, ')
          ..write('acknowledgedAt: $acknowledgedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class OutboxDependencies extends Table
    with TableInfo<OutboxDependencies, OutboxDependency> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  OutboxDependencies(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _operationIdMeta = const VerificationMeta(
    'operationId',
  );
  late final GeneratedColumn<String> operationId = GeneratedColumn<String>(
    'operation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(operation_id) = \'text\' AND length(operation_id) = 36 AND operation_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _dependsOnOperationIdMeta =
      const VerificationMeta('dependsOnOperationId');
  late final GeneratedColumn<String> dependsOnOperationId =
      GeneratedColumn<String>(
        'depends_on_operation_id',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL CHECK (typeof(depends_on_operation_id) = \'text\' AND length(depends_on_operation_id) = 36 AND depends_on_operation_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
      );
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    operationId,
    dependsOnOperationId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox_dependencies';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutboxDependency> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('operation_id')) {
      context.handle(
        _operationIdMeta,
        operationId.isAcceptableOrUnknown(
          data['operation_id']!,
          _operationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationIdMeta);
    }
    if (data.containsKey('depends_on_operation_id')) {
      context.handle(
        _dependsOnOperationIdMeta,
        dependsOnOperationId.isAcceptableOrUnknown(
          data['depends_on_operation_id']!,
          _dependsOnOperationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_dependsOnOperationIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {
    userId,
    operationId,
    dependsOnOperationId,
  };
  @override
  OutboxDependency map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxDependency(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      operationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_id'],
      )!,
      dependsOnOperationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}depends_on_operation_id'],
      )!,
    );
  }

  @override
  OutboxDependencies createAlias(String alias) {
    return OutboxDependencies(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'PRIMARY KEY(user_id, operation_id, depends_on_operation_id)',
    'CHECK(operation_id <> depends_on_operation_id)',
    'FOREIGN KEY(user_id, operation_id)REFERENCES sync_outbox(user_id, operation_id)ON UPDATE RESTRICT ON DELETE RESTRICT',
    'FOREIGN KEY(user_id, depends_on_operation_id)REFERENCES sync_outbox(user_id, operation_id)ON UPDATE RESTRICT ON DELETE RESTRICT',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class OutboxDependency extends DataClass
    implements Insertable<OutboxDependency> {
  final String userId;
  final String operationId;
  final String dependsOnOperationId;
  const OutboxDependency({
    required this.userId,
    required this.operationId,
    required this.dependsOnOperationId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<String>(userId);
    map['operation_id'] = Variable<String>(operationId);
    map['depends_on_operation_id'] = Variable<String>(dependsOnOperationId);
    return map;
  }

  OutboxDependenciesCompanion toCompanion(bool nullToAbsent) {
    return OutboxDependenciesCompanion(
      userId: Value(userId),
      operationId: Value(operationId),
      dependsOnOperationId: Value(dependsOnOperationId),
    );
  }

  factory OutboxDependency.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxDependency(
      userId: serializer.fromJson<String>(json['user_id']),
      operationId: serializer.fromJson<String>(json['operation_id']),
      dependsOnOperationId: serializer.fromJson<String>(
        json['depends_on_operation_id'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'user_id': serializer.toJson<String>(userId),
      'operation_id': serializer.toJson<String>(operationId),
      'depends_on_operation_id': serializer.toJson<String>(
        dependsOnOperationId,
      ),
    };
  }

  OutboxDependency copyWith({
    String? userId,
    String? operationId,
    String? dependsOnOperationId,
  }) => OutboxDependency(
    userId: userId ?? this.userId,
    operationId: operationId ?? this.operationId,
    dependsOnOperationId: dependsOnOperationId ?? this.dependsOnOperationId,
  );
  OutboxDependency copyWithCompanion(OutboxDependenciesCompanion data) {
    return OutboxDependency(
      userId: data.userId.present ? data.userId.value : this.userId,
      operationId: data.operationId.present
          ? data.operationId.value
          : this.operationId,
      dependsOnOperationId: data.dependsOnOperationId.present
          ? data.dependsOnOperationId.value
          : this.dependsOnOperationId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxDependency(')
          ..write('userId: $userId, ')
          ..write('operationId: $operationId, ')
          ..write('dependsOnOperationId: $dependsOnOperationId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(userId, operationId, dependsOnOperationId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxDependency &&
          other.userId == this.userId &&
          other.operationId == this.operationId &&
          other.dependsOnOperationId == this.dependsOnOperationId);
}

class OutboxDependenciesCompanion extends UpdateCompanion<OutboxDependency> {
  final Value<String> userId;
  final Value<String> operationId;
  final Value<String> dependsOnOperationId;
  final Value<int> rowid;
  const OutboxDependenciesCompanion({
    this.userId = const Value.absent(),
    this.operationId = const Value.absent(),
    this.dependsOnOperationId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OutboxDependenciesCompanion.insert({
    required String userId,
    required String operationId,
    required String dependsOnOperationId,
    this.rowid = const Value.absent(),
  }) : userId = Value(userId),
       operationId = Value(operationId),
       dependsOnOperationId = Value(dependsOnOperationId);
  static Insertable<OutboxDependency> custom({
    Expression<String>? userId,
    Expression<String>? operationId,
    Expression<String>? dependsOnOperationId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (operationId != null) 'operation_id': operationId,
      if (dependsOnOperationId != null)
        'depends_on_operation_id': dependsOnOperationId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OutboxDependenciesCompanion copyWith({
    Value<String>? userId,
    Value<String>? operationId,
    Value<String>? dependsOnOperationId,
    Value<int>? rowid,
  }) {
    return OutboxDependenciesCompanion(
      userId: userId ?? this.userId,
      operationId: operationId ?? this.operationId,
      dependsOnOperationId: dependsOnOperationId ?? this.dependsOnOperationId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (operationId.present) {
      map['operation_id'] = Variable<String>(operationId.value);
    }
    if (dependsOnOperationId.present) {
      map['depends_on_operation_id'] = Variable<String>(
        dependsOnOperationId.value,
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxDependenciesCompanion(')
          ..write('userId: $userId, ')
          ..write('operationId: $operationId, ')
          ..write('dependsOnOperationId: $dependsOnOperationId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class SyncCheckpoints extends Table
    with TableInfo<SyncCheckpoints, SyncCheckpoint> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  SyncCheckpoints(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _streamMeta = const VerificationMeta('stream');
  late final GeneratedColumn<String> stream = GeneratedColumn<String>(
    'stream',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'domain\' CHECK (typeof(stream) = \'text\' AND stream IN (\'domain\'))',
    defaultValue: const CustomExpression('\'domain\''),
  );
  static const VerificationMeta _cursorMeta = const VerificationMeta('cursor');
  late final GeneratedColumn<int> cursor = GeneratedColumn<int>(
    'cursor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(cursor) = \'integer\' AND cursor >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _bootstrapHighWaterMeta =
      const VerificationMeta('bootstrapHighWater');
  late final GeneratedColumn<int> bootstrapHighWater = GeneratedColumn<int>(
    'bootstrap_high_water',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (bootstrap_high_water IS NULL OR(typeof(bootstrap_high_water) = \'integer\' AND bootstrap_high_water >= 0))',
  );
  static const VerificationMeta _initializedMeta = const VerificationMeta(
    'initialized',
  );
  late final GeneratedColumn<bool> initialized = GeneratedColumn<bool>(
    'initialized',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(initialized) = \'integer\' AND initialized IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _lastPullAtMeta = const VerificationMeta(
    'lastPullAt',
  );
  late final GeneratedColumn<int> lastPullAt = GeneratedColumn<int>(
    'last_pull_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (last_pull_at IS NULL OR typeof(last_pull_at) = \'integer\')',
  );
  static const VerificationMeta _lastPushAtMeta = const VerificationMeta(
    'lastPushAt',
  );
  late final GeneratedColumn<int> lastPushAt = GeneratedColumn<int>(
    'last_push_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (last_push_at IS NULL OR typeof(last_push_at) = \'integer\')',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    stream,
    cursor,
    bootstrapHighWater,
    initialized,
    lastPullAt,
    lastPushAt,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_checkpoints';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncCheckpoint> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('stream')) {
      context.handle(
        _streamMeta,
        stream.isAcceptableOrUnknown(data['stream']!, _streamMeta),
      );
    }
    if (data.containsKey('cursor')) {
      context.handle(
        _cursorMeta,
        cursor.isAcceptableOrUnknown(data['cursor']!, _cursorMeta),
      );
    }
    if (data.containsKey('bootstrap_high_water')) {
      context.handle(
        _bootstrapHighWaterMeta,
        bootstrapHighWater.isAcceptableOrUnknown(
          data['bootstrap_high_water']!,
          _bootstrapHighWaterMeta,
        ),
      );
    }
    if (data.containsKey('initialized')) {
      context.handle(
        _initializedMeta,
        initialized.isAcceptableOrUnknown(
          data['initialized']!,
          _initializedMeta,
        ),
      );
    }
    if (data.containsKey('last_pull_at')) {
      context.handle(
        _lastPullAtMeta,
        lastPullAt.isAcceptableOrUnknown(
          data['last_pull_at']!,
          _lastPullAtMeta,
        ),
      );
    }
    if (data.containsKey('last_push_at')) {
      context.handle(
        _lastPushAtMeta,
        lastPushAt.isAcceptableOrUnknown(
          data['last_push_at']!,
          _lastPushAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {userId, stream};
  @override
  SyncCheckpoint map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncCheckpoint(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      stream: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stream'],
      )!,
      cursor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cursor'],
      )!,
      bootstrapHighWater: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}bootstrap_high_water'],
      ),
      initialized: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}initialized'],
      )!,
      lastPullAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_pull_at'],
      ),
      lastPushAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_push_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  SyncCheckpoints createAlias(String alias) {
    return SyncCheckpoints(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const ['PRIMARY KEY(user_id, stream)'];
  @override
  bool get dontWriteConstraints => true;
}

class SyncCheckpoint extends DataClass implements Insertable<SyncCheckpoint> {
  final String userId;
  final String stream;
  final int cursor;
  final int? bootstrapHighWater;
  final bool initialized;
  final int? lastPullAt;
  final int? lastPushAt;
  final int createdAt;
  final int updatedAt;
  const SyncCheckpoint({
    required this.userId,
    required this.stream,
    required this.cursor,
    this.bootstrapHighWater,
    required this.initialized,
    this.lastPullAt,
    this.lastPushAt,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<String>(userId);
    map['stream'] = Variable<String>(stream);
    map['cursor'] = Variable<int>(cursor);
    if (!nullToAbsent || bootstrapHighWater != null) {
      map['bootstrap_high_water'] = Variable<int>(bootstrapHighWater);
    }
    map['initialized'] = Variable<bool>(initialized);
    if (!nullToAbsent || lastPullAt != null) {
      map['last_pull_at'] = Variable<int>(lastPullAt);
    }
    if (!nullToAbsent || lastPushAt != null) {
      map['last_push_at'] = Variable<int>(lastPushAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  SyncCheckpointsCompanion toCompanion(bool nullToAbsent) {
    return SyncCheckpointsCompanion(
      userId: Value(userId),
      stream: Value(stream),
      cursor: Value(cursor),
      bootstrapHighWater: bootstrapHighWater == null && nullToAbsent
          ? const Value.absent()
          : Value(bootstrapHighWater),
      initialized: Value(initialized),
      lastPullAt: lastPullAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastPullAt),
      lastPushAt: lastPushAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastPushAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory SyncCheckpoint.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncCheckpoint(
      userId: serializer.fromJson<String>(json['user_id']),
      stream: serializer.fromJson<String>(json['stream']),
      cursor: serializer.fromJson<int>(json['cursor']),
      bootstrapHighWater: serializer.fromJson<int?>(
        json['bootstrap_high_water'],
      ),
      initialized: serializer.fromJson<bool>(json['initialized']),
      lastPullAt: serializer.fromJson<int?>(json['last_pull_at']),
      lastPushAt: serializer.fromJson<int?>(json['last_push_at']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'user_id': serializer.toJson<String>(userId),
      'stream': serializer.toJson<String>(stream),
      'cursor': serializer.toJson<int>(cursor),
      'bootstrap_high_water': serializer.toJson<int?>(bootstrapHighWater),
      'initialized': serializer.toJson<bool>(initialized),
      'last_pull_at': serializer.toJson<int?>(lastPullAt),
      'last_push_at': serializer.toJson<int?>(lastPushAt),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
    };
  }

  SyncCheckpoint copyWith({
    String? userId,
    String? stream,
    int? cursor,
    Value<int?> bootstrapHighWater = const Value.absent(),
    bool? initialized,
    Value<int?> lastPullAt = const Value.absent(),
    Value<int?> lastPushAt = const Value.absent(),
    int? createdAt,
    int? updatedAt,
  }) => SyncCheckpoint(
    userId: userId ?? this.userId,
    stream: stream ?? this.stream,
    cursor: cursor ?? this.cursor,
    bootstrapHighWater: bootstrapHighWater.present
        ? bootstrapHighWater.value
        : this.bootstrapHighWater,
    initialized: initialized ?? this.initialized,
    lastPullAt: lastPullAt.present ? lastPullAt.value : this.lastPullAt,
    lastPushAt: lastPushAt.present ? lastPushAt.value : this.lastPushAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SyncCheckpoint copyWithCompanion(SyncCheckpointsCompanion data) {
    return SyncCheckpoint(
      userId: data.userId.present ? data.userId.value : this.userId,
      stream: data.stream.present ? data.stream.value : this.stream,
      cursor: data.cursor.present ? data.cursor.value : this.cursor,
      bootstrapHighWater: data.bootstrapHighWater.present
          ? data.bootstrapHighWater.value
          : this.bootstrapHighWater,
      initialized: data.initialized.present
          ? data.initialized.value
          : this.initialized,
      lastPullAt: data.lastPullAt.present
          ? data.lastPullAt.value
          : this.lastPullAt,
      lastPushAt: data.lastPushAt.present
          ? data.lastPushAt.value
          : this.lastPushAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncCheckpoint(')
          ..write('userId: $userId, ')
          ..write('stream: $stream, ')
          ..write('cursor: $cursor, ')
          ..write('bootstrapHighWater: $bootstrapHighWater, ')
          ..write('initialized: $initialized, ')
          ..write('lastPullAt: $lastPullAt, ')
          ..write('lastPushAt: $lastPushAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    userId,
    stream,
    cursor,
    bootstrapHighWater,
    initialized,
    lastPullAt,
    lastPushAt,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncCheckpoint &&
          other.userId == this.userId &&
          other.stream == this.stream &&
          other.cursor == this.cursor &&
          other.bootstrapHighWater == this.bootstrapHighWater &&
          other.initialized == this.initialized &&
          other.lastPullAt == this.lastPullAt &&
          other.lastPushAt == this.lastPushAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class SyncCheckpointsCompanion extends UpdateCompanion<SyncCheckpoint> {
  final Value<String> userId;
  final Value<String> stream;
  final Value<int> cursor;
  final Value<int?> bootstrapHighWater;
  final Value<bool> initialized;
  final Value<int?> lastPullAt;
  final Value<int?> lastPushAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const SyncCheckpointsCompanion({
    this.userId = const Value.absent(),
    this.stream = const Value.absent(),
    this.cursor = const Value.absent(),
    this.bootstrapHighWater = const Value.absent(),
    this.initialized = const Value.absent(),
    this.lastPullAt = const Value.absent(),
    this.lastPushAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncCheckpointsCompanion.insert({
    required String userId,
    this.stream = const Value.absent(),
    this.cursor = const Value.absent(),
    this.bootstrapHighWater = const Value.absent(),
    this.initialized = const Value.absent(),
    this.lastPullAt = const Value.absent(),
    this.lastPushAt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : userId = Value(userId),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SyncCheckpoint> custom({
    Expression<String>? userId,
    Expression<String>? stream,
    Expression<int>? cursor,
    Expression<int>? bootstrapHighWater,
    Expression<bool>? initialized,
    Expression<int>? lastPullAt,
    Expression<int>? lastPushAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (stream != null) 'stream': stream,
      if (cursor != null) 'cursor': cursor,
      if (bootstrapHighWater != null)
        'bootstrap_high_water': bootstrapHighWater,
      if (initialized != null) 'initialized': initialized,
      if (lastPullAt != null) 'last_pull_at': lastPullAt,
      if (lastPushAt != null) 'last_push_at': lastPushAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncCheckpointsCompanion copyWith({
    Value<String>? userId,
    Value<String>? stream,
    Value<int>? cursor,
    Value<int?>? bootstrapHighWater,
    Value<bool>? initialized,
    Value<int?>? lastPullAt,
    Value<int?>? lastPushAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return SyncCheckpointsCompanion(
      userId: userId ?? this.userId,
      stream: stream ?? this.stream,
      cursor: cursor ?? this.cursor,
      bootstrapHighWater: bootstrapHighWater ?? this.bootstrapHighWater,
      initialized: initialized ?? this.initialized,
      lastPullAt: lastPullAt ?? this.lastPullAt,
      lastPushAt: lastPushAt ?? this.lastPushAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (stream.present) {
      map['stream'] = Variable<String>(stream.value);
    }
    if (cursor.present) {
      map['cursor'] = Variable<int>(cursor.value);
    }
    if (bootstrapHighWater.present) {
      map['bootstrap_high_water'] = Variable<int>(bootstrapHighWater.value);
    }
    if (initialized.present) {
      map['initialized'] = Variable<bool>(initialized.value);
    }
    if (lastPullAt.present) {
      map['last_pull_at'] = Variable<int>(lastPullAt.value);
    }
    if (lastPushAt.present) {
      map['last_push_at'] = Variable<int>(lastPushAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncCheckpointsCompanion(')
          ..write('userId: $userId, ')
          ..write('stream: $stream, ')
          ..write('cursor: $cursor, ')
          ..write('bootstrapHighWater: $bootstrapHighWater, ')
          ..write('initialized: $initialized, ')
          ..write('lastPullAt: $lastPullAt, ')
          ..write('lastPushAt: $lastPushAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class SyncConflicts extends Table with TableInfo<SyncConflicts, SyncConflict> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  SyncConflicts(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _operationIdMeta = const VerificationMeta(
    'operationId',
  );
  late final GeneratedColumn<String> operationId = GeneratedColumn<String>(
    'operation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(operation_id) = \'text\' AND length(operation_id) = 36 AND operation_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(entity_type) = \'text\' AND entity_type IN (\'profiles\', \'wallets\', \'categories\', \'transactions\', \'transfers\', \'budgets\', \'safe_to_spend_configs\'))',
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(entity_id) = \'text\' AND length(entity_id) = 36 AND entity_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(reason) = \'text\' AND reason IN (\'version\', \'deleted\', \'unique\', \'reference\'))',
  );
  static const VerificationMeta _baseVersionMeta = const VerificationMeta(
    'baseVersion',
  );
  late final GeneratedColumn<int> baseVersion = GeneratedColumn<int>(
    'base_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(base_version) = \'integer\' AND base_version >= 0)',
  );
  static const VerificationMeta _serverVersionMeta = const VerificationMeta(
    'serverVersion',
  );
  late final GeneratedColumn<int> serverVersion = GeneratedColumn<int>(
    'server_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(server_version) = \'integer\' AND server_version >= 0)',
  );
  static const VerificationMeta _localRevisionMeta = const VerificationMeta(
    'localRevision',
  );
  late final GeneratedColumn<int> localRevision = GeneratedColumn<int>(
    'local_revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(local_revision) = \'integer\' AND local_revision >= 1)',
  );
  static const VerificationMeta _localPayloadMeta = const VerificationMeta(
    'localPayload',
  );
  late final GeneratedColumn<String> localPayload = GeneratedColumn<String>(
    'local_payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(local_payload) = \'text\' AND json_valid(local_payload) = 1)',
  );
  static const VerificationMeta _serverPayloadMeta = const VerificationMeta(
    'serverPayload',
  );
  late final GeneratedColumn<String> serverPayload = GeneratedColumn<String>(
    'server_payload',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (server_payload IS NULL OR(typeof(server_payload) = \'text\' AND json_valid(server_payload) = 1))',
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(status) = \'text\' AND status IN (\'open\', \'resolution_pending\', \'resolved\'))',
  );
  static const VerificationMeta _resolutionMeta = const VerificationMeta(
    'resolution',
  );
  late final GeneratedColumn<String> resolution = GeneratedColumn<String>(
    'resolution',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (resolution IS NULL OR(typeof(resolution) = \'text\' AND resolution IN (\'local\', \'server\')))',
  );
  static const VerificationMeta _resolutionOperationIdMeta =
      const VerificationMeta('resolutionOperationId');
  late final GeneratedColumn<String> resolutionOperationId =
      GeneratedColumn<String>(
        'resolution_operation_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: 'CHECK (resolution_operation_id IS NULL OR(typeof(resolution_operation_id) = \'text\' AND length(resolution_operation_id) = 36 AND resolution_operation_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\'))',
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _resolvedAtMeta = const VerificationMeta(
    'resolvedAt',
  );
  late final GeneratedColumn<int> resolvedAt = GeneratedColumn<int>(
    'resolved_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (resolved_at IS NULL OR typeof(resolved_at) = \'integer\')',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    operationId,
    entityType,
    entityId,
    reason,
    baseVersion,
    serverVersion,
    localRevision,
    localPayload,
    serverPayload,
    status,
    resolution,
    resolutionOperationId,
    createdAt,
    updatedAt,
    resolvedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_conflicts';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncConflict> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('operation_id')) {
      context.handle(
        _operationIdMeta,
        operationId.isAcceptableOrUnknown(
          data['operation_id']!,
          _operationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationIdMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    } else if (isInserting) {
      context.missing(_reasonMeta);
    }
    if (data.containsKey('base_version')) {
      context.handle(
        _baseVersionMeta,
        baseVersion.isAcceptableOrUnknown(
          data['base_version']!,
          _baseVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseVersionMeta);
    }
    if (data.containsKey('server_version')) {
      context.handle(
        _serverVersionMeta,
        serverVersion.isAcceptableOrUnknown(
          data['server_version']!,
          _serverVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_serverVersionMeta);
    }
    if (data.containsKey('local_revision')) {
      context.handle(
        _localRevisionMeta,
        localRevision.isAcceptableOrUnknown(
          data['local_revision']!,
          _localRevisionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localRevisionMeta);
    }
    if (data.containsKey('local_payload')) {
      context.handle(
        _localPayloadMeta,
        localPayload.isAcceptableOrUnknown(
          data['local_payload']!,
          _localPayloadMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localPayloadMeta);
    }
    if (data.containsKey('server_payload')) {
      context.handle(
        _serverPayloadMeta,
        serverPayload.isAcceptableOrUnknown(
          data['server_payload']!,
          _serverPayloadMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('resolution')) {
      context.handle(
        _resolutionMeta,
        resolution.isAcceptableOrUnknown(data['resolution']!, _resolutionMeta),
      );
    }
    if (data.containsKey('resolution_operation_id')) {
      context.handle(
        _resolutionOperationIdMeta,
        resolutionOperationId.isAcceptableOrUnknown(
          data['resolution_operation_id']!,
          _resolutionOperationIdMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('resolved_at')) {
      context.handle(
        _resolvedAtMeta,
        resolvedAt.isAcceptableOrUnknown(data['resolved_at']!, _resolvedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, operationId},
  ];
  @override
  SyncConflict map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncConflict(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      operationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_id'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      )!,
      baseVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_version'],
      )!,
      serverVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_version'],
      )!,
      localRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_revision'],
      )!,
      localPayload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_payload'],
      )!,
      serverPayload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_payload'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      resolution: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resolution'],
      ),
      resolutionOperationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resolution_operation_id'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      resolvedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}resolved_at'],
      ),
    );
  }

  @override
  SyncConflicts createAlias(String alias) {
    return SyncConflicts(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(user_id, operation_id)',
    'CHECK((status = \'open\' AND resolution IS NULL AND resolution_operation_id IS NULL AND resolved_at IS NULL)OR(status = \'resolution_pending\' AND resolution IS NOT NULL AND resolution_operation_id IS NOT NULL AND resolved_at IS NULL)OR(status = \'resolved\' AND resolution IS NOT NULL AND resolution_operation_id IS NOT NULL AND resolved_at IS NOT NULL))',
    'FOREIGN KEY(user_id, operation_id)REFERENCES sync_outbox(user_id, operation_id)ON UPDATE RESTRICT ON DELETE RESTRICT',
    'FOREIGN KEY(user_id, resolution_operation_id)REFERENCES sync_outbox(user_id, operation_id)ON UPDATE RESTRICT ON DELETE RESTRICT',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class SyncConflict extends DataClass implements Insertable<SyncConflict> {
  final String id;
  final String userId;
  final String operationId;
  final String entityType;
  final String entityId;
  final String reason;
  final int baseVersion;
  final int serverVersion;
  final int localRevision;
  final String localPayload;
  final String? serverPayload;
  final String status;
  final String? resolution;
  final String? resolutionOperationId;
  final int createdAt;
  final int updatedAt;
  final int? resolvedAt;
  const SyncConflict({
    required this.id,
    required this.userId,
    required this.operationId,
    required this.entityType,
    required this.entityId,
    required this.reason,
    required this.baseVersion,
    required this.serverVersion,
    required this.localRevision,
    required this.localPayload,
    this.serverPayload,
    required this.status,
    this.resolution,
    this.resolutionOperationId,
    required this.createdAt,
    required this.updatedAt,
    this.resolvedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['operation_id'] = Variable<String>(operationId);
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<String>(entityId);
    map['reason'] = Variable<String>(reason);
    map['base_version'] = Variable<int>(baseVersion);
    map['server_version'] = Variable<int>(serverVersion);
    map['local_revision'] = Variable<int>(localRevision);
    map['local_payload'] = Variable<String>(localPayload);
    if (!nullToAbsent || serverPayload != null) {
      map['server_payload'] = Variable<String>(serverPayload);
    }
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || resolution != null) {
      map['resolution'] = Variable<String>(resolution);
    }
    if (!nullToAbsent || resolutionOperationId != null) {
      map['resolution_operation_id'] = Variable<String>(resolutionOperationId);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || resolvedAt != null) {
      map['resolved_at'] = Variable<int>(resolvedAt);
    }
    return map;
  }

  SyncConflictsCompanion toCompanion(bool nullToAbsent) {
    return SyncConflictsCompanion(
      id: Value(id),
      userId: Value(userId),
      operationId: Value(operationId),
      entityType: Value(entityType),
      entityId: Value(entityId),
      reason: Value(reason),
      baseVersion: Value(baseVersion),
      serverVersion: Value(serverVersion),
      localRevision: Value(localRevision),
      localPayload: Value(localPayload),
      serverPayload: serverPayload == null && nullToAbsent
          ? const Value.absent()
          : Value(serverPayload),
      status: Value(status),
      resolution: resolution == null && nullToAbsent
          ? const Value.absent()
          : Value(resolution),
      resolutionOperationId: resolutionOperationId == null && nullToAbsent
          ? const Value.absent()
          : Value(resolutionOperationId),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      resolvedAt: resolvedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(resolvedAt),
    );
  }

  factory SyncConflict.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncConflict(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      operationId: serializer.fromJson<String>(json['operation_id']),
      entityType: serializer.fromJson<String>(json['entity_type']),
      entityId: serializer.fromJson<String>(json['entity_id']),
      reason: serializer.fromJson<String>(json['reason']),
      baseVersion: serializer.fromJson<int>(json['base_version']),
      serverVersion: serializer.fromJson<int>(json['server_version']),
      localRevision: serializer.fromJson<int>(json['local_revision']),
      localPayload: serializer.fromJson<String>(json['local_payload']),
      serverPayload: serializer.fromJson<String?>(json['server_payload']),
      status: serializer.fromJson<String>(json['status']),
      resolution: serializer.fromJson<String?>(json['resolution']),
      resolutionOperationId: serializer.fromJson<String?>(
        json['resolution_operation_id'],
      ),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      resolvedAt: serializer.fromJson<int?>(json['resolved_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'operation_id': serializer.toJson<String>(operationId),
      'entity_type': serializer.toJson<String>(entityType),
      'entity_id': serializer.toJson<String>(entityId),
      'reason': serializer.toJson<String>(reason),
      'base_version': serializer.toJson<int>(baseVersion),
      'server_version': serializer.toJson<int>(serverVersion),
      'local_revision': serializer.toJson<int>(localRevision),
      'local_payload': serializer.toJson<String>(localPayload),
      'server_payload': serializer.toJson<String?>(serverPayload),
      'status': serializer.toJson<String>(status),
      'resolution': serializer.toJson<String?>(resolution),
      'resolution_operation_id': serializer.toJson<String?>(
        resolutionOperationId,
      ),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'resolved_at': serializer.toJson<int?>(resolvedAt),
    };
  }

  SyncConflict copyWith({
    String? id,
    String? userId,
    String? operationId,
    String? entityType,
    String? entityId,
    String? reason,
    int? baseVersion,
    int? serverVersion,
    int? localRevision,
    String? localPayload,
    Value<String?> serverPayload = const Value.absent(),
    String? status,
    Value<String?> resolution = const Value.absent(),
    Value<String?> resolutionOperationId = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    Value<int?> resolvedAt = const Value.absent(),
  }) => SyncConflict(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    operationId: operationId ?? this.operationId,
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    reason: reason ?? this.reason,
    baseVersion: baseVersion ?? this.baseVersion,
    serverVersion: serverVersion ?? this.serverVersion,
    localRevision: localRevision ?? this.localRevision,
    localPayload: localPayload ?? this.localPayload,
    serverPayload: serverPayload.present
        ? serverPayload.value
        : this.serverPayload,
    status: status ?? this.status,
    resolution: resolution.present ? resolution.value : this.resolution,
    resolutionOperationId: resolutionOperationId.present
        ? resolutionOperationId.value
        : this.resolutionOperationId,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    resolvedAt: resolvedAt.present ? resolvedAt.value : this.resolvedAt,
  );
  SyncConflict copyWithCompanion(SyncConflictsCompanion data) {
    return SyncConflict(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      operationId: data.operationId.present
          ? data.operationId.value
          : this.operationId,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      reason: data.reason.present ? data.reason.value : this.reason,
      baseVersion: data.baseVersion.present
          ? data.baseVersion.value
          : this.baseVersion,
      serverVersion: data.serverVersion.present
          ? data.serverVersion.value
          : this.serverVersion,
      localRevision: data.localRevision.present
          ? data.localRevision.value
          : this.localRevision,
      localPayload: data.localPayload.present
          ? data.localPayload.value
          : this.localPayload,
      serverPayload: data.serverPayload.present
          ? data.serverPayload.value
          : this.serverPayload,
      status: data.status.present ? data.status.value : this.status,
      resolution: data.resolution.present
          ? data.resolution.value
          : this.resolution,
      resolutionOperationId: data.resolutionOperationId.present
          ? data.resolutionOperationId.value
          : this.resolutionOperationId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      resolvedAt: data.resolvedAt.present
          ? data.resolvedAt.value
          : this.resolvedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncConflict(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('operationId: $operationId, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('reason: $reason, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('localRevision: $localRevision, ')
          ..write('localPayload: $localPayload, ')
          ..write('serverPayload: $serverPayload, ')
          ..write('status: $status, ')
          ..write('resolution: $resolution, ')
          ..write('resolutionOperationId: $resolutionOperationId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('resolvedAt: $resolvedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    operationId,
    entityType,
    entityId,
    reason,
    baseVersion,
    serverVersion,
    localRevision,
    localPayload,
    serverPayload,
    status,
    resolution,
    resolutionOperationId,
    createdAt,
    updatedAt,
    resolvedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncConflict &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.operationId == this.operationId &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.reason == this.reason &&
          other.baseVersion == this.baseVersion &&
          other.serverVersion == this.serverVersion &&
          other.localRevision == this.localRevision &&
          other.localPayload == this.localPayload &&
          other.serverPayload == this.serverPayload &&
          other.status == this.status &&
          other.resolution == this.resolution &&
          other.resolutionOperationId == this.resolutionOperationId &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.resolvedAt == this.resolvedAt);
}

class SyncConflictsCompanion extends UpdateCompanion<SyncConflict> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> operationId;
  final Value<String> entityType;
  final Value<String> entityId;
  final Value<String> reason;
  final Value<int> baseVersion;
  final Value<int> serverVersion;
  final Value<int> localRevision;
  final Value<String> localPayload;
  final Value<String?> serverPayload;
  final Value<String> status;
  final Value<String?> resolution;
  final Value<String?> resolutionOperationId;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> resolvedAt;
  final Value<int> rowid;
  const SyncConflictsCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.operationId = const Value.absent(),
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.reason = const Value.absent(),
    this.baseVersion = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.localRevision = const Value.absent(),
    this.localPayload = const Value.absent(),
    this.serverPayload = const Value.absent(),
    this.status = const Value.absent(),
    this.resolution = const Value.absent(),
    this.resolutionOperationId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.resolvedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncConflictsCompanion.insert({
    required String id,
    required String userId,
    required String operationId,
    required String entityType,
    required String entityId,
    required String reason,
    required int baseVersion,
    required int serverVersion,
    required int localRevision,
    required String localPayload,
    this.serverPayload = const Value.absent(),
    required String status,
    this.resolution = const Value.absent(),
    this.resolutionOperationId = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.resolvedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       operationId = Value(operationId),
       entityType = Value(entityType),
       entityId = Value(entityId),
       reason = Value(reason),
       baseVersion = Value(baseVersion),
       serverVersion = Value(serverVersion),
       localRevision = Value(localRevision),
       localPayload = Value(localPayload),
       status = Value(status),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SyncConflict> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? operationId,
    Expression<String>? entityType,
    Expression<String>? entityId,
    Expression<String>? reason,
    Expression<int>? baseVersion,
    Expression<int>? serverVersion,
    Expression<int>? localRevision,
    Expression<String>? localPayload,
    Expression<String>? serverPayload,
    Expression<String>? status,
    Expression<String>? resolution,
    Expression<String>? resolutionOperationId,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? resolvedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (operationId != null) 'operation_id': operationId,
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (reason != null) 'reason': reason,
      if (baseVersion != null) 'base_version': baseVersion,
      if (serverVersion != null) 'server_version': serverVersion,
      if (localRevision != null) 'local_revision': localRevision,
      if (localPayload != null) 'local_payload': localPayload,
      if (serverPayload != null) 'server_payload': serverPayload,
      if (status != null) 'status': status,
      if (resolution != null) 'resolution': resolution,
      if (resolutionOperationId != null)
        'resolution_operation_id': resolutionOperationId,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (resolvedAt != null) 'resolved_at': resolvedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncConflictsCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? operationId,
    Value<String>? entityType,
    Value<String>? entityId,
    Value<String>? reason,
    Value<int>? baseVersion,
    Value<int>? serverVersion,
    Value<int>? localRevision,
    Value<String>? localPayload,
    Value<String?>? serverPayload,
    Value<String>? status,
    Value<String?>? resolution,
    Value<String?>? resolutionOperationId,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? resolvedAt,
    Value<int>? rowid,
  }) {
    return SyncConflictsCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      operationId: operationId ?? this.operationId,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      reason: reason ?? this.reason,
      baseVersion: baseVersion ?? this.baseVersion,
      serverVersion: serverVersion ?? this.serverVersion,
      localRevision: localRevision ?? this.localRevision,
      localPayload: localPayload ?? this.localPayload,
      serverPayload: serverPayload ?? this.serverPayload,
      status: status ?? this.status,
      resolution: resolution ?? this.resolution,
      resolutionOperationId:
          resolutionOperationId ?? this.resolutionOperationId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (operationId.present) {
      map['operation_id'] = Variable<String>(operationId.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    if (baseVersion.present) {
      map['base_version'] = Variable<int>(baseVersion.value);
    }
    if (serverVersion.present) {
      map['server_version'] = Variable<int>(serverVersion.value);
    }
    if (localRevision.present) {
      map['local_revision'] = Variable<int>(localRevision.value);
    }
    if (localPayload.present) {
      map['local_payload'] = Variable<String>(localPayload.value);
    }
    if (serverPayload.present) {
      map['server_payload'] = Variable<String>(serverPayload.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (resolution.present) {
      map['resolution'] = Variable<String>(resolution.value);
    }
    if (resolutionOperationId.present) {
      map['resolution_operation_id'] = Variable<String>(
        resolutionOperationId.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (resolvedAt.present) {
      map['resolved_at'] = Variable<int>(resolvedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncConflictsCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('operationId: $operationId, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('reason: $reason, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('localRevision: $localRevision, ')
          ..write('localPayload: $localPayload, ')
          ..write('serverPayload: $serverPayload, ')
          ..write('status: $status, ')
          ..write('resolution: $resolution, ')
          ..write('resolutionOperationId: $resolutionOperationId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('resolvedAt: $resolvedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Profiles extends Table with TableInfo<Profiles, Profile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Profiles(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(display_name) = \'text\' AND trim(display_name) = display_name AND length(display_name) BETWEEN 1 AND 80)',
  );
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'IDR\' CHECK (typeof(currency) = \'text\' AND currency IN (\'IDR\'))',
    defaultValue: const CustomExpression('\'IDR\''),
  );
  static const VerificationMeta _accountingTimezoneMeta =
      const VerificationMeta('accountingTimezone');
  late final GeneratedColumn<String> accountingTimezone =
      GeneratedColumn<String>(
        'accounting_timezone',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: 'NOT NULL DEFAULT \'Asia/Jakarta\' CHECK (typeof(accounting_timezone) = \'text\' AND accounting_timezone IN (\'Asia/Jakarta\'))',
        defaultValue: const CustomExpression('\'Asia/Jakarta\''),
      );
  static const VerificationMeta _appearanceMeta = const VerificationMeta(
    'appearance',
  );
  late final GeneratedColumn<String> appearance = GeneratedColumn<String>(
    'appearance',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'light\' CHECK (typeof(appearance) = \'text\' AND appearance IN (\'light\', \'dark\'))',
    defaultValue: const CustomExpression('\'light\''),
  );
  static const VerificationMeta _onboardingCompletedAtMeta =
      const VerificationMeta('onboardingCompletedAt');
  late final GeneratedColumn<int> onboardingCompletedAt = GeneratedColumn<int>(
    'onboarding_completed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (onboarding_completed_at IS NULL OR typeof(onboarding_completed_at) = \'integer\')',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (deleted_at IS NULL OR typeof(deleted_at) = \'integer\')',
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(version) = \'integer\' AND version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    displayName,
    currency,
    accountingTimezone,
    appearance,
    onboardingCompletedAt,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'profiles';
  @override
  VerificationContext validateIntegrity(
    Insertable<Profile> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    }
    if (data.containsKey('accounting_timezone')) {
      context.handle(
        _accountingTimezoneMeta,
        accountingTimezone.isAcceptableOrUnknown(
          data['accounting_timezone']!,
          _accountingTimezoneMeta,
        ),
      );
    }
    if (data.containsKey('appearance')) {
      context.handle(
        _appearanceMeta,
        appearance.isAcceptableOrUnknown(data['appearance']!, _appearanceMeta),
      );
    }
    if (data.containsKey('onboarding_completed_at')) {
      context.handle(
        _onboardingCompletedAtMeta,
        onboardingCompletedAt.isAcceptableOrUnknown(
          data['onboarding_completed_at']!,
          _onboardingCompletedAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, id},
    {userId},
  ];
  @override
  Profile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Profile(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      accountingTimezone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}accounting_timezone'],
      )!,
      appearance: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}appearance'],
      )!,
      onboardingCompletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}onboarding_completed_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  Profiles createAlias(String alias) {
    return Profiles(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(user_id, id)',
    'UNIQUE(user_id)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Profile extends DataClass implements Insertable<Profile> {
  final String id;
  final String userId;
  final String displayName;
  final String currency;
  final String accountingTimezone;
  final String appearance;
  final int? onboardingCompletedAt;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  const Profile({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.currency,
    required this.accountingTimezone,
    required this.appearance,
    this.onboardingCompletedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['display_name'] = Variable<String>(displayName);
    map['currency'] = Variable<String>(currency);
    map['accounting_timezone'] = Variable<String>(accountingTimezone);
    map['appearance'] = Variable<String>(appearance);
    if (!nullToAbsent || onboardingCompletedAt != null) {
      map['onboarding_completed_at'] = Variable<int>(onboardingCompletedAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['version'] = Variable<int>(version);
    return map;
  }

  ProfilesCompanion toCompanion(bool nullToAbsent) {
    return ProfilesCompanion(
      id: Value(id),
      userId: Value(userId),
      displayName: Value(displayName),
      currency: Value(currency),
      accountingTimezone: Value(accountingTimezone),
      appearance: Value(appearance),
      onboardingCompletedAt: onboardingCompletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(onboardingCompletedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      version: Value(version),
    );
  }

  factory Profile.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Profile(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      displayName: serializer.fromJson<String>(json['display_name']),
      currency: serializer.fromJson<String>(json['currency']),
      accountingTimezone: serializer.fromJson<String>(
        json['accounting_timezone'],
      ),
      appearance: serializer.fromJson<String>(json['appearance']),
      onboardingCompletedAt: serializer.fromJson<int?>(
        json['onboarding_completed_at'],
      ),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'display_name': serializer.toJson<String>(displayName),
      'currency': serializer.toJson<String>(currency),
      'accounting_timezone': serializer.toJson<String>(accountingTimezone),
      'appearance': serializer.toJson<String>(appearance),
      'onboarding_completed_at': serializer.toJson<int?>(onboardingCompletedAt),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  Profile copyWith({
    String? id,
    String? userId,
    String? displayName,
    String? currency,
    String? accountingTimezone,
    String? appearance,
    Value<int?> onboardingCompletedAt = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? version,
  }) => Profile(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    displayName: displayName ?? this.displayName,
    currency: currency ?? this.currency,
    accountingTimezone: accountingTimezone ?? this.accountingTimezone,
    appearance: appearance ?? this.appearance,
    onboardingCompletedAt: onboardingCompletedAt.present
        ? onboardingCompletedAt.value
        : this.onboardingCompletedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    version: version ?? this.version,
  );
  Profile copyWithCompanion(ProfilesCompanion data) {
    return Profile(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      currency: data.currency.present ? data.currency.value : this.currency,
      accountingTimezone: data.accountingTimezone.present
          ? data.accountingTimezone.value
          : this.accountingTimezone,
      appearance: data.appearance.present
          ? data.appearance.value
          : this.appearance,
      onboardingCompletedAt: data.onboardingCompletedAt.present
          ? data.onboardingCompletedAt.value
          : this.onboardingCompletedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Profile(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('displayName: $displayName, ')
          ..write('currency: $currency, ')
          ..write('accountingTimezone: $accountingTimezone, ')
          ..write('appearance: $appearance, ')
          ..write('onboardingCompletedAt: $onboardingCompletedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    displayName,
    currency,
    accountingTimezone,
    appearance,
    onboardingCompletedAt,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Profile &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.displayName == this.displayName &&
          other.currency == this.currency &&
          other.accountingTimezone == this.accountingTimezone &&
          other.appearance == this.appearance &&
          other.onboardingCompletedAt == this.onboardingCompletedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.version == this.version);
}

class ProfilesCompanion extends UpdateCompanion<Profile> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> displayName;
  final Value<String> currency;
  final Value<String> accountingTimezone;
  final Value<String> appearance;
  final Value<int?> onboardingCompletedAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> version;
  final Value<int> rowid;
  const ProfilesCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.displayName = const Value.absent(),
    this.currency = const Value.absent(),
    this.accountingTimezone = const Value.absent(),
    this.appearance = const Value.absent(),
    this.onboardingCompletedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProfilesCompanion.insert({
    required String id,
    required String userId,
    required String displayName,
    this.currency = const Value.absent(),
    this.accountingTimezone = const Value.absent(),
    this.appearance = const Value.absent(),
    this.onboardingCompletedAt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       displayName = Value(displayName),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Profile> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? displayName,
    Expression<String>? currency,
    Expression<String>? accountingTimezone,
    Expression<String>? appearance,
    Expression<int>? onboardingCompletedAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (displayName != null) 'display_name': displayName,
      if (currency != null) 'currency': currency,
      if (accountingTimezone != null) 'accounting_timezone': accountingTimezone,
      if (appearance != null) 'appearance': appearance,
      if (onboardingCompletedAt != null)
        'onboarding_completed_at': onboardingCompletedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProfilesCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? displayName,
    Value<String>? currency,
    Value<String>? accountingTimezone,
    Value<String>? appearance,
    Value<int?>? onboardingCompletedAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return ProfilesCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      currency: currency ?? this.currency,
      accountingTimezone: accountingTimezone ?? this.accountingTimezone,
      appearance: appearance ?? this.appearance,
      onboardingCompletedAt:
          onboardingCompletedAt ?? this.onboardingCompletedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (accountingTimezone.present) {
      map['accounting_timezone'] = Variable<String>(accountingTimezone.value);
    }
    if (appearance.present) {
      map['appearance'] = Variable<String>(appearance.value);
    }
    if (onboardingCompletedAt.present) {
      map['onboarding_completed_at'] = Variable<int>(
        onboardingCompletedAt.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProfilesCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('displayName: $displayName, ')
          ..write('currency: $currency, ')
          ..write('accountingTimezone: $accountingTimezone, ')
          ..write('appearance: $appearance, ')
          ..write('onboardingCompletedAt: $onboardingCompletedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Budgets extends Table with TableInfo<Budgets, Budget> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Budgets(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(category_id) = \'text\' AND length(category_id) = 36 AND category_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _periodStartMeta = const VerificationMeta(
    'periodStart',
  );
  late final GeneratedColumn<String> periodStart = GeneratedColumn<String>(
    'period_start',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(period_start) = \'text\' AND length(period_start) = 10 AND period_start GLOB \'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\' AND date(period_start) = period_start AND substr(period_start, 9, 2) = \'01\')',
  );
  static const VerificationMeta _limitAmountMeta = const VerificationMeta(
    'limitAmount',
  );
  late final GeneratedColumn<int> limitAmount = GeneratedColumn<int>(
    'limit_amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(limit_amount) = \'integer\' AND limit_amount >= 1 AND limit_amount <= 1000000000000)',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (deleted_at IS NULL OR typeof(deleted_at) = \'integer\')',
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(version) = \'integer\' AND version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    categoryId,
    periodStart,
    limitAmount,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'budgets';
  @override
  VerificationContext validateIntegrity(
    Insertable<Budget> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryIdMeta);
    }
    if (data.containsKey('period_start')) {
      context.handle(
        _periodStartMeta,
        periodStart.isAcceptableOrUnknown(
          data['period_start']!,
          _periodStartMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_periodStartMeta);
    }
    if (data.containsKey('limit_amount')) {
      context.handle(
        _limitAmountMeta,
        limitAmount.isAcceptableOrUnknown(
          data['limit_amount']!,
          _limitAmountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_limitAmountMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, id},
  ];
  @override
  Budget map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Budget(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      )!,
      periodStart: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}period_start'],
      )!,
      limitAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}limit_amount'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  Budgets createAlias(String alias) {
    return Budgets(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(user_id, id)',
    'FOREIGN KEY(user_id, category_id)REFERENCES categories(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Budget extends DataClass implements Insertable<Budget> {
  final String id;
  final String userId;
  final String categoryId;
  final String periodStart;
  final int limitAmount;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  const Budget({
    required this.id,
    required this.userId,
    required this.categoryId,
    required this.periodStart,
    required this.limitAmount,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['category_id'] = Variable<String>(categoryId);
    map['period_start'] = Variable<String>(periodStart);
    map['limit_amount'] = Variable<int>(limitAmount);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['version'] = Variable<int>(version);
    return map;
  }

  BudgetsCompanion toCompanion(bool nullToAbsent) {
    return BudgetsCompanion(
      id: Value(id),
      userId: Value(userId),
      categoryId: Value(categoryId),
      periodStart: Value(periodStart),
      limitAmount: Value(limitAmount),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      version: Value(version),
    );
  }

  factory Budget.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Budget(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      categoryId: serializer.fromJson<String>(json['category_id']),
      periodStart: serializer.fromJson<String>(json['period_start']),
      limitAmount: serializer.fromJson<int>(json['limit_amount']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'category_id': serializer.toJson<String>(categoryId),
      'period_start': serializer.toJson<String>(periodStart),
      'limit_amount': serializer.toJson<int>(limitAmount),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  Budget copyWith({
    String? id,
    String? userId,
    String? categoryId,
    String? periodStart,
    int? limitAmount,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? version,
  }) => Budget(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    categoryId: categoryId ?? this.categoryId,
    periodStart: periodStart ?? this.periodStart,
    limitAmount: limitAmount ?? this.limitAmount,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    version: version ?? this.version,
  );
  Budget copyWithCompanion(BudgetsCompanion data) {
    return Budget(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      periodStart: data.periodStart.present
          ? data.periodStart.value
          : this.periodStart,
      limitAmount: data.limitAmount.present
          ? data.limitAmount.value
          : this.limitAmount,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Budget(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('categoryId: $categoryId, ')
          ..write('periodStart: $periodStart, ')
          ..write('limitAmount: $limitAmount, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    categoryId,
    periodStart,
    limitAmount,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Budget &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.categoryId == this.categoryId &&
          other.periodStart == this.periodStart &&
          other.limitAmount == this.limitAmount &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.version == this.version);
}

class BudgetsCompanion extends UpdateCompanion<Budget> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> categoryId;
  final Value<String> periodStart;
  final Value<int> limitAmount;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> version;
  final Value<int> rowid;
  const BudgetsCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.periodStart = const Value.absent(),
    this.limitAmount = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BudgetsCompanion.insert({
    required String id,
    required String userId,
    required String categoryId,
    required String periodStart,
    required int limitAmount,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       categoryId = Value(categoryId),
       periodStart = Value(periodStart),
       limitAmount = Value(limitAmount),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Budget> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? categoryId,
    Expression<String>? periodStart,
    Expression<int>? limitAmount,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (categoryId != null) 'category_id': categoryId,
      if (periodStart != null) 'period_start': periodStart,
      if (limitAmount != null) 'limit_amount': limitAmount,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BudgetsCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? categoryId,
    Value<String>? periodStart,
    Value<int>? limitAmount,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return BudgetsCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      categoryId: categoryId ?? this.categoryId,
      periodStart: periodStart ?? this.periodStart,
      limitAmount: limitAmount ?? this.limitAmount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (periodStart.present) {
      map['period_start'] = Variable<String>(periodStart.value);
    }
    if (limitAmount.present) {
      map['limit_amount'] = Variable<int>(limitAmount.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BudgetsCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('categoryId: $categoryId, ')
          ..write('periodStart: $periodStart, ')
          ..write('limitAmount: $limitAmount, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class SafeToSpendConfigs extends Table
    with TableInfo<SafeToSpendConfigs, SafeToSpendConfig> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  SafeToSpendConfigs(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (typeof(id) = \'text\' AND length(id) = 36 AND id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _selectionModeMeta = const VerificationMeta(
    'selectionMode',
  );
  late final GeneratedColumn<String> selectionMode = GeneratedColumn<String>(
    'selection_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(selection_mode) = \'text\' AND selection_mode IN (\'all_active\', \'selected\'))',
  );
  static const VerificationMeta _plannedObligationsMeta =
      const VerificationMeta('plannedObligations');
  late final GeneratedColumn<int> plannedObligations = GeneratedColumn<int>(
    'planned_obligations',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(planned_obligations) = \'integer\' AND planned_obligations >= 0 AND planned_obligations <= 1000000000000)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _emergencyReserveMeta = const VerificationMeta(
    'emergencyReserve',
  );
  late final GeneratedColumn<int> emergencyReserve = GeneratedColumn<int>(
    'emergency_reserve',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(emergency_reserve) = \'integer\' AND emergency_reserve >= 0 AND emergency_reserve <= 1000000000000)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _nextIncomeOnMeta = const VerificationMeta(
    'nextIncomeOn',
  );
  late final GeneratedColumn<String> nextIncomeOn = GeneratedColumn<String>(
    'next_income_on',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(next_income_on) = \'text\' AND length(next_income_on) = 10 AND next_income_on GLOB \'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\' AND date(next_income_on) = next_income_on)',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(created_at) = \'integer\')',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(updated_at) = \'integer\')',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'CHECK (deleted_at IS NULL OR typeof(deleted_at) = \'integer\')',
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (typeof(version) = \'integer\' AND version >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    selectionMode,
    plannedObligations,
    emergencyReserve,
    nextIncomeOn,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'safe_to_spend_configs';
  @override
  VerificationContext validateIntegrity(
    Insertable<SafeToSpendConfig> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('selection_mode')) {
      context.handle(
        _selectionModeMeta,
        selectionMode.isAcceptableOrUnknown(
          data['selection_mode']!,
          _selectionModeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_selectionModeMeta);
    }
    if (data.containsKey('planned_obligations')) {
      context.handle(
        _plannedObligationsMeta,
        plannedObligations.isAcceptableOrUnknown(
          data['planned_obligations']!,
          _plannedObligationsMeta,
        ),
      );
    }
    if (data.containsKey('emergency_reserve')) {
      context.handle(
        _emergencyReserveMeta,
        emergencyReserve.isAcceptableOrUnknown(
          data['emergency_reserve']!,
          _emergencyReserveMeta,
        ),
      );
    }
    if (data.containsKey('next_income_on')) {
      context.handle(
        _nextIncomeOnMeta,
        nextIncomeOn.isAcceptableOrUnknown(
          data['next_income_on']!,
          _nextIncomeOnMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_nextIncomeOnMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {userId, id},
    {userId},
  ];
  @override
  SafeToSpendConfig map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SafeToSpendConfig(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      selectionMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}selection_mode'],
      )!,
      plannedObligations: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}planned_obligations'],
      )!,
      emergencyReserve: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}emergency_reserve'],
      )!,
      nextIncomeOn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}next_income_on'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
    );
  }

  @override
  SafeToSpendConfigs createAlias(String alias) {
    return SafeToSpendConfigs(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'UNIQUE(user_id, id)',
    'UNIQUE(user_id)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class SafeToSpendConfig extends DataClass
    implements Insertable<SafeToSpendConfig> {
  final String id;
  final String userId;
  final String selectionMode;
  final int plannedObligations;
  final int emergencyReserve;
  final String nextIncomeOn;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  const SafeToSpendConfig({
    required this.id,
    required this.userId,
    required this.selectionMode,
    required this.plannedObligations,
    required this.emergencyReserve,
    required this.nextIncomeOn,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.version,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['selection_mode'] = Variable<String>(selectionMode);
    map['planned_obligations'] = Variable<int>(plannedObligations);
    map['emergency_reserve'] = Variable<int>(emergencyReserve);
    map['next_income_on'] = Variable<String>(nextIncomeOn);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['version'] = Variable<int>(version);
    return map;
  }

  SafeToSpendConfigsCompanion toCompanion(bool nullToAbsent) {
    return SafeToSpendConfigsCompanion(
      id: Value(id),
      userId: Value(userId),
      selectionMode: Value(selectionMode),
      plannedObligations: Value(plannedObligations),
      emergencyReserve: Value(emergencyReserve),
      nextIncomeOn: Value(nextIncomeOn),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      version: Value(version),
    );
  }

  factory SafeToSpendConfig.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SafeToSpendConfig(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['user_id']),
      selectionMode: serializer.fromJson<String>(json['selection_mode']),
      plannedObligations: serializer.fromJson<int>(json['planned_obligations']),
      emergencyReserve: serializer.fromJson<int>(json['emergency_reserve']),
      nextIncomeOn: serializer.fromJson<String>(json['next_income_on']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      version: serializer.fromJson<int>(json['version']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'user_id': serializer.toJson<String>(userId),
      'selection_mode': serializer.toJson<String>(selectionMode),
      'planned_obligations': serializer.toJson<int>(plannedObligations),
      'emergency_reserve': serializer.toJson<int>(emergencyReserve),
      'next_income_on': serializer.toJson<String>(nextIncomeOn),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'version': serializer.toJson<int>(version),
    };
  }

  SafeToSpendConfig copyWith({
    String? id,
    String? userId,
    String? selectionMode,
    int? plannedObligations,
    int? emergencyReserve,
    String? nextIncomeOn,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? version,
  }) => SafeToSpendConfig(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    selectionMode: selectionMode ?? this.selectionMode,
    plannedObligations: plannedObligations ?? this.plannedObligations,
    emergencyReserve: emergencyReserve ?? this.emergencyReserve,
    nextIncomeOn: nextIncomeOn ?? this.nextIncomeOn,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    version: version ?? this.version,
  );
  SafeToSpendConfig copyWithCompanion(SafeToSpendConfigsCompanion data) {
    return SafeToSpendConfig(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      selectionMode: data.selectionMode.present
          ? data.selectionMode.value
          : this.selectionMode,
      plannedObligations: data.plannedObligations.present
          ? data.plannedObligations.value
          : this.plannedObligations,
      emergencyReserve: data.emergencyReserve.present
          ? data.emergencyReserve.value
          : this.emergencyReserve,
      nextIncomeOn: data.nextIncomeOn.present
          ? data.nextIncomeOn.value
          : this.nextIncomeOn,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      version: data.version.present ? data.version.value : this.version,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SafeToSpendConfig(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('selectionMode: $selectionMode, ')
          ..write('plannedObligations: $plannedObligations, ')
          ..write('emergencyReserve: $emergencyReserve, ')
          ..write('nextIncomeOn: $nextIncomeOn, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    selectionMode,
    plannedObligations,
    emergencyReserve,
    nextIncomeOn,
    createdAt,
    updatedAt,
    deletedAt,
    version,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SafeToSpendConfig &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.selectionMode == this.selectionMode &&
          other.plannedObligations == this.plannedObligations &&
          other.emergencyReserve == this.emergencyReserve &&
          other.nextIncomeOn == this.nextIncomeOn &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.version == this.version);
}

class SafeToSpendConfigsCompanion extends UpdateCompanion<SafeToSpendConfig> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> selectionMode;
  final Value<int> plannedObligations;
  final Value<int> emergencyReserve;
  final Value<String> nextIncomeOn;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> version;
  final Value<int> rowid;
  const SafeToSpendConfigsCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.selectionMode = const Value.absent(),
    this.plannedObligations = const Value.absent(),
    this.emergencyReserve = const Value.absent(),
    this.nextIncomeOn = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SafeToSpendConfigsCompanion.insert({
    required String id,
    required String userId,
    required String selectionMode,
    this.plannedObligations = const Value.absent(),
    this.emergencyReserve = const Value.absent(),
    required String nextIncomeOn,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.version = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       selectionMode = Value(selectionMode),
       nextIncomeOn = Value(nextIncomeOn),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SafeToSpendConfig> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? selectionMode,
    Expression<int>? plannedObligations,
    Expression<int>? emergencyReserve,
    Expression<String>? nextIncomeOn,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? version,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (selectionMode != null) 'selection_mode': selectionMode,
      if (plannedObligations != null) 'planned_obligations': plannedObligations,
      if (emergencyReserve != null) 'emergency_reserve': emergencyReserve,
      if (nextIncomeOn != null) 'next_income_on': nextIncomeOn,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (version != null) 'version': version,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SafeToSpendConfigsCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? selectionMode,
    Value<int>? plannedObligations,
    Value<int>? emergencyReserve,
    Value<String>? nextIncomeOn,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? version,
    Value<int>? rowid,
  }) {
    return SafeToSpendConfigsCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      selectionMode: selectionMode ?? this.selectionMode,
      plannedObligations: plannedObligations ?? this.plannedObligations,
      emergencyReserve: emergencyReserve ?? this.emergencyReserve,
      nextIncomeOn: nextIncomeOn ?? this.nextIncomeOn,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (selectionMode.present) {
      map['selection_mode'] = Variable<String>(selectionMode.value);
    }
    if (plannedObligations.present) {
      map['planned_obligations'] = Variable<int>(plannedObligations.value);
    }
    if (emergencyReserve.present) {
      map['emergency_reserve'] = Variable<int>(emergencyReserve.value);
    }
    if (nextIncomeOn.present) {
      map['next_income_on'] = Variable<String>(nextIncomeOn.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SafeToSpendConfigsCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('selectionMode: $selectionMode, ')
          ..write('plannedObligations: $plannedObligations, ')
          ..write('emergencyReserve: $emergencyReserve, ')
          ..write('nextIncomeOn: $nextIncomeOn, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('version: $version, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class SafeToSpendWallets extends Table
    with TableInfo<SafeToSpendWallets, SafeToSpendWallet> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  SafeToSpendWallets(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(user_id) = \'text\' AND length(user_id) = 36 AND user_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _configIdMeta = const VerificationMeta(
    'configId',
  );
  late final GeneratedColumn<String> configId = GeneratedColumn<String>(
    'config_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(config_id) = \'text\' AND length(config_id) = 36 AND config_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  static const VerificationMeta _walletIdMeta = const VerificationMeta(
    'walletId',
  );
  late final GeneratedColumn<String> walletId = GeneratedColumn<String>(
    'wallet_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (typeof(wallet_id) = \'text\' AND length(wallet_id) = 36 AND wallet_id GLOB \'[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]\')',
  );
  @override
  List<GeneratedColumn> get $columns => [userId, configId, walletId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'safe_to_spend_wallets';
  @override
  VerificationContext validateIntegrity(
    Insertable<SafeToSpendWallet> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('config_id')) {
      context.handle(
        _configIdMeta,
        configId.isAcceptableOrUnknown(data['config_id']!, _configIdMeta),
      );
    } else if (isInserting) {
      context.missing(_configIdMeta);
    }
    if (data.containsKey('wallet_id')) {
      context.handle(
        _walletIdMeta,
        walletId.isAcceptableOrUnknown(data['wallet_id']!, _walletIdMeta),
      );
    } else if (isInserting) {
      context.missing(_walletIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {userId, configId, walletId};
  @override
  SafeToSpendWallet map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SafeToSpendWallet(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      configId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}config_id'],
      )!,
      walletId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wallet_id'],
      )!,
    );
  }

  @override
  SafeToSpendWallets createAlias(String alias) {
    return SafeToSpendWallets(attachedDatabase, alias);
  }

  @override
  List<String> get customConstraints => const [
    'PRIMARY KEY(user_id, config_id, wallet_id)',
    'FOREIGN KEY(user_id, config_id)REFERENCES safe_to_spend_configs(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
    'FOREIGN KEY(user_id, wallet_id)REFERENCES wallets(user_id, id)ON UPDATE RESTRICT ON DELETE RESTRICT',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class SafeToSpendWallet extends DataClass
    implements Insertable<SafeToSpendWallet> {
  final String userId;
  final String configId;
  final String walletId;
  const SafeToSpendWallet({
    required this.userId,
    required this.configId,
    required this.walletId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<String>(userId);
    map['config_id'] = Variable<String>(configId);
    map['wallet_id'] = Variable<String>(walletId);
    return map;
  }

  SafeToSpendWalletsCompanion toCompanion(bool nullToAbsent) {
    return SafeToSpendWalletsCompanion(
      userId: Value(userId),
      configId: Value(configId),
      walletId: Value(walletId),
    );
  }

  factory SafeToSpendWallet.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SafeToSpendWallet(
      userId: serializer.fromJson<String>(json['user_id']),
      configId: serializer.fromJson<String>(json['config_id']),
      walletId: serializer.fromJson<String>(json['wallet_id']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'user_id': serializer.toJson<String>(userId),
      'config_id': serializer.toJson<String>(configId),
      'wallet_id': serializer.toJson<String>(walletId),
    };
  }

  SafeToSpendWallet copyWith({
    String? userId,
    String? configId,
    String? walletId,
  }) => SafeToSpendWallet(
    userId: userId ?? this.userId,
    configId: configId ?? this.configId,
    walletId: walletId ?? this.walletId,
  );
  SafeToSpendWallet copyWithCompanion(SafeToSpendWalletsCompanion data) {
    return SafeToSpendWallet(
      userId: data.userId.present ? data.userId.value : this.userId,
      configId: data.configId.present ? data.configId.value : this.configId,
      walletId: data.walletId.present ? data.walletId.value : this.walletId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SafeToSpendWallet(')
          ..write('userId: $userId, ')
          ..write('configId: $configId, ')
          ..write('walletId: $walletId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(userId, configId, walletId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SafeToSpendWallet &&
          other.userId == this.userId &&
          other.configId == this.configId &&
          other.walletId == this.walletId);
}

class SafeToSpendWalletsCompanion extends UpdateCompanion<SafeToSpendWallet> {
  final Value<String> userId;
  final Value<String> configId;
  final Value<String> walletId;
  final Value<int> rowid;
  const SafeToSpendWalletsCompanion({
    this.userId = const Value.absent(),
    this.configId = const Value.absent(),
    this.walletId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SafeToSpendWalletsCompanion.insert({
    required String userId,
    required String configId,
    required String walletId,
    this.rowid = const Value.absent(),
  }) : userId = Value(userId),
       configId = Value(configId),
       walletId = Value(walletId);
  static Insertable<SafeToSpendWallet> custom({
    Expression<String>? userId,
    Expression<String>? configId,
    Expression<String>? walletId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (configId != null) 'config_id': configId,
      if (walletId != null) 'wallet_id': walletId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SafeToSpendWalletsCompanion copyWith({
    Value<String>? userId,
    Value<String>? configId,
    Value<String>? walletId,
    Value<int>? rowid,
  }) {
    return SafeToSpendWalletsCompanion(
      userId: userId ?? this.userId,
      configId: configId ?? this.configId,
      walletId: walletId ?? this.walletId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (configId.present) {
      map['config_id'] = Variable<String>(configId.value);
    }
    if (walletId.present) {
      map['wallet_id'] = Variable<String>(walletId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SafeToSpendWalletsCompanion(')
          ..write('userId: $userId, ')
          ..write('configId: $configId, ')
          ..write('walletId: $walletId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final Wallets wallets = Wallets(this);
  late final Categories categories = Categories(this);
  late final Transactions transactions = Transactions(this);
  late final Transfers transfers = Transfers(this);
  late final WalletMovements walletMovements = WalletMovements(this);
  late final ExpenseEvents expenseEvents = ExpenseEvents(this);
  late final ActivityEvents activityEvents = ActivityEvents(this);
  late final EntitySyncState entitySyncState = EntitySyncState(this);
  late final Index idxEntitySyncStateUserDirty = Index(
    'idx_entity_sync_state_user_dirty',
    'CREATE INDEX idx_entity_sync_state_user_dirty ON entity_sync_state (user_id, dirty)',
  );
  late final SyncOutbox syncOutbox = SyncOutbox(this);
  late final Index idxSyncOutboxUserStatusNextAttempt = Index(
    'idx_sync_outbox_user_status_next_attempt',
    'CREATE INDEX idx_sync_outbox_user_status_next_attempt ON sync_outbox (user_id, status, next_attempt_at)',
  );
  late final Index idxSyncOutboxUserEntityRev = Index(
    'idx_sync_outbox_user_entity_rev',
    'CREATE INDEX idx_sync_outbox_user_entity_rev ON sync_outbox (user_id, entity_type, entity_id, local_revision)',
  );
  late final OutboxDependencies outboxDependencies = OutboxDependencies(this);
  late final Index idxOutboxDependenciesUserDependsOn = Index(
    'idx_outbox_dependencies_user_depends_on',
    'CREATE INDEX idx_outbox_dependencies_user_depends_on ON outbox_dependencies (user_id, depends_on_operation_id)',
  );
  late final SyncCheckpoints syncCheckpoints = SyncCheckpoints(this);
  late final SyncConflicts syncConflicts = SyncConflicts(this);
  late final Index idxSyncConflictsUserStatus = Index(
    'idx_sync_conflicts_user_status',
    'CREATE INDEX idx_sync_conflicts_user_status ON sync_conflicts (user_id, status)',
  );
  late final Profiles profiles = Profiles(this);
  late final Index idxProfilesUserDeleted = Index(
    'idx_profiles_user_deleted',
    'CREATE INDEX idx_profiles_user_deleted ON profiles (user_id, deleted_at)',
  );
  late final Index idxWalletsUserDeleted = Index(
    'idx_wallets_user_deleted',
    'CREATE INDEX idx_wallets_user_deleted ON wallets (user_id, deleted_at)',
  );
  late final Index idxWalletsUserArchivedDeleted = Index(
    'idx_wallets_user_archived_deleted',
    'CREATE INDEX idx_wallets_user_archived_deleted ON wallets (user_id, archived_at, deleted_at)',
  );
  late final Index idxCategoriesUserDeleted = Index(
    'idx_categories_user_deleted',
    'CREATE INDEX idx_categories_user_deleted ON categories (user_id, deleted_at)',
  );
  late final Index idxCategoriesUserKindArchivedDeleted = Index(
    'idx_categories_user_kind_archived_deleted',
    'CREATE INDEX idx_categories_user_kind_archived_deleted ON categories (user_id, kind, archived_at, deleted_at)',
  );
  late final Index uqCategoriesUserSystemKey = Index(
    'uq_categories_user_system_key',
    'CREATE UNIQUE INDEX uq_categories_user_system_key ON categories (user_id, system_key) WHERE system_key IS NOT NULL',
  );
  late final Index idxTransactionsUserDeleted = Index(
    'idx_transactions_user_deleted',
    'CREATE INDEX idx_transactions_user_deleted ON transactions (user_id, deleted_at)',
  );
  late final Index idxTransactionsUserOccurredId = Index(
    'idx_transactions_user_occurred_id',
    'CREATE INDEX idx_transactions_user_occurred_id ON transactions (user_id, occurred_on, id) WHERE deleted_at IS NULL',
  );
  late final Index idxTransactionsUserWalletOccurred = Index(
    'idx_transactions_user_wallet_occurred',
    'CREATE INDEX idx_transactions_user_wallet_occurred ON transactions (user_id, wallet_id, occurred_on) WHERE deleted_at IS NULL',
  );
  late final Index idxTransactionsUserCategoryOccurred = Index(
    'idx_transactions_user_category_occurred',
    'CREATE INDEX idx_transactions_user_category_occurred ON transactions (user_id, category_id, occurred_on) WHERE deleted_at IS NULL',
  );
  late final Index idxTransfersUserDeleted = Index(
    'idx_transfers_user_deleted',
    'CREATE INDEX idx_transfers_user_deleted ON transfers (user_id, deleted_at)',
  );
  late final Index idxTransfersUserSourceOccurred = Index(
    'idx_transfers_user_source_occurred',
    'CREATE INDEX idx_transfers_user_source_occurred ON transfers (user_id, source_wallet_id, occurred_on) WHERE deleted_at IS NULL',
  );
  late final Index idxTransfersUserDestinationOccurred = Index(
    'idx_transfers_user_destination_occurred',
    'CREATE INDEX idx_transfers_user_destination_occurred ON transfers (user_id, destination_wallet_id, occurred_on) WHERE deleted_at IS NULL',
  );
  late final Index idxTransfersUserOccurredId = Index(
    'idx_transfers_user_occurred_id',
    'CREATE INDEX idx_transfers_user_occurred_id ON transfers (user_id, occurred_on, id) WHERE deleted_at IS NULL',
  );
  late final Budgets budgets = Budgets(this);
  late final Index idxBudgetsUserDeleted = Index(
    'idx_budgets_user_deleted',
    'CREATE INDEX idx_budgets_user_deleted ON budgets (user_id, deleted_at)',
  );
  late final Index idxBudgetsUserPeriodDeleted = Index(
    'idx_budgets_user_period_deleted',
    'CREATE INDEX idx_budgets_user_period_deleted ON budgets (user_id, period_start, deleted_at)',
  );
  late final Index uqBudgetsUserCategoryPeriodActive = Index(
    'uq_budgets_user_category_period_active',
    'CREATE UNIQUE INDEX uq_budgets_user_category_period_active ON budgets (user_id, category_id, period_start) WHERE deleted_at IS NULL',
  );
  late final SafeToSpendConfigs safeToSpendConfigs = SafeToSpendConfigs(this);
  late final Index idxSafeToSpendConfigsUserDeleted = Index(
    'idx_safe_to_spend_configs_user_deleted',
    'CREATE INDEX idx_safe_to_spend_configs_user_deleted ON safe_to_spend_configs (user_id, deleted_at)',
  );
  late final SafeToSpendWallets safeToSpendWallets = SafeToSpendWallets(this);
  late final Index idxSafeToSpendWalletsUserWallet = Index(
    'idx_safe_to_spend_wallets_user_wallet',
    'CREATE INDEX idx_safe_to_spend_wallets_user_wallet ON safe_to_spend_wallets (user_id, wallet_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    wallets,
    categories,
    transactions,
    transfers,
    walletMovements,
    expenseEvents,
    activityEvents,
    entitySyncState,
    idxEntitySyncStateUserDirty,
    syncOutbox,
    idxSyncOutboxUserStatusNextAttempt,
    idxSyncOutboxUserEntityRev,
    outboxDependencies,
    idxOutboxDependenciesUserDependsOn,
    syncCheckpoints,
    syncConflicts,
    idxSyncConflictsUserStatus,
    profiles,
    idxProfilesUserDeleted,
    idxWalletsUserDeleted,
    idxWalletsUserArchivedDeleted,
    idxCategoriesUserDeleted,
    idxCategoriesUserKindArchivedDeleted,
    uqCategoriesUserSystemKey,
    idxTransactionsUserDeleted,
    idxTransactionsUserOccurredId,
    idxTransactionsUserWalletOccurred,
    idxTransactionsUserCategoryOccurred,
    idxTransfersUserDeleted,
    idxTransfersUserSourceOccurred,
    idxTransfersUserDestinationOccurred,
    idxTransfersUserOccurredId,
    budgets,
    idxBudgetsUserDeleted,
    idxBudgetsUserPeriodDeleted,
    uqBudgetsUserCategoryPeriodActive,
    safeToSpendConfigs,
    idxSafeToSpendConfigsUserDeleted,
    safeToSpendWallets,
    idxSafeToSpendWalletsUserWallet,
  ];
}

typedef $WalletsCreateCompanionBuilder = WalletsCompanion Function({
  required String id,
  required String userId,
  required String name,
  required String type,
  Value<int> initialBalance,
  required String openedOn,
  required String iconKey,
  required String colorKey,
  Value<int?> archivedAt,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});
typedef $WalletsUpdateCompanionBuilder = WalletsCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> name,
  Value<String> type,
  Value<int> initialBalance,
  Value<String> openedOn,
  Value<String> iconKey,
  Value<String> colorKey,
  Value<int?> archivedAt,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});

class $WalletsFilterComposer extends Composer<_$AppDatabase, Wallets> {
  $WalletsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get initialBalance => $composableBuilder(
    column: $table.initialBalance,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get openedOn => $composableBuilder(
    column: $table.openedOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );
}

class $WalletsOrderingComposer extends Composer<_$AppDatabase, Wallets> {
  $WalletsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get initialBalance => $composableBuilder(
    column: $table.initialBalance,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get openedOn => $composableBuilder(
    column: $table.openedOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $WalletsAnnotationComposer extends Composer<_$AppDatabase, Wallets> {
  $WalletsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<int> get initialBalance => $composableBuilder(
    column: $table.initialBalance,
    builder: (column) => column,
  );

  GeneratedColumn<String> get openedOn =>
      $composableBuilder(column: $table.openedOn, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get colorKey =>
      $composableBuilder(column: $table.colorKey, builder: (column) => column);

  GeneratedColumn<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);
}

class $WalletsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Wallets,
          Wallet,
          $WalletsFilterComposer,
          $WalletsOrderingComposer,
          $WalletsAnnotationComposer,
          $WalletsCreateCompanionBuilder,
          $WalletsUpdateCompanionBuilder,
          (Wallet, BaseReferences<_$AppDatabase, Wallets, Wallet>),
          Wallet,
          PrefetchHooks Function()
        > {
  $WalletsTableManager(_$AppDatabase db, Wallets table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $WalletsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $WalletsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $WalletsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<int> initialBalance = const Value.absent(),
                Value<String> openedOn = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<String> colorKey = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WalletsCompanion(
                id: id,
                userId: userId,
                name: name,
                type: type,
                initialBalance: initialBalance,
                openedOn: openedOn,
                iconKey: iconKey,
                colorKey: colorKey,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String name,
                required String type,
                Value<int> initialBalance = const Value.absent(),
                required String openedOn,
                required String iconKey,
                required String colorKey,
                Value<int?> archivedAt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WalletsCompanion.insert(
                id: id,
                userId: userId,
                name: name,
                type: type,
                initialBalance: initialBalance,
                openedOn: openedOn,
                iconKey: iconKey,
                colorKey: colorKey,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Wallets, Wallet>(table),
                  BaseReferences<_$AppDatabase, Wallets, Wallet>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $WalletsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Wallets,
      Wallet,
      $WalletsFilterComposer,
      $WalletsOrderingComposer,
      $WalletsAnnotationComposer,
      $WalletsCreateCompanionBuilder,
      $WalletsUpdateCompanionBuilder,
      (Wallet, BaseReferences<_$AppDatabase, Wallets, Wallet>),
      Wallet,
      PrefetchHooks Function()
    >;
typedef $CategoriesCreateCompanionBuilder = CategoriesCompanion Function({
  required String id,
  required String userId,
  required String name,
  required String kind,
  required String iconKey,
  required String colorKey,
  Value<String?> systemKey,
  Value<int?> archivedAt,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});
typedef $CategoriesUpdateCompanionBuilder = CategoriesCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> name,
  Value<String> kind,
  Value<String> iconKey,
  Value<String> colorKey,
  Value<String?> systemKey,
  Value<int?> archivedAt,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});

class $CategoriesFilterComposer extends Composer<_$AppDatabase, Categories> {
  $CategoriesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get systemKey => $composableBuilder(
    column: $table.systemKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );
}

class $CategoriesOrderingComposer extends Composer<_$AppDatabase, Categories> {
  $CategoriesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get systemKey => $composableBuilder(
    column: $table.systemKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $CategoriesAnnotationComposer
    extends Composer<_$AppDatabase, Categories> {
  $CategoriesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get colorKey =>
      $composableBuilder(column: $table.colorKey, builder: (column) => column);

  GeneratedColumn<String> get systemKey =>
      $composableBuilder(column: $table.systemKey, builder: (column) => column);

  GeneratedColumn<int> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);
}

class $CategoriesTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Categories,
          Category,
          $CategoriesFilterComposer,
          $CategoriesOrderingComposer,
          $CategoriesAnnotationComposer,
          $CategoriesCreateCompanionBuilder,
          $CategoriesUpdateCompanionBuilder,
          (Category, BaseReferences<_$AppDatabase, Categories, Category>),
          Category,
          PrefetchHooks Function()
        > {
  $CategoriesTableManager(_$AppDatabase db, Categories table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $CategoriesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $CategoriesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $CategoriesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<String> colorKey = const Value.absent(),
                Value<String?> systemKey = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoriesCompanion(
                id: id,
                userId: userId,
                name: name,
                kind: kind,
                iconKey: iconKey,
                colorKey: colorKey,
                systemKey: systemKey,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String name,
                required String kind,
                required String iconKey,
                required String colorKey,
                Value<String?> systemKey = const Value.absent(),
                Value<int?> archivedAt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CategoriesCompanion.insert(
                id: id,
                userId: userId,
                name: name,
                kind: kind,
                iconKey: iconKey,
                colorKey: colorKey,
                systemKey: systemKey,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Categories, Category>(table),
                  BaseReferences<_$AppDatabase, Categories, Category>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $CategoriesProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Categories,
      Category,
      $CategoriesFilterComposer,
      $CategoriesOrderingComposer,
      $CategoriesAnnotationComposer,
      $CategoriesCreateCompanionBuilder,
      $CategoriesUpdateCompanionBuilder,
      (Category, BaseReferences<_$AppDatabase, Categories, Category>),
      Category,
      PrefetchHooks Function()
    >;
typedef $TransactionsCreateCompanionBuilder = TransactionsCompanion Function({
  required String id,
  required String userId,
  required String walletId,
  required String categoryId,
  required String kind,
  required int amount,
  required int occurredAt,
  required String occurredOn,
  Value<String> note,
  Value<bool> negativeBalanceConfirmed,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});
typedef $TransactionsUpdateCompanionBuilder = TransactionsCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> walletId,
  Value<String> categoryId,
  Value<String> kind,
  Value<int> amount,
  Value<int> occurredAt,
  Value<String> occurredOn,
  Value<String> note,
  Value<bool> negativeBalanceConfirmed,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});

class $TransactionsFilterComposer
    extends Composer<_$AppDatabase, Transactions> {
  $TransactionsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get walletId => $composableBuilder(
    column: $table.walletId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get occurredOn => $composableBuilder(
    column: $table.occurredOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get negativeBalanceConfirmed => $composableBuilder(
    column: $table.negativeBalanceConfirmed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );
}

class $TransactionsOrderingComposer
    extends Composer<_$AppDatabase, Transactions> {
  $TransactionsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get walletId => $composableBuilder(
    column: $table.walletId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get occurredOn => $composableBuilder(
    column: $table.occurredOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get negativeBalanceConfirmed => $composableBuilder(
    column: $table.negativeBalanceConfirmed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $TransactionsAnnotationComposer
    extends Composer<_$AppDatabase, Transactions> {
  $TransactionsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get walletId =>
      $composableBuilder(column: $table.walletId, builder: (column) => column);

  GeneratedColumn<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get occurredOn => $composableBuilder(
    column: $table.occurredOn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<bool> get negativeBalanceConfirmed => $composableBuilder(
    column: $table.negativeBalanceConfirmed,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);
}

class $TransactionsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Transactions,
          Transaction,
          $TransactionsFilterComposer,
          $TransactionsOrderingComposer,
          $TransactionsAnnotationComposer,
          $TransactionsCreateCompanionBuilder,
          $TransactionsUpdateCompanionBuilder,
          (
            Transaction,
            BaseReferences<_$AppDatabase, Transactions, Transaction>,
          ),
          Transaction,
          PrefetchHooks Function()
        > {
  $TransactionsTableManager(_$AppDatabase db, Transactions table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TransactionsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TransactionsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TransactionsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> walletId = const Value.absent(),
                Value<String> categoryId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> amount = const Value.absent(),
                Value<int> occurredAt = const Value.absent(),
                Value<String> occurredOn = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<bool> negativeBalanceConfirmed = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionsCompanion(
                id: id,
                userId: userId,
                walletId: walletId,
                categoryId: categoryId,
                kind: kind,
                amount: amount,
                occurredAt: occurredAt,
                occurredOn: occurredOn,
                note: note,
                negativeBalanceConfirmed: negativeBalanceConfirmed,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String walletId,
                required String categoryId,
                required String kind,
                required int amount,
                required int occurredAt,
                required String occurredOn,
                Value<String> note = const Value.absent(),
                Value<bool> negativeBalanceConfirmed = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionsCompanion.insert(
                id: id,
                userId: userId,
                walletId: walletId,
                categoryId: categoryId,
                kind: kind,
                amount: amount,
                occurredAt: occurredAt,
                occurredOn: occurredOn,
                note: note,
                negativeBalanceConfirmed: negativeBalanceConfirmed,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Transactions, Transaction>(table),
                  BaseReferences<_$AppDatabase, Transactions, Transaction>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $TransactionsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Transactions,
      Transaction,
      $TransactionsFilterComposer,
      $TransactionsOrderingComposer,
      $TransactionsAnnotationComposer,
      $TransactionsCreateCompanionBuilder,
      $TransactionsUpdateCompanionBuilder,
      (Transaction, BaseReferences<_$AppDatabase, Transactions, Transaction>),
      Transaction,
      PrefetchHooks Function()
    >;
typedef $TransfersCreateCompanionBuilder = TransfersCompanion Function({
  required String id,
  required String userId,
  required String sourceWalletId,
  required String destinationWalletId,
  required int amount,
  Value<int> feeAmount,
  Value<String?> feeCategoryId,
  required int occurredAt,
  required String occurredOn,
  Value<String> note,
  Value<bool> negativeBalanceConfirmed,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});
typedef $TransfersUpdateCompanionBuilder = TransfersCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> sourceWalletId,
  Value<String> destinationWalletId,
  Value<int> amount,
  Value<int> feeAmount,
  Value<String?> feeCategoryId,
  Value<int> occurredAt,
  Value<String> occurredOn,
  Value<String> note,
  Value<bool> negativeBalanceConfirmed,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});

class $TransfersFilterComposer extends Composer<_$AppDatabase, Transfers> {
  $TransfersFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceWalletId => $composableBuilder(
    column: $table.sourceWalletId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get destinationWalletId => $composableBuilder(
    column: $table.destinationWalletId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get feeAmount => $composableBuilder(
    column: $table.feeAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get feeCategoryId => $composableBuilder(
    column: $table.feeCategoryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get occurredOn => $composableBuilder(
    column: $table.occurredOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get negativeBalanceConfirmed => $composableBuilder(
    column: $table.negativeBalanceConfirmed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );
}

class $TransfersOrderingComposer extends Composer<_$AppDatabase, Transfers> {
  $TransfersOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceWalletId => $composableBuilder(
    column: $table.sourceWalletId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get destinationWalletId => $composableBuilder(
    column: $table.destinationWalletId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amount => $composableBuilder(
    column: $table.amount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get feeAmount => $composableBuilder(
    column: $table.feeAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get feeCategoryId => $composableBuilder(
    column: $table.feeCategoryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get occurredOn => $composableBuilder(
    column: $table.occurredOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get negativeBalanceConfirmed => $composableBuilder(
    column: $table.negativeBalanceConfirmed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $TransfersAnnotationComposer extends Composer<_$AppDatabase, Transfers> {
  $TransfersAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get sourceWalletId => $composableBuilder(
    column: $table.sourceWalletId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get destinationWalletId => $composableBuilder(
    column: $table.destinationWalletId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<int> get feeAmount =>
      $composableBuilder(column: $table.feeAmount, builder: (column) => column);

  GeneratedColumn<String> get feeCategoryId => $composableBuilder(
    column: $table.feeCategoryId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get occurredOn => $composableBuilder(
    column: $table.occurredOn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<bool> get negativeBalanceConfirmed => $composableBuilder(
    column: $table.negativeBalanceConfirmed,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);
}

class $TransfersTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Transfers,
          Transfer,
          $TransfersFilterComposer,
          $TransfersOrderingComposer,
          $TransfersAnnotationComposer,
          $TransfersCreateCompanionBuilder,
          $TransfersUpdateCompanionBuilder,
          (Transfer, BaseReferences<_$AppDatabase, Transfers, Transfer>),
          Transfer,
          PrefetchHooks Function()
        > {
  $TransfersTableManager(_$AppDatabase db, Transfers table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TransfersFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TransfersOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TransfersAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> sourceWalletId = const Value.absent(),
                Value<String> destinationWalletId = const Value.absent(),
                Value<int> amount = const Value.absent(),
                Value<int> feeAmount = const Value.absent(),
                Value<String?> feeCategoryId = const Value.absent(),
                Value<int> occurredAt = const Value.absent(),
                Value<String> occurredOn = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<bool> negativeBalanceConfirmed = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransfersCompanion(
                id: id,
                userId: userId,
                sourceWalletId: sourceWalletId,
                destinationWalletId: destinationWalletId,
                amount: amount,
                feeAmount: feeAmount,
                feeCategoryId: feeCategoryId,
                occurredAt: occurredAt,
                occurredOn: occurredOn,
                note: note,
                negativeBalanceConfirmed: negativeBalanceConfirmed,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String sourceWalletId,
                required String destinationWalletId,
                required int amount,
                Value<int> feeAmount = const Value.absent(),
                Value<String?> feeCategoryId = const Value.absent(),
                required int occurredAt,
                required String occurredOn,
                Value<String> note = const Value.absent(),
                Value<bool> negativeBalanceConfirmed = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransfersCompanion.insert(
                id: id,
                userId: userId,
                sourceWalletId: sourceWalletId,
                destinationWalletId: destinationWalletId,
                amount: amount,
                feeAmount: feeAmount,
                feeCategoryId: feeCategoryId,
                occurredAt: occurredAt,
                occurredOn: occurredOn,
                note: note,
                negativeBalanceConfirmed: negativeBalanceConfirmed,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Transfers, Transfer>(table),
                  BaseReferences<_$AppDatabase, Transfers, Transfer>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $TransfersProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Transfers,
      Transfer,
      $TransfersFilterComposer,
      $TransfersOrderingComposer,
      $TransfersAnnotationComposer,
      $TransfersCreateCompanionBuilder,
      $TransfersUpdateCompanionBuilder,
      (Transfer, BaseReferences<_$AppDatabase, Transfers, Transfer>),
      Transfer,
      PrefetchHooks Function()
    >;
typedef $EntitySyncStateCreateCompanionBuilder =
    EntitySyncStateCompanion Function({
      required String userId,
      required String entityType,
      required String entityId,
      required int localRevision,
      Value<int> acknowledgedLocalRevision,
      Value<int> serverVersion,
      Value<String?> remotePayload,
      Value<int?> remoteDeletedAt,
      Value<bool> dirty,
      Value<int> rowid,
    });
typedef $EntitySyncStateUpdateCompanionBuilder =
    EntitySyncStateCompanion Function({
      Value<String> userId,
      Value<String> entityType,
      Value<String> entityId,
      Value<int> localRevision,
      Value<int> acknowledgedLocalRevision,
      Value<int> serverVersion,
      Value<String?> remotePayload,
      Value<int?> remoteDeletedAt,
      Value<bool> dirty,
      Value<int> rowid,
    });

class $EntitySyncStateFilterComposer
    extends Composer<_$AppDatabase, EntitySyncState> {
  $EntitySyncStateFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get acknowledgedLocalRevision => $composableBuilder(
    column: $table.acknowledgedLocalRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remotePayload => $composableBuilder(
    column: $table.remotePayload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get remoteDeletedAt => $composableBuilder(
    column: $table.remoteDeletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get dirty => $composableBuilder(
    column: $table.dirty,
    builder: (column) => ColumnFilters(column),
  );
}

class $EntitySyncStateOrderingComposer
    extends Composer<_$AppDatabase, EntitySyncState> {
  $EntitySyncStateOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get acknowledgedLocalRevision => $composableBuilder(
    column: $table.acknowledgedLocalRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remotePayload => $composableBuilder(
    column: $table.remotePayload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get remoteDeletedAt => $composableBuilder(
    column: $table.remoteDeletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get dirty => $composableBuilder(
    column: $table.dirty,
    builder: (column) => ColumnOrderings(column),
  );
}

class $EntitySyncStateAnnotationComposer
    extends Composer<_$AppDatabase, EntitySyncState> {
  $EntitySyncStateAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => column,
  );

  GeneratedColumn<int> get acknowledgedLocalRevision => $composableBuilder(
    column: $table.acknowledgedLocalRevision,
    builder: (column) => column,
  );

  GeneratedColumn<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get remotePayload => $composableBuilder(
    column: $table.remotePayload,
    builder: (column) => column,
  );

  GeneratedColumn<int> get remoteDeletedAt => $composableBuilder(
    column: $table.remoteDeletedAt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get dirty =>
      $composableBuilder(column: $table.dirty, builder: (column) => column);
}

class $EntitySyncStateTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          EntitySyncState,
          EntitySyncStateData,
          $EntitySyncStateFilterComposer,
          $EntitySyncStateOrderingComposer,
          $EntitySyncStateAnnotationComposer,
          $EntitySyncStateCreateCompanionBuilder,
          $EntitySyncStateUpdateCompanionBuilder,
          (
            EntitySyncStateData,
            BaseReferences<_$AppDatabase, EntitySyncState, EntitySyncStateData>,
          ),
          EntitySyncStateData,
          PrefetchHooks Function()
        > {
  $EntitySyncStateTableManager(_$AppDatabase db, EntitySyncState table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $EntitySyncStateFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $EntitySyncStateOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $EntitySyncStateAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> userId = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<int> localRevision = const Value.absent(),
                Value<int> acknowledgedLocalRevision = const Value.absent(),
                Value<int> serverVersion = const Value.absent(),
                Value<String?> remotePayload = const Value.absent(),
                Value<int?> remoteDeletedAt = const Value.absent(),
                Value<bool> dirty = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntitySyncStateCompanion(
                userId: userId,
                entityType: entityType,
                entityId: entityId,
                localRevision: localRevision,
                acknowledgedLocalRevision: acknowledgedLocalRevision,
                serverVersion: serverVersion,
                remotePayload: remotePayload,
                remoteDeletedAt: remoteDeletedAt,
                dirty: dirty,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String userId,
                required String entityType,
                required String entityId,
                required int localRevision,
                Value<int> acknowledgedLocalRevision = const Value.absent(),
                Value<int> serverVersion = const Value.absent(),
                Value<String?> remotePayload = const Value.absent(),
                Value<int?> remoteDeletedAt = const Value.absent(),
                Value<bool> dirty = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntitySyncStateCompanion.insert(
                userId: userId,
                entityType: entityType,
                entityId: entityId,
                localRevision: localRevision,
                acknowledgedLocalRevision: acknowledgedLocalRevision,
                serverVersion: serverVersion,
                remotePayload: remotePayload,
                remoteDeletedAt: remoteDeletedAt,
                dirty: dirty,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<EntitySyncState, EntitySyncStateData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    EntitySyncState,
                    EntitySyncStateData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $EntitySyncStateProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      EntitySyncState,
      EntitySyncStateData,
      $EntitySyncStateFilterComposer,
      $EntitySyncStateOrderingComposer,
      $EntitySyncStateAnnotationComposer,
      $EntitySyncStateCreateCompanionBuilder,
      $EntitySyncStateUpdateCompanionBuilder,
      (
        EntitySyncStateData,
        BaseReferences<_$AppDatabase, EntitySyncState, EntitySyncStateData>,
      ),
      EntitySyncStateData,
      PrefetchHooks Function()
    >;
typedef $SyncOutboxCreateCompanionBuilder = SyncOutboxCompanion Function({
  required String operationId,
  required String userId,
  required String entityType,
  required String entityId,
  required String action,
  required int localRevision,
  Value<String?> predecessorOperationId,
  Value<int?> baseVersion,
  required String payload,
  Value<String?> payloadHash,
  Value<int?> sealedAt,
  required String status,
  Value<int> attemptCount,
  Value<int?> nextAttemptAt,
  Value<int?> leaseUntil,
  Value<String?> lastErrorCode,
  required int createdAt,
  Value<int?> acknowledgedAt,
  Value<int> rowid,
});
typedef $SyncOutboxUpdateCompanionBuilder = SyncOutboxCompanion Function({
  Value<String> operationId,
  Value<String> userId,
  Value<String> entityType,
  Value<String> entityId,
  Value<String> action,
  Value<int> localRevision,
  Value<String?> predecessorOperationId,
  Value<int?> baseVersion,
  Value<String> payload,
  Value<String?> payloadHash,
  Value<int?> sealedAt,
  Value<String> status,
  Value<int> attemptCount,
  Value<int?> nextAttemptAt,
  Value<int?> leaseUntil,
  Value<String?> lastErrorCode,
  Value<int> createdAt,
  Value<int?> acknowledgedAt,
  Value<int> rowid,
});

class $SyncOutboxFilterComposer extends Composer<_$AppDatabase, SyncOutbox> {
  $SyncOutboxFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get predecessorOperationId => $composableBuilder(
    column: $table.predecessorOperationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sealedAt => $composableBuilder(
    column: $table.sealedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get leaseUntil => $composableBuilder(
    column: $table.leaseUntil,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get acknowledgedAt => $composableBuilder(
    column: $table.acknowledgedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $SyncOutboxOrderingComposer extends Composer<_$AppDatabase, SyncOutbox> {
  $SyncOutboxOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get action => $composableBuilder(
    column: $table.action,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get predecessorOperationId => $composableBuilder(
    column: $table.predecessorOperationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sealedAt => $composableBuilder(
    column: $table.sealedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get leaseUntil => $composableBuilder(
    column: $table.leaseUntil,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get acknowledgedAt => $composableBuilder(
    column: $table.acknowledgedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $SyncOutboxAnnotationComposer
    extends Composer<_$AppDatabase, SyncOutbox> {
  $SyncOutboxAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => column);

  GeneratedColumn<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => column,
  );

  GeneratedColumn<String> get predecessorOperationId => $composableBuilder(
    column: $table.predecessorOperationId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sealedAt =>
      $composableBuilder(column: $table.sealedAt, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get leaseUntil => $composableBuilder(
    column: $table.leaseUntil,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get acknowledgedAt => $composableBuilder(
    column: $table.acknowledgedAt,
    builder: (column) => column,
  );
}

class $SyncOutboxTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          SyncOutbox,
          SyncOutboxData,
          $SyncOutboxFilterComposer,
          $SyncOutboxOrderingComposer,
          $SyncOutboxAnnotationComposer,
          $SyncOutboxCreateCompanionBuilder,
          $SyncOutboxUpdateCompanionBuilder,
          (
            SyncOutboxData,
            BaseReferences<_$AppDatabase, SyncOutbox, SyncOutboxData>,
          ),
          SyncOutboxData,
          PrefetchHooks Function()
        > {
  $SyncOutboxTableManager(_$AppDatabase db, SyncOutbox table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SyncOutboxFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SyncOutboxOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SyncOutboxAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> operationId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<String> action = const Value.absent(),
                Value<int> localRevision = const Value.absent(),
                Value<String?> predecessorOperationId = const Value.absent(),
                Value<int?> baseVersion = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<String?> payloadHash = const Value.absent(),
                Value<int?> sealedAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> attemptCount = const Value.absent(),
                Value<int?> nextAttemptAt = const Value.absent(),
                Value<int?> leaseUntil = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int?> acknowledgedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncOutboxCompanion(
                operationId: operationId,
                userId: userId,
                entityType: entityType,
                entityId: entityId,
                action: action,
                localRevision: localRevision,
                predecessorOperationId: predecessorOperationId,
                baseVersion: baseVersion,
                payload: payload,
                payloadHash: payloadHash,
                sealedAt: sealedAt,
                status: status,
                attemptCount: attemptCount,
                nextAttemptAt: nextAttemptAt,
                leaseUntil: leaseUntil,
                lastErrorCode: lastErrorCode,
                createdAt: createdAt,
                acknowledgedAt: acknowledgedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String operationId,
                required String userId,
                required String entityType,
                required String entityId,
                required String action,
                required int localRevision,
                Value<String?> predecessorOperationId = const Value.absent(),
                Value<int?> baseVersion = const Value.absent(),
                required String payload,
                Value<String?> payloadHash = const Value.absent(),
                Value<int?> sealedAt = const Value.absent(),
                required String status,
                Value<int> attemptCount = const Value.absent(),
                Value<int?> nextAttemptAt = const Value.absent(),
                Value<int?> leaseUntil = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                required int createdAt,
                Value<int?> acknowledgedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncOutboxCompanion.insert(
                operationId: operationId,
                userId: userId,
                entityType: entityType,
                entityId: entityId,
                action: action,
                localRevision: localRevision,
                predecessorOperationId: predecessorOperationId,
                baseVersion: baseVersion,
                payload: payload,
                payloadHash: payloadHash,
                sealedAt: sealedAt,
                status: status,
                attemptCount: attemptCount,
                nextAttemptAt: nextAttemptAt,
                leaseUntil: leaseUntil,
                lastErrorCode: lastErrorCode,
                createdAt: createdAt,
                acknowledgedAt: acknowledgedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<SyncOutbox, SyncOutboxData>(table),
                  BaseReferences<_$AppDatabase, SyncOutbox, SyncOutboxData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $SyncOutboxProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      SyncOutbox,
      SyncOutboxData,
      $SyncOutboxFilterComposer,
      $SyncOutboxOrderingComposer,
      $SyncOutboxAnnotationComposer,
      $SyncOutboxCreateCompanionBuilder,
      $SyncOutboxUpdateCompanionBuilder,
      (
        SyncOutboxData,
        BaseReferences<_$AppDatabase, SyncOutbox, SyncOutboxData>,
      ),
      SyncOutboxData,
      PrefetchHooks Function()
    >;
typedef $OutboxDependenciesCreateCompanionBuilder =
    OutboxDependenciesCompanion Function({
      required String userId,
      required String operationId,
      required String dependsOnOperationId,
      Value<int> rowid,
    });
typedef $OutboxDependenciesUpdateCompanionBuilder =
    OutboxDependenciesCompanion Function({
      Value<String> userId,
      Value<String> operationId,
      Value<String> dependsOnOperationId,
      Value<int> rowid,
    });

class $OutboxDependenciesFilterComposer
    extends Composer<_$AppDatabase, OutboxDependencies> {
  $OutboxDependenciesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dependsOnOperationId => $composableBuilder(
    column: $table.dependsOnOperationId,
    builder: (column) => ColumnFilters(column),
  );
}

class $OutboxDependenciesOrderingComposer
    extends Composer<_$AppDatabase, OutboxDependencies> {
  $OutboxDependenciesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dependsOnOperationId => $composableBuilder(
    column: $table.dependsOnOperationId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $OutboxDependenciesAnnotationComposer
    extends Composer<_$AppDatabase, OutboxDependencies> {
  $OutboxDependenciesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dependsOnOperationId => $composableBuilder(
    column: $table.dependsOnOperationId,
    builder: (column) => column,
  );
}

class $OutboxDependenciesTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          OutboxDependencies,
          OutboxDependency,
          $OutboxDependenciesFilterComposer,
          $OutboxDependenciesOrderingComposer,
          $OutboxDependenciesAnnotationComposer,
          $OutboxDependenciesCreateCompanionBuilder,
          $OutboxDependenciesUpdateCompanionBuilder,
          (
            OutboxDependency,
            BaseReferences<_$AppDatabase, OutboxDependencies, OutboxDependency>,
          ),
          OutboxDependency,
          PrefetchHooks Function()
        > {
  $OutboxDependenciesTableManager(_$AppDatabase db, OutboxDependencies table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $OutboxDependenciesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $OutboxDependenciesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $OutboxDependenciesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> userId = const Value.absent(),
                Value<String> operationId = const Value.absent(),
                Value<String> dependsOnOperationId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OutboxDependenciesCompanion(
                userId: userId,
                operationId: operationId,
                dependsOnOperationId: dependsOnOperationId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String userId,
                required String operationId,
                required String dependsOnOperationId,
                Value<int> rowid = const Value.absent(),
              }) => OutboxDependenciesCompanion.insert(
                userId: userId,
                operationId: operationId,
                dependsOnOperationId: dependsOnOperationId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<OutboxDependencies, OutboxDependency>(table),
                  BaseReferences<
                    _$AppDatabase,
                    OutboxDependencies,
                    OutboxDependency
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $OutboxDependenciesProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      OutboxDependencies,
      OutboxDependency,
      $OutboxDependenciesFilterComposer,
      $OutboxDependenciesOrderingComposer,
      $OutboxDependenciesAnnotationComposer,
      $OutboxDependenciesCreateCompanionBuilder,
      $OutboxDependenciesUpdateCompanionBuilder,
      (
        OutboxDependency,
        BaseReferences<_$AppDatabase, OutboxDependencies, OutboxDependency>,
      ),
      OutboxDependency,
      PrefetchHooks Function()
    >;
typedef $SyncCheckpointsCreateCompanionBuilder =
    SyncCheckpointsCompanion Function({
      required String userId,
      Value<String> stream,
      Value<int> cursor,
      Value<int?> bootstrapHighWater,
      Value<bool> initialized,
      Value<int?> lastPullAt,
      Value<int?> lastPushAt,
      required int createdAt,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $SyncCheckpointsUpdateCompanionBuilder =
    SyncCheckpointsCompanion Function({
      Value<String> userId,
      Value<String> stream,
      Value<int> cursor,
      Value<int?> bootstrapHighWater,
      Value<bool> initialized,
      Value<int?> lastPullAt,
      Value<int?> lastPushAt,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $SyncCheckpointsFilterComposer
    extends Composer<_$AppDatabase, SyncCheckpoints> {
  $SyncCheckpointsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stream => $composableBuilder(
    column: $table.stream,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get bootstrapHighWater => $composableBuilder(
    column: $table.bootstrapHighWater,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get initialized => $composableBuilder(
    column: $table.initialized,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastPullAt => $composableBuilder(
    column: $table.lastPullAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastPushAt => $composableBuilder(
    column: $table.lastPushAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $SyncCheckpointsOrderingComposer
    extends Composer<_$AppDatabase, SyncCheckpoints> {
  $SyncCheckpointsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stream => $composableBuilder(
    column: $table.stream,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get bootstrapHighWater => $composableBuilder(
    column: $table.bootstrapHighWater,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get initialized => $composableBuilder(
    column: $table.initialized,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastPullAt => $composableBuilder(
    column: $table.lastPullAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastPushAt => $composableBuilder(
    column: $table.lastPushAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $SyncCheckpointsAnnotationComposer
    extends Composer<_$AppDatabase, SyncCheckpoints> {
  $SyncCheckpointsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get stream =>
      $composableBuilder(column: $table.stream, builder: (column) => column);

  GeneratedColumn<int> get cursor =>
      $composableBuilder(column: $table.cursor, builder: (column) => column);

  GeneratedColumn<int> get bootstrapHighWater => $composableBuilder(
    column: $table.bootstrapHighWater,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get initialized => $composableBuilder(
    column: $table.initialized,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastPullAt => $composableBuilder(
    column: $table.lastPullAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastPushAt => $composableBuilder(
    column: $table.lastPushAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $SyncCheckpointsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          SyncCheckpoints,
          SyncCheckpoint,
          $SyncCheckpointsFilterComposer,
          $SyncCheckpointsOrderingComposer,
          $SyncCheckpointsAnnotationComposer,
          $SyncCheckpointsCreateCompanionBuilder,
          $SyncCheckpointsUpdateCompanionBuilder,
          (
            SyncCheckpoint,
            BaseReferences<_$AppDatabase, SyncCheckpoints, SyncCheckpoint>,
          ),
          SyncCheckpoint,
          PrefetchHooks Function()
        > {
  $SyncCheckpointsTableManager(_$AppDatabase db, SyncCheckpoints table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SyncCheckpointsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SyncCheckpointsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SyncCheckpointsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> userId = const Value.absent(),
                Value<String> stream = const Value.absent(),
                Value<int> cursor = const Value.absent(),
                Value<int?> bootstrapHighWater = const Value.absent(),
                Value<bool> initialized = const Value.absent(),
                Value<int?> lastPullAt = const Value.absent(),
                Value<int?> lastPushAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncCheckpointsCompanion(
                userId: userId,
                stream: stream,
                cursor: cursor,
                bootstrapHighWater: bootstrapHighWater,
                initialized: initialized,
                lastPullAt: lastPullAt,
                lastPushAt: lastPushAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String userId,
                Value<String> stream = const Value.absent(),
                Value<int> cursor = const Value.absent(),
                Value<int?> bootstrapHighWater = const Value.absent(),
                Value<bool> initialized = const Value.absent(),
                Value<int?> lastPullAt = const Value.absent(),
                Value<int?> lastPushAt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => SyncCheckpointsCompanion.insert(
                userId: userId,
                stream: stream,
                cursor: cursor,
                bootstrapHighWater: bootstrapHighWater,
                initialized: initialized,
                lastPullAt: lastPullAt,
                lastPushAt: lastPushAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<SyncCheckpoints, SyncCheckpoint>(table),
                  BaseReferences<
                    _$AppDatabase,
                    SyncCheckpoints,
                    SyncCheckpoint
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $SyncCheckpointsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      SyncCheckpoints,
      SyncCheckpoint,
      $SyncCheckpointsFilterComposer,
      $SyncCheckpointsOrderingComposer,
      $SyncCheckpointsAnnotationComposer,
      $SyncCheckpointsCreateCompanionBuilder,
      $SyncCheckpointsUpdateCompanionBuilder,
      (
        SyncCheckpoint,
        BaseReferences<_$AppDatabase, SyncCheckpoints, SyncCheckpoint>,
      ),
      SyncCheckpoint,
      PrefetchHooks Function()
    >;
typedef $SyncConflictsCreateCompanionBuilder = SyncConflictsCompanion Function({
  required String id,
  required String userId,
  required String operationId,
  required String entityType,
  required String entityId,
  required String reason,
  required int baseVersion,
  required int serverVersion,
  required int localRevision,
  required String localPayload,
  Value<String?> serverPayload,
  required String status,
  Value<String?> resolution,
  Value<String?> resolutionOperationId,
  required int createdAt,
  required int updatedAt,
  Value<int?> resolvedAt,
  Value<int> rowid,
});
typedef $SyncConflictsUpdateCompanionBuilder = SyncConflictsCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> operationId,
  Value<String> entityType,
  Value<String> entityId,
  Value<String> reason,
  Value<int> baseVersion,
  Value<int> serverVersion,
  Value<int> localRevision,
  Value<String> localPayload,
  Value<String?> serverPayload,
  Value<String> status,
  Value<String?> resolution,
  Value<String?> resolutionOperationId,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> resolvedAt,
  Value<int> rowid,
});

class $SyncConflictsFilterComposer
    extends Composer<_$AppDatabase, SyncConflicts> {
  $SyncConflictsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localPayload => $composableBuilder(
    column: $table.localPayload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serverPayload => $composableBuilder(
    column: $table.serverPayload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resolution => $composableBuilder(
    column: $table.resolution,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resolutionOperationId => $composableBuilder(
    column: $table.resolutionOperationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $SyncConflictsOrderingComposer
    extends Composer<_$AppDatabase, SyncConflicts> {
  $SyncConflictsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localPayload => $composableBuilder(
    column: $table.localPayload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serverPayload => $composableBuilder(
    column: $table.serverPayload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resolution => $composableBuilder(
    column: $table.resolution,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resolutionOperationId => $composableBuilder(
    column: $table.resolutionOperationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $SyncConflictsAnnotationComposer
    extends Composer<_$AppDatabase, SyncConflicts> {
  $SyncConflictsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get localRevision => $composableBuilder(
    column: $table.localRevision,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localPayload => $composableBuilder(
    column: $table.localPayload,
    builder: (column) => column,
  );

  GeneratedColumn<String> get serverPayload => $composableBuilder(
    column: $table.serverPayload,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get resolution => $composableBuilder(
    column: $table.resolution,
    builder: (column) => column,
  );

  GeneratedColumn<String> get resolutionOperationId => $composableBuilder(
    column: $table.resolutionOperationId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get resolvedAt => $composableBuilder(
    column: $table.resolvedAt,
    builder: (column) => column,
  );
}

class $SyncConflictsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          SyncConflicts,
          SyncConflict,
          $SyncConflictsFilterComposer,
          $SyncConflictsOrderingComposer,
          $SyncConflictsAnnotationComposer,
          $SyncConflictsCreateCompanionBuilder,
          $SyncConflictsUpdateCompanionBuilder,
          (
            SyncConflict,
            BaseReferences<_$AppDatabase, SyncConflicts, SyncConflict>,
          ),
          SyncConflict,
          PrefetchHooks Function()
        > {
  $SyncConflictsTableManager(_$AppDatabase db, SyncConflicts table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SyncConflictsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SyncConflictsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SyncConflictsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> operationId = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<String> reason = const Value.absent(),
                Value<int> baseVersion = const Value.absent(),
                Value<int> serverVersion = const Value.absent(),
                Value<int> localRevision = const Value.absent(),
                Value<String> localPayload = const Value.absent(),
                Value<String?> serverPayload = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> resolution = const Value.absent(),
                Value<String?> resolutionOperationId = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> resolvedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncConflictsCompanion(
                id: id,
                userId: userId,
                operationId: operationId,
                entityType: entityType,
                entityId: entityId,
                reason: reason,
                baseVersion: baseVersion,
                serverVersion: serverVersion,
                localRevision: localRevision,
                localPayload: localPayload,
                serverPayload: serverPayload,
                status: status,
                resolution: resolution,
                resolutionOperationId: resolutionOperationId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                resolvedAt: resolvedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String operationId,
                required String entityType,
                required String entityId,
                required String reason,
                required int baseVersion,
                required int serverVersion,
                required int localRevision,
                required String localPayload,
                Value<String?> serverPayload = const Value.absent(),
                required String status,
                Value<String?> resolution = const Value.absent(),
                Value<String?> resolutionOperationId = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> resolvedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncConflictsCompanion.insert(
                id: id,
                userId: userId,
                operationId: operationId,
                entityType: entityType,
                entityId: entityId,
                reason: reason,
                baseVersion: baseVersion,
                serverVersion: serverVersion,
                localRevision: localRevision,
                localPayload: localPayload,
                serverPayload: serverPayload,
                status: status,
                resolution: resolution,
                resolutionOperationId: resolutionOperationId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                resolvedAt: resolvedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<SyncConflicts, SyncConflict>(table),
                  BaseReferences<_$AppDatabase, SyncConflicts, SyncConflict>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $SyncConflictsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      SyncConflicts,
      SyncConflict,
      $SyncConflictsFilterComposer,
      $SyncConflictsOrderingComposer,
      $SyncConflictsAnnotationComposer,
      $SyncConflictsCreateCompanionBuilder,
      $SyncConflictsUpdateCompanionBuilder,
      (
        SyncConflict,
        BaseReferences<_$AppDatabase, SyncConflicts, SyncConflict>,
      ),
      SyncConflict,
      PrefetchHooks Function()
    >;
typedef $ProfilesCreateCompanionBuilder = ProfilesCompanion Function({
  required String id,
  required String userId,
  required String displayName,
  Value<String> currency,
  Value<String> accountingTimezone,
  Value<String> appearance,
  Value<int?> onboardingCompletedAt,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});
typedef $ProfilesUpdateCompanionBuilder = ProfilesCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> displayName,
  Value<String> currency,
  Value<String> accountingTimezone,
  Value<String> appearance,
  Value<int?> onboardingCompletedAt,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});

class $ProfilesFilterComposer extends Composer<_$AppDatabase, Profiles> {
  $ProfilesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountingTimezone => $composableBuilder(
    column: $table.accountingTimezone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get appearance => $composableBuilder(
    column: $table.appearance,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get onboardingCompletedAt => $composableBuilder(
    column: $table.onboardingCompletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );
}

class $ProfilesOrderingComposer extends Composer<_$AppDatabase, Profiles> {
  $ProfilesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currency => $composableBuilder(
    column: $table.currency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountingTimezone => $composableBuilder(
    column: $table.accountingTimezone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get appearance => $composableBuilder(
    column: $table.appearance,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get onboardingCompletedAt => $composableBuilder(
    column: $table.onboardingCompletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $ProfilesAnnotationComposer extends Composer<_$AppDatabase, Profiles> {
  $ProfilesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currency =>
      $composableBuilder(column: $table.currency, builder: (column) => column);

  GeneratedColumn<String> get accountingTimezone => $composableBuilder(
    column: $table.accountingTimezone,
    builder: (column) => column,
  );

  GeneratedColumn<String> get appearance => $composableBuilder(
    column: $table.appearance,
    builder: (column) => column,
  );

  GeneratedColumn<int> get onboardingCompletedAt => $composableBuilder(
    column: $table.onboardingCompletedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);
}

class $ProfilesTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Profiles,
          Profile,
          $ProfilesFilterComposer,
          $ProfilesOrderingComposer,
          $ProfilesAnnotationComposer,
          $ProfilesCreateCompanionBuilder,
          $ProfilesUpdateCompanionBuilder,
          (Profile, BaseReferences<_$AppDatabase, Profiles, Profile>),
          Profile,
          PrefetchHooks Function()
        > {
  $ProfilesTableManager(_$AppDatabase db, Profiles table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $ProfilesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $ProfilesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $ProfilesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String> currency = const Value.absent(),
                Value<String> accountingTimezone = const Value.absent(),
                Value<String> appearance = const Value.absent(),
                Value<int?> onboardingCompletedAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProfilesCompanion(
                id: id,
                userId: userId,
                displayName: displayName,
                currency: currency,
                accountingTimezone: accountingTimezone,
                appearance: appearance,
                onboardingCompletedAt: onboardingCompletedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String displayName,
                Value<String> currency = const Value.absent(),
                Value<String> accountingTimezone = const Value.absent(),
                Value<String> appearance = const Value.absent(),
                Value<int?> onboardingCompletedAt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProfilesCompanion.insert(
                id: id,
                userId: userId,
                displayName: displayName,
                currency: currency,
                accountingTimezone: accountingTimezone,
                appearance: appearance,
                onboardingCompletedAt: onboardingCompletedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Profiles, Profile>(table),
                  BaseReferences<_$AppDatabase, Profiles, Profile>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $ProfilesProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Profiles,
      Profile,
      $ProfilesFilterComposer,
      $ProfilesOrderingComposer,
      $ProfilesAnnotationComposer,
      $ProfilesCreateCompanionBuilder,
      $ProfilesUpdateCompanionBuilder,
      (Profile, BaseReferences<_$AppDatabase, Profiles, Profile>),
      Profile,
      PrefetchHooks Function()
    >;
typedef $BudgetsCreateCompanionBuilder = BudgetsCompanion Function({
  required String id,
  required String userId,
  required String categoryId,
  required String periodStart,
  required int limitAmount,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});
typedef $BudgetsUpdateCompanionBuilder = BudgetsCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> categoryId,
  Value<String> periodStart,
  Value<int> limitAmount,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> version,
  Value<int> rowid,
});

class $BudgetsFilterComposer extends Composer<_$AppDatabase, Budgets> {
  $BudgetsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get periodStart => $composableBuilder(
    column: $table.periodStart,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get limitAmount => $composableBuilder(
    column: $table.limitAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );
}

class $BudgetsOrderingComposer extends Composer<_$AppDatabase, Budgets> {
  $BudgetsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get periodStart => $composableBuilder(
    column: $table.periodStart,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get limitAmount => $composableBuilder(
    column: $table.limitAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $BudgetsAnnotationComposer extends Composer<_$AppDatabase, Budgets> {
  $BudgetsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get periodStart => $composableBuilder(
    column: $table.periodStart,
    builder: (column) => column,
  );

  GeneratedColumn<int> get limitAmount => $composableBuilder(
    column: $table.limitAmount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);
}

class $BudgetsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Budgets,
          Budget,
          $BudgetsFilterComposer,
          $BudgetsOrderingComposer,
          $BudgetsAnnotationComposer,
          $BudgetsCreateCompanionBuilder,
          $BudgetsUpdateCompanionBuilder,
          (Budget, BaseReferences<_$AppDatabase, Budgets, Budget>),
          Budget,
          PrefetchHooks Function()
        > {
  $BudgetsTableManager(_$AppDatabase db, Budgets table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $BudgetsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $BudgetsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $BudgetsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> categoryId = const Value.absent(),
                Value<String> periodStart = const Value.absent(),
                Value<int> limitAmount = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BudgetsCompanion(
                id: id,
                userId: userId,
                categoryId: categoryId,
                periodStart: periodStart,
                limitAmount: limitAmount,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String categoryId,
                required String periodStart,
                required int limitAmount,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BudgetsCompanion.insert(
                id: id,
                userId: userId,
                categoryId: categoryId,
                periodStart: periodStart,
                limitAmount: limitAmount,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Budgets, Budget>(table),
                  BaseReferences<_$AppDatabase, Budgets, Budget>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $BudgetsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Budgets,
      Budget,
      $BudgetsFilterComposer,
      $BudgetsOrderingComposer,
      $BudgetsAnnotationComposer,
      $BudgetsCreateCompanionBuilder,
      $BudgetsUpdateCompanionBuilder,
      (Budget, BaseReferences<_$AppDatabase, Budgets, Budget>),
      Budget,
      PrefetchHooks Function()
    >;
typedef $SafeToSpendConfigsCreateCompanionBuilder =
    SafeToSpendConfigsCompanion Function({
      required String id,
      required String userId,
      required String selectionMode,
      Value<int> plannedObligations,
      Value<int> emergencyReserve,
      required String nextIncomeOn,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<int> version,
      Value<int> rowid,
    });
typedef $SafeToSpendConfigsUpdateCompanionBuilder =
    SafeToSpendConfigsCompanion Function({
      Value<String> id,
      Value<String> userId,
      Value<String> selectionMode,
      Value<int> plannedObligations,
      Value<int> emergencyReserve,
      Value<String> nextIncomeOn,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<int> version,
      Value<int> rowid,
    });

class $SafeToSpendConfigsFilterComposer
    extends Composer<_$AppDatabase, SafeToSpendConfigs> {
  $SafeToSpendConfigsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get selectionMode => $composableBuilder(
    column: $table.selectionMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get plannedObligations => $composableBuilder(
    column: $table.plannedObligations,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get emergencyReserve => $composableBuilder(
    column: $table.emergencyReserve,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nextIncomeOn => $composableBuilder(
    column: $table.nextIncomeOn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );
}

class $SafeToSpendConfigsOrderingComposer
    extends Composer<_$AppDatabase, SafeToSpendConfigs> {
  $SafeToSpendConfigsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get selectionMode => $composableBuilder(
    column: $table.selectionMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get plannedObligations => $composableBuilder(
    column: $table.plannedObligations,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get emergencyReserve => $composableBuilder(
    column: $table.emergencyReserve,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nextIncomeOn => $composableBuilder(
    column: $table.nextIncomeOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );
}

class $SafeToSpendConfigsAnnotationComposer
    extends Composer<_$AppDatabase, SafeToSpendConfigs> {
  $SafeToSpendConfigsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get selectionMode => $composableBuilder(
    column: $table.selectionMode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get plannedObligations => $composableBuilder(
    column: $table.plannedObligations,
    builder: (column) => column,
  );

  GeneratedColumn<int> get emergencyReserve => $composableBuilder(
    column: $table.emergencyReserve,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nextIncomeOn => $composableBuilder(
    column: $table.nextIncomeOn,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);
}

class $SafeToSpendConfigsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          SafeToSpendConfigs,
          SafeToSpendConfig,
          $SafeToSpendConfigsFilterComposer,
          $SafeToSpendConfigsOrderingComposer,
          $SafeToSpendConfigsAnnotationComposer,
          $SafeToSpendConfigsCreateCompanionBuilder,
          $SafeToSpendConfigsUpdateCompanionBuilder,
          (
            SafeToSpendConfig,
            BaseReferences<
              _$AppDatabase,
              SafeToSpendConfigs,
              SafeToSpendConfig
            >,
          ),
          SafeToSpendConfig,
          PrefetchHooks Function()
        > {
  $SafeToSpendConfigsTableManager(_$AppDatabase db, SafeToSpendConfigs table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SafeToSpendConfigsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SafeToSpendConfigsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SafeToSpendConfigsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> selectionMode = const Value.absent(),
                Value<int> plannedObligations = const Value.absent(),
                Value<int> emergencyReserve = const Value.absent(),
                Value<String> nextIncomeOn = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SafeToSpendConfigsCompanion(
                id: id,
                userId: userId,
                selectionMode: selectionMode,
                plannedObligations: plannedObligations,
                emergencyReserve: emergencyReserve,
                nextIncomeOn: nextIncomeOn,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String selectionMode,
                Value<int> plannedObligations = const Value.absent(),
                Value<int> emergencyReserve = const Value.absent(),
                required String nextIncomeOn,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SafeToSpendConfigsCompanion.insert(
                id: id,
                userId: userId,
                selectionMode: selectionMode,
                plannedObligations: plannedObligations,
                emergencyReserve: emergencyReserve,
                nextIncomeOn: nextIncomeOn,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                version: version,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<SafeToSpendConfigs, SafeToSpendConfig>(table),
                  BaseReferences<
                    _$AppDatabase,
                    SafeToSpendConfigs,
                    SafeToSpendConfig
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $SafeToSpendConfigsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      SafeToSpendConfigs,
      SafeToSpendConfig,
      $SafeToSpendConfigsFilterComposer,
      $SafeToSpendConfigsOrderingComposer,
      $SafeToSpendConfigsAnnotationComposer,
      $SafeToSpendConfigsCreateCompanionBuilder,
      $SafeToSpendConfigsUpdateCompanionBuilder,
      (
        SafeToSpendConfig,
        BaseReferences<_$AppDatabase, SafeToSpendConfigs, SafeToSpendConfig>,
      ),
      SafeToSpendConfig,
      PrefetchHooks Function()
    >;
typedef $SafeToSpendWalletsCreateCompanionBuilder =
    SafeToSpendWalletsCompanion Function({
      required String userId,
      required String configId,
      required String walletId,
      Value<int> rowid,
    });
typedef $SafeToSpendWalletsUpdateCompanionBuilder =
    SafeToSpendWalletsCompanion Function({
      Value<String> userId,
      Value<String> configId,
      Value<String> walletId,
      Value<int> rowid,
    });

class $SafeToSpendWalletsFilterComposer
    extends Composer<_$AppDatabase, SafeToSpendWallets> {
  $SafeToSpendWalletsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get configId => $composableBuilder(
    column: $table.configId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get walletId => $composableBuilder(
    column: $table.walletId,
    builder: (column) => ColumnFilters(column),
  );
}

class $SafeToSpendWalletsOrderingComposer
    extends Composer<_$AppDatabase, SafeToSpendWallets> {
  $SafeToSpendWalletsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get configId => $composableBuilder(
    column: $table.configId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get walletId => $composableBuilder(
    column: $table.walletId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $SafeToSpendWalletsAnnotationComposer
    extends Composer<_$AppDatabase, SafeToSpendWallets> {
  $SafeToSpendWalletsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get configId =>
      $composableBuilder(column: $table.configId, builder: (column) => column);

  GeneratedColumn<String> get walletId =>
      $composableBuilder(column: $table.walletId, builder: (column) => column);
}

class $SafeToSpendWalletsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          SafeToSpendWallets,
          SafeToSpendWallet,
          $SafeToSpendWalletsFilterComposer,
          $SafeToSpendWalletsOrderingComposer,
          $SafeToSpendWalletsAnnotationComposer,
          $SafeToSpendWalletsCreateCompanionBuilder,
          $SafeToSpendWalletsUpdateCompanionBuilder,
          (
            SafeToSpendWallet,
            BaseReferences<
              _$AppDatabase,
              SafeToSpendWallets,
              SafeToSpendWallet
            >,
          ),
          SafeToSpendWallet,
          PrefetchHooks Function()
        > {
  $SafeToSpendWalletsTableManager(_$AppDatabase db, SafeToSpendWallets table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SafeToSpendWalletsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SafeToSpendWalletsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SafeToSpendWalletsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> userId = const Value.absent(),
                Value<String> configId = const Value.absent(),
                Value<String> walletId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SafeToSpendWalletsCompanion(
                userId: userId,
                configId: configId,
                walletId: walletId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String userId,
                required String configId,
                required String walletId,
                Value<int> rowid = const Value.absent(),
              }) => SafeToSpendWalletsCompanion.insert(
                userId: userId,
                configId: configId,
                walletId: walletId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<SafeToSpendWallets, SafeToSpendWallet>(table),
                  BaseReferences<
                    _$AppDatabase,
                    SafeToSpendWallets,
                    SafeToSpendWallet
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $SafeToSpendWalletsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      SafeToSpendWallets,
      SafeToSpendWallet,
      $SafeToSpendWalletsFilterComposer,
      $SafeToSpendWalletsOrderingComposer,
      $SafeToSpendWalletsAnnotationComposer,
      $SafeToSpendWalletsCreateCompanionBuilder,
      $SafeToSpendWalletsUpdateCompanionBuilder,
      (
        SafeToSpendWallet,
        BaseReferences<_$AppDatabase, SafeToSpendWallets, SafeToSpendWallet>,
      ),
      SafeToSpendWallet,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $WalletsTableManager get wallets => $WalletsTableManager(_db, _db.wallets);
  $CategoriesTableManager get categories =>
      $CategoriesTableManager(_db, _db.categories);
  $TransactionsTableManager get transactions =>
      $TransactionsTableManager(_db, _db.transactions);
  $TransfersTableManager get transfers =>
      $TransfersTableManager(_db, _db.transfers);
  $EntitySyncStateTableManager get entitySyncState =>
      $EntitySyncStateTableManager(_db, _db.entitySyncState);
  $SyncOutboxTableManager get syncOutbox =>
      $SyncOutboxTableManager(_db, _db.syncOutbox);
  $OutboxDependenciesTableManager get outboxDependencies =>
      $OutboxDependenciesTableManager(_db, _db.outboxDependencies);
  $SyncCheckpointsTableManager get syncCheckpoints =>
      $SyncCheckpointsTableManager(_db, _db.syncCheckpoints);
  $SyncConflictsTableManager get syncConflicts =>
      $SyncConflictsTableManager(_db, _db.syncConflicts);
  $ProfilesTableManager get profiles =>
      $ProfilesTableManager(_db, _db.profiles);
  $BudgetsTableManager get budgets => $BudgetsTableManager(_db, _db.budgets);
  $SafeToSpendConfigsTableManager get safeToSpendConfigs =>
      $SafeToSpendConfigsTableManager(_db, _db.safeToSpendConfigs);
  $SafeToSpendWalletsTableManager get safeToSpendWallets =>
      $SafeToSpendWalletsTableManager(_db, _db.safeToSpendWallets);
}
