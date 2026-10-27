// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ControlUnitsTable extends ControlUnits
    with TableInfo<$ControlUnitsTable, ControlUnit> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ControlUnitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _cuIdMeta = const VerificationMeta('cuId');
  @override
  late final GeneratedColumn<String> cuId = GeneratedColumn<String>(
    'cu_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cuSlNumMeta = const VerificationMeta(
    'cuSlNum',
  );
  @override
  late final GeneratedColumn<String> cuSlNum = GeneratedColumn<String>(
    'cu_sl_num',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _cuIpMeta = const VerificationMeta('cuIp');
  @override
  late final GeneratedColumn<String> cuIp = GeneratedColumn<String>(
    'cu_ip',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _cuPortMeta = const VerificationMeta('cuPort');
  @override
  late final GeneratedColumn<int> cuPort = GeneratedColumn<int>(
    'cu_port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _totalCandidatesMeta = const VerificationMeta(
    'totalCandidates',
  );
  @override
  late final GeneratedColumn<int> totalCandidates = GeneratedColumn<int>(
    'total_candidates',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _totalVotesMeta = const VerificationMeta(
    'totalVotes',
  );
  @override
  late final GeneratedColumn<int> totalVotes = GeneratedColumn<int>(
    'total_votes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isConnectedMeta = const VerificationMeta(
    'isConnected',
  );
  @override
  late final GeneratedColumn<int> isConnected = GeneratedColumn<int>(
    'is_connected',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastSeenTimestampMeta = const VerificationMeta(
    'lastSeenTimestamp',
  );
  @override
  late final GeneratedColumn<int> lastSeenTimestamp = GeneratedColumn<int>(
    'last_seen_timestamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    cuId,
    cuSlNum,
    cuIp,
    cuPort,
    totalCandidates,
    totalVotes,
    isConnected,
    lastSeenTimestamp,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'control_units';
  @override
  VerificationContext validateIntegrity(
    Insertable<ControlUnit> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('cu_id')) {
      context.handle(
        _cuIdMeta,
        cuId.isAcceptableOrUnknown(data['cu_id']!, _cuIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cuIdMeta);
    }
    if (data.containsKey('cu_sl_num')) {
      context.handle(
        _cuSlNumMeta,
        cuSlNum.isAcceptableOrUnknown(data['cu_sl_num']!, _cuSlNumMeta),
      );
    }
    if (data.containsKey('cu_ip')) {
      context.handle(
        _cuIpMeta,
        cuIp.isAcceptableOrUnknown(data['cu_ip']!, _cuIpMeta),
      );
    }
    if (data.containsKey('cu_port')) {
      context.handle(
        _cuPortMeta,
        cuPort.isAcceptableOrUnknown(data['cu_port']!, _cuPortMeta),
      );
    }
    if (data.containsKey('total_candidates')) {
      context.handle(
        _totalCandidatesMeta,
        totalCandidates.isAcceptableOrUnknown(
          data['total_candidates']!,
          _totalCandidatesMeta,
        ),
      );
    }
    if (data.containsKey('total_votes')) {
      context.handle(
        _totalVotesMeta,
        totalVotes.isAcceptableOrUnknown(data['total_votes']!, _totalVotesMeta),
      );
    }
    if (data.containsKey('is_connected')) {
      context.handle(
        _isConnectedMeta,
        isConnected.isAcceptableOrUnknown(
          data['is_connected']!,
          _isConnectedMeta,
        ),
      );
    }
    if (data.containsKey('last_seen_timestamp')) {
      context.handle(
        _lastSeenTimestampMeta,
        lastSeenTimestamp.isAcceptableOrUnknown(
          data['last_seen_timestamp']!,
          _lastSeenTimestampMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {cuId},
  ];
  @override
  ControlUnit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ControlUnit(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      cuId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cu_id'],
      )!,
      cuSlNum: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cu_sl_num'],
      )!,
      cuIp: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cu_ip'],
      )!,
      cuPort: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cu_port'],
      )!,
      totalCandidates: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_candidates'],
      )!,
      totalVotes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_votes'],
      )!,
      isConnected: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_connected'],
      )!,
      lastSeenTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_seen_timestamp'],
      )!,
    );
  }

  @override
  $ControlUnitsTable createAlias(String alias) {
    return $ControlUnitsTable(attachedDatabase, alias);
  }
}

class ControlUnit extends DataClass implements Insertable<ControlUnit> {
  final int id;

  /// CU label used for UI grouping (e.g. 'CU1'). Keyed to AppConfig.cuIds.
  final String cuId;

  /// Physical CU serial number from the SLNUM field in each POLLRESULT block.
  /// Used as the true unique device identifier for audit and deduplication.
  final String cuSlNum;
  final String cuIp;
  final int cuPort;
  final int totalCandidates;
  final int totalVotes;

  /// 1 = connected, 0 = disconnected.
  final int isConnected;
  final int lastSeenTimestamp;
  const ControlUnit({
    required this.id,
    required this.cuId,
    required this.cuSlNum,
    required this.cuIp,
    required this.cuPort,
    required this.totalCandidates,
    required this.totalVotes,
    required this.isConnected,
    required this.lastSeenTimestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['cu_id'] = Variable<String>(cuId);
    map['cu_sl_num'] = Variable<String>(cuSlNum);
    map['cu_ip'] = Variable<String>(cuIp);
    map['cu_port'] = Variable<int>(cuPort);
    map['total_candidates'] = Variable<int>(totalCandidates);
    map['total_votes'] = Variable<int>(totalVotes);
    map['is_connected'] = Variable<int>(isConnected);
    map['last_seen_timestamp'] = Variable<int>(lastSeenTimestamp);
    return map;
  }

  ControlUnitsCompanion toCompanion(bool nullToAbsent) {
    return ControlUnitsCompanion(
      id: Value(id),
      cuId: Value(cuId),
      cuSlNum: Value(cuSlNum),
      cuIp: Value(cuIp),
      cuPort: Value(cuPort),
      totalCandidates: Value(totalCandidates),
      totalVotes: Value(totalVotes),
      isConnected: Value(isConnected),
      lastSeenTimestamp: Value(lastSeenTimestamp),
    );
  }

  factory ControlUnit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ControlUnit(
      id: serializer.fromJson<int>(json['id']),
      cuId: serializer.fromJson<String>(json['cuId']),
      cuSlNum: serializer.fromJson<String>(json['cuSlNum']),
      cuIp: serializer.fromJson<String>(json['cuIp']),
      cuPort: serializer.fromJson<int>(json['cuPort']),
      totalCandidates: serializer.fromJson<int>(json['totalCandidates']),
      totalVotes: serializer.fromJson<int>(json['totalVotes']),
      isConnected: serializer.fromJson<int>(json['isConnected']),
      lastSeenTimestamp: serializer.fromJson<int>(json['lastSeenTimestamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'cuId': serializer.toJson<String>(cuId),
      'cuSlNum': serializer.toJson<String>(cuSlNum),
      'cuIp': serializer.toJson<String>(cuIp),
      'cuPort': serializer.toJson<int>(cuPort),
      'totalCandidates': serializer.toJson<int>(totalCandidates),
      'totalVotes': serializer.toJson<int>(totalVotes),
      'isConnected': serializer.toJson<int>(isConnected),
      'lastSeenTimestamp': serializer.toJson<int>(lastSeenTimestamp),
    };
  }

  ControlUnit copyWith({
    int? id,
    String? cuId,
    String? cuSlNum,
    String? cuIp,
    int? cuPort,
    int? totalCandidates,
    int? totalVotes,
    int? isConnected,
    int? lastSeenTimestamp,
  }) => ControlUnit(
    id: id ?? this.id,
    cuId: cuId ?? this.cuId,
    cuSlNum: cuSlNum ?? this.cuSlNum,
    cuIp: cuIp ?? this.cuIp,
    cuPort: cuPort ?? this.cuPort,
    totalCandidates: totalCandidates ?? this.totalCandidates,
    totalVotes: totalVotes ?? this.totalVotes,
    isConnected: isConnected ?? this.isConnected,
    lastSeenTimestamp: lastSeenTimestamp ?? this.lastSeenTimestamp,
  );
  ControlUnit copyWithCompanion(ControlUnitsCompanion data) {
    return ControlUnit(
      id: data.id.present ? data.id.value : this.id,
      cuId: data.cuId.present ? data.cuId.value : this.cuId,
      cuSlNum: data.cuSlNum.present ? data.cuSlNum.value : this.cuSlNum,
      cuIp: data.cuIp.present ? data.cuIp.value : this.cuIp,
      cuPort: data.cuPort.present ? data.cuPort.value : this.cuPort,
      totalCandidates: data.totalCandidates.present
          ? data.totalCandidates.value
          : this.totalCandidates,
      totalVotes: data.totalVotes.present
          ? data.totalVotes.value
          : this.totalVotes,
      isConnected: data.isConnected.present
          ? data.isConnected.value
          : this.isConnected,
      lastSeenTimestamp: data.lastSeenTimestamp.present
          ? data.lastSeenTimestamp.value
          : this.lastSeenTimestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ControlUnit(')
          ..write('id: $id, ')
          ..write('cuId: $cuId, ')
          ..write('cuSlNum: $cuSlNum, ')
          ..write('cuIp: $cuIp, ')
          ..write('cuPort: $cuPort, ')
          ..write('totalCandidates: $totalCandidates, ')
          ..write('totalVotes: $totalVotes, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastSeenTimestamp: $lastSeenTimestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    cuId,
    cuSlNum,
    cuIp,
    cuPort,
    totalCandidates,
    totalVotes,
    isConnected,
    lastSeenTimestamp,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ControlUnit &&
          other.id == this.id &&
          other.cuId == this.cuId &&
          other.cuSlNum == this.cuSlNum &&
          other.cuIp == this.cuIp &&
          other.cuPort == this.cuPort &&
          other.totalCandidates == this.totalCandidates &&
          other.totalVotes == this.totalVotes &&
          other.isConnected == this.isConnected &&
          other.lastSeenTimestamp == this.lastSeenTimestamp);
}

class ControlUnitsCompanion extends UpdateCompanion<ControlUnit> {
  final Value<int> id;
  final Value<String> cuId;
  final Value<String> cuSlNum;
  final Value<String> cuIp;
  final Value<int> cuPort;
  final Value<int> totalCandidates;
  final Value<int> totalVotes;
  final Value<int> isConnected;
  final Value<int> lastSeenTimestamp;
  const ControlUnitsCompanion({
    this.id = const Value.absent(),
    this.cuId = const Value.absent(),
    this.cuSlNum = const Value.absent(),
    this.cuIp = const Value.absent(),
    this.cuPort = const Value.absent(),
    this.totalCandidates = const Value.absent(),
    this.totalVotes = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastSeenTimestamp = const Value.absent(),
  });
  ControlUnitsCompanion.insert({
    this.id = const Value.absent(),
    required String cuId,
    this.cuSlNum = const Value.absent(),
    this.cuIp = const Value.absent(),
    this.cuPort = const Value.absent(),
    this.totalCandidates = const Value.absent(),
    this.totalVotes = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastSeenTimestamp = const Value.absent(),
  }) : cuId = Value(cuId);
  static Insertable<ControlUnit> custom({
    Expression<int>? id,
    Expression<String>? cuId,
    Expression<String>? cuSlNum,
    Expression<String>? cuIp,
    Expression<int>? cuPort,
    Expression<int>? totalCandidates,
    Expression<int>? totalVotes,
    Expression<int>? isConnected,
    Expression<int>? lastSeenTimestamp,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (cuId != null) 'cu_id': cuId,
      if (cuSlNum != null) 'cu_sl_num': cuSlNum,
      if (cuIp != null) 'cu_ip': cuIp,
      if (cuPort != null) 'cu_port': cuPort,
      if (totalCandidates != null) 'total_candidates': totalCandidates,
      if (totalVotes != null) 'total_votes': totalVotes,
      if (isConnected != null) 'is_connected': isConnected,
      if (lastSeenTimestamp != null) 'last_seen_timestamp': lastSeenTimestamp,
    });
  }

  ControlUnitsCompanion copyWith({
    Value<int>? id,
    Value<String>? cuId,
    Value<String>? cuSlNum,
    Value<String>? cuIp,
    Value<int>? cuPort,
    Value<int>? totalCandidates,
    Value<int>? totalVotes,
    Value<int>? isConnected,
    Value<int>? lastSeenTimestamp,
  }) {
    return ControlUnitsCompanion(
      id: id ?? this.id,
      cuId: cuId ?? this.cuId,
      cuSlNum: cuSlNum ?? this.cuSlNum,
      cuIp: cuIp ?? this.cuIp,
      cuPort: cuPort ?? this.cuPort,
      totalCandidates: totalCandidates ?? this.totalCandidates,
      totalVotes: totalVotes ?? this.totalVotes,
      isConnected: isConnected ?? this.isConnected,
      lastSeenTimestamp: lastSeenTimestamp ?? this.lastSeenTimestamp,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (cuId.present) {
      map['cu_id'] = Variable<String>(cuId.value);
    }
    if (cuSlNum.present) {
      map['cu_sl_num'] = Variable<String>(cuSlNum.value);
    }
    if (cuIp.present) {
      map['cu_ip'] = Variable<String>(cuIp.value);
    }
    if (cuPort.present) {
      map['cu_port'] = Variable<int>(cuPort.value);
    }
    if (totalCandidates.present) {
      map['total_candidates'] = Variable<int>(totalCandidates.value);
    }
    if (totalVotes.present) {
      map['total_votes'] = Variable<int>(totalVotes.value);
    }
    if (isConnected.present) {
      map['is_connected'] = Variable<int>(isConnected.value);
    }
    if (lastSeenTimestamp.present) {
      map['last_seen_timestamp'] = Variable<int>(lastSeenTimestamp.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ControlUnitsCompanion(')
          ..write('id: $id, ')
          ..write('cuId: $cuId, ')
          ..write('cuSlNum: $cuSlNum, ')
          ..write('cuIp: $cuIp, ')
          ..write('cuPort: $cuPort, ')
          ..write('totalCandidates: $totalCandidates, ')
          ..write('totalVotes: $totalVotes, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastSeenTimestamp: $lastSeenTimestamp')
          ..write(')'))
        .toString();
  }
}

class $CuCandidateCountsTable extends CuCandidateCounts
    with TableInfo<$CuCandidateCountsTable, CuCandidateCount> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CuCandidateCountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _cuIdMeta = const VerificationMeta('cuId');
  @override
  late final GeneratedColumn<String> cuId = GeneratedColumn<String>(
    'cu_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _candidateNameMeta = const VerificationMeta(
    'candidateName',
  );
  @override
  late final GeneratedColumn<String> candidateName = GeneratedColumn<String>(
    'candidate_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _voteCountMeta = const VerificationMeta(
    'voteCount',
  );
  @override
  late final GeneratedColumn<int> voteCount = GeneratedColumn<int>(
    'vote_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedTimestampMeta = const VerificationMeta(
    'updatedTimestamp',
  );
  @override
  late final GeneratedColumn<int> updatedTimestamp = GeneratedColumn<int>(
    'updated_timestamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    cuId,
    candidateName,
    voteCount,
    updatedTimestamp,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cu_candidate_counts';
  @override
  VerificationContext validateIntegrity(
    Insertable<CuCandidateCount> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('cu_id')) {
      context.handle(
        _cuIdMeta,
        cuId.isAcceptableOrUnknown(data['cu_id']!, _cuIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cuIdMeta);
    }
    if (data.containsKey('candidate_name')) {
      context.handle(
        _candidateNameMeta,
        candidateName.isAcceptableOrUnknown(
          data['candidate_name']!,
          _candidateNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_candidateNameMeta);
    }
    if (data.containsKey('vote_count')) {
      context.handle(
        _voteCountMeta,
        voteCount.isAcceptableOrUnknown(data['vote_count']!, _voteCountMeta),
      );
    }
    if (data.containsKey('updated_timestamp')) {
      context.handle(
        _updatedTimestampMeta,
        updatedTimestamp.isAcceptableOrUnknown(
          data['updated_timestamp']!,
          _updatedTimestampMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {cuId, candidateName},
  ];
  @override
  CuCandidateCount map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CuCandidateCount(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      cuId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cu_id'],
      )!,
      candidateName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}candidate_name'],
      )!,
      voteCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}vote_count'],
      )!,
      updatedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_timestamp'],
      )!,
    );
  }

  @override
  $CuCandidateCountsTable createAlias(String alias) {
    return $CuCandidateCountsTable(attachedDatabase, alias);
  }
}

class CuCandidateCount extends DataClass
    implements Insertable<CuCandidateCount> {
  final int id;
  final String cuId;
  final String candidateName;
  final int voteCount;
  final int updatedTimestamp;
  const CuCandidateCount({
    required this.id,
    required this.cuId,
    required this.candidateName,
    required this.voteCount,
    required this.updatedTimestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['cu_id'] = Variable<String>(cuId);
    map['candidate_name'] = Variable<String>(candidateName);
    map['vote_count'] = Variable<int>(voteCount);
    map['updated_timestamp'] = Variable<int>(updatedTimestamp);
    return map;
  }

  CuCandidateCountsCompanion toCompanion(bool nullToAbsent) {
    return CuCandidateCountsCompanion(
      id: Value(id),
      cuId: Value(cuId),
      candidateName: Value(candidateName),
      voteCount: Value(voteCount),
      updatedTimestamp: Value(updatedTimestamp),
    );
  }

  factory CuCandidateCount.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CuCandidateCount(
      id: serializer.fromJson<int>(json['id']),
      cuId: serializer.fromJson<String>(json['cuId']),
      candidateName: serializer.fromJson<String>(json['candidateName']),
      voteCount: serializer.fromJson<int>(json['voteCount']),
      updatedTimestamp: serializer.fromJson<int>(json['updatedTimestamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'cuId': serializer.toJson<String>(cuId),
      'candidateName': serializer.toJson<String>(candidateName),
      'voteCount': serializer.toJson<int>(voteCount),
      'updatedTimestamp': serializer.toJson<int>(updatedTimestamp),
    };
  }

  CuCandidateCount copyWith({
    int? id,
    String? cuId,
    String? candidateName,
    int? voteCount,
    int? updatedTimestamp,
  }) => CuCandidateCount(
    id: id ?? this.id,
    cuId: cuId ?? this.cuId,
    candidateName: candidateName ?? this.candidateName,
    voteCount: voteCount ?? this.voteCount,
    updatedTimestamp: updatedTimestamp ?? this.updatedTimestamp,
  );
  CuCandidateCount copyWithCompanion(CuCandidateCountsCompanion data) {
    return CuCandidateCount(
      id: data.id.present ? data.id.value : this.id,
      cuId: data.cuId.present ? data.cuId.value : this.cuId,
      candidateName: data.candidateName.present
          ? data.candidateName.value
          : this.candidateName,
      voteCount: data.voteCount.present ? data.voteCount.value : this.voteCount,
      updatedTimestamp: data.updatedTimestamp.present
          ? data.updatedTimestamp.value
          : this.updatedTimestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CuCandidateCount(')
          ..write('id: $id, ')
          ..write('cuId: $cuId, ')
          ..write('candidateName: $candidateName, ')
          ..write('voteCount: $voteCount, ')
          ..write('updatedTimestamp: $updatedTimestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, cuId, candidateName, voteCount, updatedTimestamp);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CuCandidateCount &&
          other.id == this.id &&
          other.cuId == this.cuId &&
          other.candidateName == this.candidateName &&
          other.voteCount == this.voteCount &&
          other.updatedTimestamp == this.updatedTimestamp);
}

class CuCandidateCountsCompanion extends UpdateCompanion<CuCandidateCount> {
  final Value<int> id;
  final Value<String> cuId;
  final Value<String> candidateName;
  final Value<int> voteCount;
  final Value<int> updatedTimestamp;
  const CuCandidateCountsCompanion({
    this.id = const Value.absent(),
    this.cuId = const Value.absent(),
    this.candidateName = const Value.absent(),
    this.voteCount = const Value.absent(),
    this.updatedTimestamp = const Value.absent(),
  });
  CuCandidateCountsCompanion.insert({
    this.id = const Value.absent(),
    required String cuId,
    required String candidateName,
    this.voteCount = const Value.absent(),
    this.updatedTimestamp = const Value.absent(),
  }) : cuId = Value(cuId),
       candidateName = Value(candidateName);
  static Insertable<CuCandidateCount> custom({
    Expression<int>? id,
    Expression<String>? cuId,
    Expression<String>? candidateName,
    Expression<int>? voteCount,
    Expression<int>? updatedTimestamp,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (cuId != null) 'cu_id': cuId,
      if (candidateName != null) 'candidate_name': candidateName,
      if (voteCount != null) 'vote_count': voteCount,
      if (updatedTimestamp != null) 'updated_timestamp': updatedTimestamp,
    });
  }

  CuCandidateCountsCompanion copyWith({
    Value<int>? id,
    Value<String>? cuId,
    Value<String>? candidateName,
    Value<int>? voteCount,
    Value<int>? updatedTimestamp,
  }) {
    return CuCandidateCountsCompanion(
      id: id ?? this.id,
      cuId: cuId ?? this.cuId,
      candidateName: candidateName ?? this.candidateName,
      voteCount: voteCount ?? this.voteCount,
      updatedTimestamp: updatedTimestamp ?? this.updatedTimestamp,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (cuId.present) {
      map['cu_id'] = Variable<String>(cuId.value);
    }
    if (candidateName.present) {
      map['candidate_name'] = Variable<String>(candidateName.value);
    }
    if (voteCount.present) {
      map['vote_count'] = Variable<int>(voteCount.value);
    }
    if (updatedTimestamp.present) {
      map['updated_timestamp'] = Variable<int>(updatedTimestamp.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CuCandidateCountsCompanion(')
          ..write('id: $id, ')
          ..write('cuId: $cuId, ')
          ..write('candidateName: $candidateName, ')
          ..write('voteCount: $voteCount, ')
          ..write('updatedTimestamp: $updatedTimestamp')
          ..write(')'))
        .toString();
  }
}

class $CandidateTotalsTable extends CandidateTotals
    with TableInfo<$CandidateTotalsTable, CandidateTotal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CandidateTotalsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _candidateNameMeta = const VerificationMeta(
    'candidateName',
  );
  @override
  late final GeneratedColumn<String> candidateName = GeneratedColumn<String>(
    'candidate_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalVotesMeta = const VerificationMeta(
    'totalVotes',
  );
  @override
  late final GeneratedColumn<int> totalVotes = GeneratedColumn<int>(
    'total_votes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedTimestampMeta = const VerificationMeta(
    'updatedTimestamp',
  );
  @override
  late final GeneratedColumn<int> updatedTimestamp = GeneratedColumn<int>(
    'updated_timestamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    candidateName,
    totalVotes,
    updatedTimestamp,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'candidate_totals';
  @override
  VerificationContext validateIntegrity(
    Insertable<CandidateTotal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('candidate_name')) {
      context.handle(
        _candidateNameMeta,
        candidateName.isAcceptableOrUnknown(
          data['candidate_name']!,
          _candidateNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_candidateNameMeta);
    }
    if (data.containsKey('total_votes')) {
      context.handle(
        _totalVotesMeta,
        totalVotes.isAcceptableOrUnknown(data['total_votes']!, _totalVotesMeta),
      );
    }
    if (data.containsKey('updated_timestamp')) {
      context.handle(
        _updatedTimestampMeta,
        updatedTimestamp.isAcceptableOrUnknown(
          data['updated_timestamp']!,
          _updatedTimestampMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {candidateName};
  @override
  CandidateTotal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CandidateTotal(
      candidateName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}candidate_name'],
      )!,
      totalVotes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_votes'],
      )!,
      updatedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_timestamp'],
      )!,
    );
  }

  @override
  $CandidateTotalsTable createAlias(String alias) {
    return $CandidateTotalsTable(attachedDatabase, alias);
  }
}

class CandidateTotal extends DataClass implements Insertable<CandidateTotal> {
  final String candidateName;
  final int totalVotes;
  final int updatedTimestamp;
  const CandidateTotal({
    required this.candidateName,
    required this.totalVotes,
    required this.updatedTimestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['candidate_name'] = Variable<String>(candidateName);
    map['total_votes'] = Variable<int>(totalVotes);
    map['updated_timestamp'] = Variable<int>(updatedTimestamp);
    return map;
  }

  CandidateTotalsCompanion toCompanion(bool nullToAbsent) {
    return CandidateTotalsCompanion(
      candidateName: Value(candidateName),
      totalVotes: Value(totalVotes),
      updatedTimestamp: Value(updatedTimestamp),
    );
  }

  factory CandidateTotal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CandidateTotal(
      candidateName: serializer.fromJson<String>(json['candidateName']),
      totalVotes: serializer.fromJson<int>(json['totalVotes']),
      updatedTimestamp: serializer.fromJson<int>(json['updatedTimestamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'candidateName': serializer.toJson<String>(candidateName),
      'totalVotes': serializer.toJson<int>(totalVotes),
      'updatedTimestamp': serializer.toJson<int>(updatedTimestamp),
    };
  }

  CandidateTotal copyWith({
    String? candidateName,
    int? totalVotes,
    int? updatedTimestamp,
  }) => CandidateTotal(
    candidateName: candidateName ?? this.candidateName,
    totalVotes: totalVotes ?? this.totalVotes,
    updatedTimestamp: updatedTimestamp ?? this.updatedTimestamp,
  );
  CandidateTotal copyWithCompanion(CandidateTotalsCompanion data) {
    return CandidateTotal(
      candidateName: data.candidateName.present
          ? data.candidateName.value
          : this.candidateName,
      totalVotes: data.totalVotes.present
          ? data.totalVotes.value
          : this.totalVotes,
      updatedTimestamp: data.updatedTimestamp.present
          ? data.updatedTimestamp.value
          : this.updatedTimestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CandidateTotal(')
          ..write('candidateName: $candidateName, ')
          ..write('totalVotes: $totalVotes, ')
          ..write('updatedTimestamp: $updatedTimestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(candidateName, totalVotes, updatedTimestamp);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CandidateTotal &&
          other.candidateName == this.candidateName &&
          other.totalVotes == this.totalVotes &&
          other.updatedTimestamp == this.updatedTimestamp);
}

class CandidateTotalsCompanion extends UpdateCompanion<CandidateTotal> {
  final Value<String> candidateName;
  final Value<int> totalVotes;
  final Value<int> updatedTimestamp;
  final Value<int> rowid;
  const CandidateTotalsCompanion({
    this.candidateName = const Value.absent(),
    this.totalVotes = const Value.absent(),
    this.updatedTimestamp = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CandidateTotalsCompanion.insert({
    required String candidateName,
    this.totalVotes = const Value.absent(),
    this.updatedTimestamp = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : candidateName = Value(candidateName);
  static Insertable<CandidateTotal> custom({
    Expression<String>? candidateName,
    Expression<int>? totalVotes,
    Expression<int>? updatedTimestamp,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (candidateName != null) 'candidate_name': candidateName,
      if (totalVotes != null) 'total_votes': totalVotes,
      if (updatedTimestamp != null) 'updated_timestamp': updatedTimestamp,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CandidateTotalsCompanion copyWith({
    Value<String>? candidateName,
    Value<int>? totalVotes,
    Value<int>? updatedTimestamp,
    Value<int>? rowid,
  }) {
    return CandidateTotalsCompanion(
      candidateName: candidateName ?? this.candidateName,
      totalVotes: totalVotes ?? this.totalVotes,
      updatedTimestamp: updatedTimestamp ?? this.updatedTimestamp,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (candidateName.present) {
      map['candidate_name'] = Variable<String>(candidateName.value);
    }
    if (totalVotes.present) {
      map['total_votes'] = Variable<int>(totalVotes.value);
    }
    if (updatedTimestamp.present) {
      map['updated_timestamp'] = Variable<int>(updatedTimestamp.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CandidateTotalsCompanion(')
          ..write('candidateName: $candidateName, ')
          ..write('totalVotes: $totalVotes, ')
          ..write('updatedTimestamp: $updatedTimestamp, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MessageLogTable extends MessageLog
    with TableInfo<$MessageLogTable, MessageLogData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessageLogTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cuIdMeta = const VerificationMeta('cuId');
  @override
  late final GeneratedColumn<String> cuId = GeneratedColumn<String>(
    'cu_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _messageTypeMeta = const VerificationMeta(
    'messageType',
  );
  @override
  late final GeneratedColumn<String> messageType = GeneratedColumn<String>(
    'message_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _receivedTimestampMeta = const VerificationMeta(
    'receivedTimestamp',
  );
  @override
  late final GeneratedColumn<int> receivedTimestamp = GeneratedColumn<int>(
    'received_timestamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _processedTimestampMeta =
      const VerificationMeta('processedTimestamp');
  @override
  late final GeneratedColumn<int> processedTimestamp = GeneratedColumn<int>(
    'processed_timestamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    messageId,
    cuId,
    messageType,
    payload,
    status,
    receivedTimestamp,
    processedTimestamp,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'message_log';
  @override
  VerificationContext validateIntegrity(
    Insertable<MessageLogData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('cu_id')) {
      context.handle(
        _cuIdMeta,
        cuId.isAcceptableOrUnknown(data['cu_id']!, _cuIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cuIdMeta);
    }
    if (data.containsKey('message_type')) {
      context.handle(
        _messageTypeMeta,
        messageType.isAcceptableOrUnknown(
          data['message_type']!,
          _messageTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_messageTypeMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('received_timestamp')) {
      context.handle(
        _receivedTimestampMeta,
        receivedTimestamp.isAcceptableOrUnknown(
          data['received_timestamp']!,
          _receivedTimestampMeta,
        ),
      );
    }
    if (data.containsKey('processed_timestamp')) {
      context.handle(
        _processedTimestampMeta,
        processedTimestamp.isAcceptableOrUnknown(
          data['processed_timestamp']!,
          _processedTimestampMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {messageId},
  ];
  @override
  MessageLogData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MessageLogData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      )!,
      cuId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cu_id'],
      )!,
      messageType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_type'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      receivedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}received_timestamp'],
      )!,
      processedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}processed_timestamp'],
      )!,
    );
  }

  @override
  $MessageLogTable createAlias(String alias) {
    return $MessageLogTable(attachedDatabase, alias);
  }
}

class MessageLogData extends DataClass implements Insertable<MessageLogData> {
  final int id;

  /// Unique dedup key: SLNUM|totalPolled|sorted-candidate-votes.
  final String messageId;
  final String cuId;
  final String messageType;

  /// JSON payload of the message for audit purposes.
  final String payload;
  final String status;
  final int receivedTimestamp;
  final int processedTimestamp;
  const MessageLogData({
    required this.id,
    required this.messageId,
    required this.cuId,
    required this.messageType,
    required this.payload,
    required this.status,
    required this.receivedTimestamp,
    required this.processedTimestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['message_id'] = Variable<String>(messageId);
    map['cu_id'] = Variable<String>(cuId);
    map['message_type'] = Variable<String>(messageType);
    map['payload'] = Variable<String>(payload);
    map['status'] = Variable<String>(status);
    map['received_timestamp'] = Variable<int>(receivedTimestamp);
    map['processed_timestamp'] = Variable<int>(processedTimestamp);
    return map;
  }

  MessageLogCompanion toCompanion(bool nullToAbsent) {
    return MessageLogCompanion(
      id: Value(id),
      messageId: Value(messageId),
      cuId: Value(cuId),
      messageType: Value(messageType),
      payload: Value(payload),
      status: Value(status),
      receivedTimestamp: Value(receivedTimestamp),
      processedTimestamp: Value(processedTimestamp),
    );
  }

  factory MessageLogData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MessageLogData(
      id: serializer.fromJson<int>(json['id']),
      messageId: serializer.fromJson<String>(json['messageId']),
      cuId: serializer.fromJson<String>(json['cuId']),
      messageType: serializer.fromJson<String>(json['messageType']),
      payload: serializer.fromJson<String>(json['payload']),
      status: serializer.fromJson<String>(json['status']),
      receivedTimestamp: serializer.fromJson<int>(json['receivedTimestamp']),
      processedTimestamp: serializer.fromJson<int>(json['processedTimestamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'messageId': serializer.toJson<String>(messageId),
      'cuId': serializer.toJson<String>(cuId),
      'messageType': serializer.toJson<String>(messageType),
      'payload': serializer.toJson<String>(payload),
      'status': serializer.toJson<String>(status),
      'receivedTimestamp': serializer.toJson<int>(receivedTimestamp),
      'processedTimestamp': serializer.toJson<int>(processedTimestamp),
    };
  }

  MessageLogData copyWith({
    int? id,
    String? messageId,
    String? cuId,
    String? messageType,
    String? payload,
    String? status,
    int? receivedTimestamp,
    int? processedTimestamp,
  }) => MessageLogData(
    id: id ?? this.id,
    messageId: messageId ?? this.messageId,
    cuId: cuId ?? this.cuId,
    messageType: messageType ?? this.messageType,
    payload: payload ?? this.payload,
    status: status ?? this.status,
    receivedTimestamp: receivedTimestamp ?? this.receivedTimestamp,
    processedTimestamp: processedTimestamp ?? this.processedTimestamp,
  );
  MessageLogData copyWithCompanion(MessageLogCompanion data) {
    return MessageLogData(
      id: data.id.present ? data.id.value : this.id,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      cuId: data.cuId.present ? data.cuId.value : this.cuId,
      messageType: data.messageType.present
          ? data.messageType.value
          : this.messageType,
      payload: data.payload.present ? data.payload.value : this.payload,
      status: data.status.present ? data.status.value : this.status,
      receivedTimestamp: data.receivedTimestamp.present
          ? data.receivedTimestamp.value
          : this.receivedTimestamp,
      processedTimestamp: data.processedTimestamp.present
          ? data.processedTimestamp.value
          : this.processedTimestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MessageLogData(')
          ..write('id: $id, ')
          ..write('messageId: $messageId, ')
          ..write('cuId: $cuId, ')
          ..write('messageType: $messageType, ')
          ..write('payload: $payload, ')
          ..write('status: $status, ')
          ..write('receivedTimestamp: $receivedTimestamp, ')
          ..write('processedTimestamp: $processedTimestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    messageId,
    cuId,
    messageType,
    payload,
    status,
    receivedTimestamp,
    processedTimestamp,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessageLogData &&
          other.id == this.id &&
          other.messageId == this.messageId &&
          other.cuId == this.cuId &&
          other.messageType == this.messageType &&
          other.payload == this.payload &&
          other.status == this.status &&
          other.receivedTimestamp == this.receivedTimestamp &&
          other.processedTimestamp == this.processedTimestamp);
}

class MessageLogCompanion extends UpdateCompanion<MessageLogData> {
  final Value<int> id;
  final Value<String> messageId;
  final Value<String> cuId;
  final Value<String> messageType;
  final Value<String> payload;
  final Value<String> status;
  final Value<int> receivedTimestamp;
  final Value<int> processedTimestamp;
  const MessageLogCompanion({
    this.id = const Value.absent(),
    this.messageId = const Value.absent(),
    this.cuId = const Value.absent(),
    this.messageType = const Value.absent(),
    this.payload = const Value.absent(),
    this.status = const Value.absent(),
    this.receivedTimestamp = const Value.absent(),
    this.processedTimestamp = const Value.absent(),
  });
  MessageLogCompanion.insert({
    this.id = const Value.absent(),
    required String messageId,
    required String cuId,
    required String messageType,
    required String payload,
    this.status = const Value.absent(),
    this.receivedTimestamp = const Value.absent(),
    this.processedTimestamp = const Value.absent(),
  }) : messageId = Value(messageId),
       cuId = Value(cuId),
       messageType = Value(messageType),
       payload = Value(payload);
  static Insertable<MessageLogData> custom({
    Expression<int>? id,
    Expression<String>? messageId,
    Expression<String>? cuId,
    Expression<String>? messageType,
    Expression<String>? payload,
    Expression<String>? status,
    Expression<int>? receivedTimestamp,
    Expression<int>? processedTimestamp,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (messageId != null) 'message_id': messageId,
      if (cuId != null) 'cu_id': cuId,
      if (messageType != null) 'message_type': messageType,
      if (payload != null) 'payload': payload,
      if (status != null) 'status': status,
      if (receivedTimestamp != null) 'received_timestamp': receivedTimestamp,
      if (processedTimestamp != null) 'processed_timestamp': processedTimestamp,
    });
  }

  MessageLogCompanion copyWith({
    Value<int>? id,
    Value<String>? messageId,
    Value<String>? cuId,
    Value<String>? messageType,
    Value<String>? payload,
    Value<String>? status,
    Value<int>? receivedTimestamp,
    Value<int>? processedTimestamp,
  }) {
    return MessageLogCompanion(
      id: id ?? this.id,
      messageId: messageId ?? this.messageId,
      cuId: cuId ?? this.cuId,
      messageType: messageType ?? this.messageType,
      payload: payload ?? this.payload,
      status: status ?? this.status,
      receivedTimestamp: receivedTimestamp ?? this.receivedTimestamp,
      processedTimestamp: processedTimestamp ?? this.processedTimestamp,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (cuId.present) {
      map['cu_id'] = Variable<String>(cuId.value);
    }
    if (messageType.present) {
      map['message_type'] = Variable<String>(messageType.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (receivedTimestamp.present) {
      map['received_timestamp'] = Variable<int>(receivedTimestamp.value);
    }
    if (processedTimestamp.present) {
      map['processed_timestamp'] = Variable<int>(processedTimestamp.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessageLogCompanion(')
          ..write('id: $id, ')
          ..write('messageId: $messageId, ')
          ..write('cuId: $cuId, ')
          ..write('messageType: $messageType, ')
          ..write('payload: $payload, ')
          ..write('status: $status, ')
          ..write('receivedTimestamp: $receivedTimestamp, ')
          ..write('processedTimestamp: $processedTimestamp')
          ..write(')'))
        .toString();
  }
}

class $AppStateTable extends AppState
    with TableInfo<$AppStateTable, AppStateData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppStateTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppStateData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {key},
  ];
  @override
  AppStateData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppStateData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AppStateTable createAlias(String alias) {
    return $AppStateTable(attachedDatabase, alias);
  }
}

class AppStateData extends DataClass implements Insertable<AppStateData> {
  final int id;
  final String key;
  final String value;
  const AppStateData({
    required this.id,
    required this.key,
    required this.value,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppStateCompanion toCompanion(bool nullToAbsent) {
    return AppStateCompanion(
      id: Value(id),
      key: Value(key),
      value: Value(value),
    );
  }

  factory AppStateData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppStateData(
      id: serializer.fromJson<int>(json['id']),
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  AppStateData copyWith({int? id, String? key, String? value}) => AppStateData(
    id: id ?? this.id,
    key: key ?? this.key,
    value: value ?? this.value,
  );
  AppStateData copyWithCompanion(AppStateCompanion data) {
    return AppStateData(
      id: data.id.present ? data.id.value : this.id,
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppStateData(')
          ..write('id: $id, ')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppStateData &&
          other.id == this.id &&
          other.key == this.key &&
          other.value == this.value);
}

class AppStateCompanion extends UpdateCompanion<AppStateData> {
  final Value<int> id;
  final Value<String> key;
  final Value<String> value;
  const AppStateCompanion({
    this.id = const Value.absent(),
    this.key = const Value.absent(),
    this.value = const Value.absent(),
  });
  AppStateCompanion.insert({
    this.id = const Value.absent(),
    required String key,
    required String value,
  }) : key = Value(key),
       value = Value(value);
  static Insertable<AppStateData> custom({
    Expression<int>? id,
    Expression<String>? key,
    Expression<String>? value,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (key != null) 'key': key,
      if (value != null) 'value': value,
    });
  }

  AppStateCompanion copyWith({
    Value<int>? id,
    Value<String>? key,
    Value<String>? value,
  }) {
    return AppStateCompanion(
      id: id ?? this.id,
      key: key ?? this.key,
      value: value ?? this.value,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppStateCompanion(')
          ..write('id: $id, ')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ControlUnitsTable controlUnits = $ControlUnitsTable(this);
  late final $CuCandidateCountsTable cuCandidateCounts =
      $CuCandidateCountsTable(this);
  late final $CandidateTotalsTable candidateTotals = $CandidateTotalsTable(
    this,
  );
  late final $MessageLogTable messageLog = $MessageLogTable(this);
  late final $AppStateTable appState = $AppStateTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    controlUnits,
    cuCandidateCounts,
    candidateTotals,
    messageLog,
    appState,
  ];
}

typedef $$ControlUnitsTableCreateCompanionBuilder =
    ControlUnitsCompanion Function({
      Value<int> id,
      required String cuId,
      Value<String> cuSlNum,
      Value<String> cuIp,
      Value<int> cuPort,
      Value<int> totalCandidates,
      Value<int> totalVotes,
      Value<int> isConnected,
      Value<int> lastSeenTimestamp,
    });
typedef $$ControlUnitsTableUpdateCompanionBuilder =
    ControlUnitsCompanion Function({
      Value<int> id,
      Value<String> cuId,
      Value<String> cuSlNum,
      Value<String> cuIp,
      Value<int> cuPort,
      Value<int> totalCandidates,
      Value<int> totalVotes,
      Value<int> isConnected,
      Value<int> lastSeenTimestamp,
    });

class $$ControlUnitsTableFilterComposer
    extends Composer<_$AppDatabase, $ControlUnitsTable> {
  $$ControlUnitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cuId => $composableBuilder(
    column: $table.cuId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cuSlNum => $composableBuilder(
    column: $table.cuSlNum,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cuIp => $composableBuilder(
    column: $table.cuIp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cuPort => $composableBuilder(
    column: $table.cuPort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalCandidates => $composableBuilder(
    column: $table.totalCandidates,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalVotes => $composableBuilder(
    column: $table.totalVotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSeenTimestamp => $composableBuilder(
    column: $table.lastSeenTimestamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ControlUnitsTableOrderingComposer
    extends Composer<_$AppDatabase, $ControlUnitsTable> {
  $$ControlUnitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cuId => $composableBuilder(
    column: $table.cuId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cuSlNum => $composableBuilder(
    column: $table.cuSlNum,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cuIp => $composableBuilder(
    column: $table.cuIp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cuPort => $composableBuilder(
    column: $table.cuPort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalCandidates => $composableBuilder(
    column: $table.totalCandidates,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalVotes => $composableBuilder(
    column: $table.totalVotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSeenTimestamp => $composableBuilder(
    column: $table.lastSeenTimestamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ControlUnitsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ControlUnitsTable> {
  $$ControlUnitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get cuId =>
      $composableBuilder(column: $table.cuId, builder: (column) => column);

  GeneratedColumn<String> get cuSlNum =>
      $composableBuilder(column: $table.cuSlNum, builder: (column) => column);

  GeneratedColumn<String> get cuIp =>
      $composableBuilder(column: $table.cuIp, builder: (column) => column);

  GeneratedColumn<int> get cuPort =>
      $composableBuilder(column: $table.cuPort, builder: (column) => column);

  GeneratedColumn<int> get totalCandidates => $composableBuilder(
    column: $table.totalCandidates,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalVotes => $composableBuilder(
    column: $table.totalVotes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastSeenTimestamp => $composableBuilder(
    column: $table.lastSeenTimestamp,
    builder: (column) => column,
  );
}

class $$ControlUnitsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ControlUnitsTable,
          ControlUnit,
          $$ControlUnitsTableFilterComposer,
          $$ControlUnitsTableOrderingComposer,
          $$ControlUnitsTableAnnotationComposer,
          $$ControlUnitsTableCreateCompanionBuilder,
          $$ControlUnitsTableUpdateCompanionBuilder,
          (
            ControlUnit,
            BaseReferences<_$AppDatabase, $ControlUnitsTable, ControlUnit>,
          ),
          ControlUnit,
          PrefetchHooks Function()
        > {
  $$ControlUnitsTableTableManager(_$AppDatabase db, $ControlUnitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ControlUnitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ControlUnitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ControlUnitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> cuId = const Value.absent(),
                Value<String> cuSlNum = const Value.absent(),
                Value<String> cuIp = const Value.absent(),
                Value<int> cuPort = const Value.absent(),
                Value<int> totalCandidates = const Value.absent(),
                Value<int> totalVotes = const Value.absent(),
                Value<int> isConnected = const Value.absent(),
                Value<int> lastSeenTimestamp = const Value.absent(),
              }) => ControlUnitsCompanion(
                id: id,
                cuId: cuId,
                cuSlNum: cuSlNum,
                cuIp: cuIp,
                cuPort: cuPort,
                totalCandidates: totalCandidates,
                totalVotes: totalVotes,
                isConnected: isConnected,
                lastSeenTimestamp: lastSeenTimestamp,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String cuId,
                Value<String> cuSlNum = const Value.absent(),
                Value<String> cuIp = const Value.absent(),
                Value<int> cuPort = const Value.absent(),
                Value<int> totalCandidates = const Value.absent(),
                Value<int> totalVotes = const Value.absent(),
                Value<int> isConnected = const Value.absent(),
                Value<int> lastSeenTimestamp = const Value.absent(),
              }) => ControlUnitsCompanion.insert(
                id: id,
                cuId: cuId,
                cuSlNum: cuSlNum,
                cuIp: cuIp,
                cuPort: cuPort,
                totalCandidates: totalCandidates,
                totalVotes: totalVotes,
                isConnected: isConnected,
                lastSeenTimestamp: lastSeenTimestamp,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ControlUnitsTable, ControlUnit>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ControlUnitsTable,
                    ControlUnit
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ControlUnitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ControlUnitsTable,
      ControlUnit,
      $$ControlUnitsTableFilterComposer,
      $$ControlUnitsTableOrderingComposer,
      $$ControlUnitsTableAnnotationComposer,
      $$ControlUnitsTableCreateCompanionBuilder,
      $$ControlUnitsTableUpdateCompanionBuilder,
      (
        ControlUnit,
        BaseReferences<_$AppDatabase, $ControlUnitsTable, ControlUnit>,
      ),
      ControlUnit,
      PrefetchHooks Function()
    >;
typedef $$CuCandidateCountsTableCreateCompanionBuilder =
    CuCandidateCountsCompanion Function({
      Value<int> id,
      required String cuId,
      required String candidateName,
      Value<int> voteCount,
      Value<int> updatedTimestamp,
    });
typedef $$CuCandidateCountsTableUpdateCompanionBuilder =
    CuCandidateCountsCompanion Function({
      Value<int> id,
      Value<String> cuId,
      Value<String> candidateName,
      Value<int> voteCount,
      Value<int> updatedTimestamp,
    });

class $$CuCandidateCountsTableFilterComposer
    extends Composer<_$AppDatabase, $CuCandidateCountsTable> {
  $$CuCandidateCountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cuId => $composableBuilder(
    column: $table.cuId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get voteCount => $composableBuilder(
    column: $table.voteCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CuCandidateCountsTableOrderingComposer
    extends Composer<_$AppDatabase, $CuCandidateCountsTable> {
  $$CuCandidateCountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cuId => $composableBuilder(
    column: $table.cuId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get voteCount => $composableBuilder(
    column: $table.voteCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CuCandidateCountsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CuCandidateCountsTable> {
  $$CuCandidateCountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get cuId =>
      $composableBuilder(column: $table.cuId, builder: (column) => column);

  GeneratedColumn<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get voteCount =>
      $composableBuilder(column: $table.voteCount, builder: (column) => column);

  GeneratedColumn<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => column,
  );
}

class $$CuCandidateCountsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CuCandidateCountsTable,
          CuCandidateCount,
          $$CuCandidateCountsTableFilterComposer,
          $$CuCandidateCountsTableOrderingComposer,
          $$CuCandidateCountsTableAnnotationComposer,
          $$CuCandidateCountsTableCreateCompanionBuilder,
          $$CuCandidateCountsTableUpdateCompanionBuilder,
          (
            CuCandidateCount,
            BaseReferences<
              _$AppDatabase,
              $CuCandidateCountsTable,
              CuCandidateCount
            >,
          ),
          CuCandidateCount,
          PrefetchHooks Function()
        > {
  $$CuCandidateCountsTableTableManager(
    _$AppDatabase db,
    $CuCandidateCountsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CuCandidateCountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CuCandidateCountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CuCandidateCountsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> cuId = const Value.absent(),
                Value<String> candidateName = const Value.absent(),
                Value<int> voteCount = const Value.absent(),
                Value<int> updatedTimestamp = const Value.absent(),
              }) => CuCandidateCountsCompanion(
                id: id,
                cuId: cuId,
                candidateName: candidateName,
                voteCount: voteCount,
                updatedTimestamp: updatedTimestamp,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String cuId,
                required String candidateName,
                Value<int> voteCount = const Value.absent(),
                Value<int> updatedTimestamp = const Value.absent(),
              }) => CuCandidateCountsCompanion.insert(
                id: id,
                cuId: cuId,
                candidateName: candidateName,
                voteCount: voteCount,
                updatedTimestamp: updatedTimestamp,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CuCandidateCountsTable, CuCandidateCount>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CuCandidateCountsTable,
                    CuCandidateCount
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CuCandidateCountsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CuCandidateCountsTable,
      CuCandidateCount,
      $$CuCandidateCountsTableFilterComposer,
      $$CuCandidateCountsTableOrderingComposer,
      $$CuCandidateCountsTableAnnotationComposer,
      $$CuCandidateCountsTableCreateCompanionBuilder,
      $$CuCandidateCountsTableUpdateCompanionBuilder,
      (
        CuCandidateCount,
        BaseReferences<
          _$AppDatabase,
          $CuCandidateCountsTable,
          CuCandidateCount
        >,
      ),
      CuCandidateCount,
      PrefetchHooks Function()
    >;
typedef $$CandidateTotalsTableCreateCompanionBuilder =
    CandidateTotalsCompanion Function({
      required String candidateName,
      Value<int> totalVotes,
      Value<int> updatedTimestamp,
      Value<int> rowid,
    });
typedef $$CandidateTotalsTableUpdateCompanionBuilder =
    CandidateTotalsCompanion Function({
      Value<String> candidateName,
      Value<int> totalVotes,
      Value<int> updatedTimestamp,
      Value<int> rowid,
    });

class $$CandidateTotalsTableFilterComposer
    extends Composer<_$AppDatabase, $CandidateTotalsTable> {
  $$CandidateTotalsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalVotes => $composableBuilder(
    column: $table.totalVotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CandidateTotalsTableOrderingComposer
    extends Composer<_$AppDatabase, $CandidateTotalsTable> {
  $$CandidateTotalsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalVotes => $composableBuilder(
    column: $table.totalVotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CandidateTotalsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CandidateTotalsTable> {
  $$CandidateTotalsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalVotes => $composableBuilder(
    column: $table.totalVotes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => column,
  );
}

class $$CandidateTotalsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CandidateTotalsTable,
          CandidateTotal,
          $$CandidateTotalsTableFilterComposer,
          $$CandidateTotalsTableOrderingComposer,
          $$CandidateTotalsTableAnnotationComposer,
          $$CandidateTotalsTableCreateCompanionBuilder,
          $$CandidateTotalsTableUpdateCompanionBuilder,
          (
            CandidateTotal,
            BaseReferences<
              _$AppDatabase,
              $CandidateTotalsTable,
              CandidateTotal
            >,
          ),
          CandidateTotal,
          PrefetchHooks Function()
        > {
  $$CandidateTotalsTableTableManager(
    _$AppDatabase db,
    $CandidateTotalsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CandidateTotalsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CandidateTotalsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CandidateTotalsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> candidateName = const Value.absent(),
                Value<int> totalVotes = const Value.absent(),
                Value<int> updatedTimestamp = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CandidateTotalsCompanion(
                candidateName: candidateName,
                totalVotes: totalVotes,
                updatedTimestamp: updatedTimestamp,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String candidateName,
                Value<int> totalVotes = const Value.absent(),
                Value<int> updatedTimestamp = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CandidateTotalsCompanion.insert(
                candidateName: candidateName,
                totalVotes: totalVotes,
                updatedTimestamp: updatedTimestamp,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CandidateTotalsTable, CandidateTotal>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CandidateTotalsTable,
                    CandidateTotal
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CandidateTotalsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CandidateTotalsTable,
      CandidateTotal,
      $$CandidateTotalsTableFilterComposer,
      $$CandidateTotalsTableOrderingComposer,
      $$CandidateTotalsTableAnnotationComposer,
      $$CandidateTotalsTableCreateCompanionBuilder,
      $$CandidateTotalsTableUpdateCompanionBuilder,
      (
        CandidateTotal,
        BaseReferences<_$AppDatabase, $CandidateTotalsTable, CandidateTotal>,
      ),
      CandidateTotal,
      PrefetchHooks Function()
    >;
typedef $$MessageLogTableCreateCompanionBuilder =
    MessageLogCompanion Function({
      Value<int> id,
      required String messageId,
      required String cuId,
      required String messageType,
      required String payload,
      Value<String> status,
      Value<int> receivedTimestamp,
      Value<int> processedTimestamp,
    });
typedef $$MessageLogTableUpdateCompanionBuilder =
    MessageLogCompanion Function({
      Value<int> id,
      Value<String> messageId,
      Value<String> cuId,
      Value<String> messageType,
      Value<String> payload,
      Value<String> status,
      Value<int> receivedTimestamp,
      Value<int> processedTimestamp,
    });

class $$MessageLogTableFilterComposer
    extends Composer<_$AppDatabase, $MessageLogTable> {
  $$MessageLogTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cuId => $composableBuilder(
    column: $table.cuId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageType => $composableBuilder(
    column: $table.messageType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get processedTimestamp => $composableBuilder(
    column: $table.processedTimestamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MessageLogTableOrderingComposer
    extends Composer<_$AppDatabase, $MessageLogTable> {
  $$MessageLogTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cuId => $composableBuilder(
    column: $table.cuId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageType => $composableBuilder(
    column: $table.messageType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get processedTimestamp => $composableBuilder(
    column: $table.processedTimestamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MessageLogTableAnnotationComposer
    extends Composer<_$AppDatabase, $MessageLogTable> {
  $$MessageLogTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get cuId =>
      $composableBuilder(column: $table.cuId, builder: (column) => column);

  GeneratedColumn<String> get messageType => $composableBuilder(
    column: $table.messageType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => column,
  );

  GeneratedColumn<int> get processedTimestamp => $composableBuilder(
    column: $table.processedTimestamp,
    builder: (column) => column,
  );
}

class $$MessageLogTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MessageLogTable,
          MessageLogData,
          $$MessageLogTableFilterComposer,
          $$MessageLogTableOrderingComposer,
          $$MessageLogTableAnnotationComposer,
          $$MessageLogTableCreateCompanionBuilder,
          $$MessageLogTableUpdateCompanionBuilder,
          (
            MessageLogData,
            BaseReferences<_$AppDatabase, $MessageLogTable, MessageLogData>,
          ),
          MessageLogData,
          PrefetchHooks Function()
        > {
  $$MessageLogTableTableManager(_$AppDatabase db, $MessageLogTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessageLogTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessageLogTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessageLogTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> messageId = const Value.absent(),
                Value<String> cuId = const Value.absent(),
                Value<String> messageType = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> receivedTimestamp = const Value.absent(),
                Value<int> processedTimestamp = const Value.absent(),
              }) => MessageLogCompanion(
                id: id,
                messageId: messageId,
                cuId: cuId,
                messageType: messageType,
                payload: payload,
                status: status,
                receivedTimestamp: receivedTimestamp,
                processedTimestamp: processedTimestamp,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String messageId,
                required String cuId,
                required String messageType,
                required String payload,
                Value<String> status = const Value.absent(),
                Value<int> receivedTimestamp = const Value.absent(),
                Value<int> processedTimestamp = const Value.absent(),
              }) => MessageLogCompanion.insert(
                id: id,
                messageId: messageId,
                cuId: cuId,
                messageType: messageType,
                payload: payload,
                status: status,
                receivedTimestamp: receivedTimestamp,
                processedTimestamp: processedTimestamp,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MessageLogTable, MessageLogData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $MessageLogTable,
                    MessageLogData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MessageLogTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MessageLogTable,
      MessageLogData,
      $$MessageLogTableFilterComposer,
      $$MessageLogTableOrderingComposer,
      $$MessageLogTableAnnotationComposer,
      $$MessageLogTableCreateCompanionBuilder,
      $$MessageLogTableUpdateCompanionBuilder,
      (
        MessageLogData,
        BaseReferences<_$AppDatabase, $MessageLogTable, MessageLogData>,
      ),
      MessageLogData,
      PrefetchHooks Function()
    >;
typedef $$AppStateTableCreateCompanionBuilder =
    AppStateCompanion Function({
      Value<int> id,
      required String key,
      required String value,
    });
typedef $$AppStateTableUpdateCompanionBuilder =
    AppStateCompanion Function({
      Value<int> id,
      Value<String> key,
      Value<String> value,
    });

class $$AppStateTableFilterComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppStateTableOrderingComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppStateTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppStateTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppStateTable,
          AppStateData,
          $$AppStateTableFilterComposer,
          $$AppStateTableOrderingComposer,
          $$AppStateTableAnnotationComposer,
          $$AppStateTableCreateCompanionBuilder,
          $$AppStateTableUpdateCompanionBuilder,
          (
            AppStateData,
            BaseReferences<_$AppDatabase, $AppStateTable, AppStateData>,
          ),
          AppStateData,
          PrefetchHooks Function()
        > {
  $$AppStateTableTableManager(_$AppDatabase db, $AppStateTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppStateTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppStateTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppStateTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
              }) => AppStateCompanion(id: id, key: key, value: value),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String key,
                required String value,
              }) => AppStateCompanion.insert(id: id, key: key, value: value),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppStateTable, AppStateData>(table),
                  BaseReferences<_$AppDatabase, $AppStateTable, AppStateData>(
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

typedef $$AppStateTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppStateTable,
      AppStateData,
      $$AppStateTableFilterComposer,
      $$AppStateTableOrderingComposer,
      $$AppStateTableAnnotationComposer,
      $$AppStateTableCreateCompanionBuilder,
      $$AppStateTableUpdateCompanionBuilder,
      (
        AppStateData,
        BaseReferences<_$AppDatabase, $AppStateTable, AppStateData>,
      ),
      AppStateData,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ControlUnitsTableTableManager get controlUnits =>
      $$ControlUnitsTableTableManager(_db, _db.controlUnits);
  $$CuCandidateCountsTableTableManager get cuCandidateCounts =>
      $$CuCandidateCountsTableTableManager(_db, _db.cuCandidateCounts);
  $$CandidateTotalsTableTableManager get candidateTotals =>
      $$CandidateTotalsTableTableManager(_db, _db.candidateTotals);
  $$MessageLogTableTableManager get messageLog =>
      $$MessageLogTableTableManager(_db, _db.messageLog);
  $$AppStateTableTableManager get appState =>
      $$AppStateTableTableManager(_db, _db.appState);
}
