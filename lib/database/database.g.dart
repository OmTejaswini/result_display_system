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
  static const VerificationMeta _controlUnitIpMeta = const VerificationMeta(
    'controlUnitIp',
  );
  @override
  late final GeneratedColumn<String> controlUnitIp = GeneratedColumn<String>(
    'control_unit_ip',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _controlUnitPortMeta = const VerificationMeta(
    'controlUnitPort',
  );
  @override
  late final GeneratedColumn<int> controlUnitPort = GeneratedColumn<int>(
    'control_unit_port',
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
  static const VerificationMeta _totalPolledVotesMeta = const VerificationMeta(
    'totalPolledVotes',
  );
  @override
  late final GeneratedColumn<int> totalPolledVotes = GeneratedColumn<int>(
    'total_polled_votes',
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
  static const VerificationMeta _lastConnectedTimestampMeta =
      const VerificationMeta('lastConnectedTimestamp');
  @override
  late final GeneratedColumn<int> lastConnectedTimestamp = GeneratedColumn<int>(
    'last_connected_timestamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    controlUnitIp,
    controlUnitPort,
    totalCandidates,
    totalPolledVotes,
    isConnected,
    lastConnectedTimestamp,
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
    if (data.containsKey('control_unit_ip')) {
      context.handle(
        _controlUnitIpMeta,
        controlUnitIp.isAcceptableOrUnknown(
          data['control_unit_ip']!,
          _controlUnitIpMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_controlUnitIpMeta);
    }
    if (data.containsKey('control_unit_port')) {
      context.handle(
        _controlUnitPortMeta,
        controlUnitPort.isAcceptableOrUnknown(
          data['control_unit_port']!,
          _controlUnitPortMeta,
        ),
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
    if (data.containsKey('total_polled_votes')) {
      context.handle(
        _totalPolledVotesMeta,
        totalPolledVotes.isAcceptableOrUnknown(
          data['total_polled_votes']!,
          _totalPolledVotesMeta,
        ),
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
    if (data.containsKey('last_connected_timestamp')) {
      context.handle(
        _lastConnectedTimestampMeta,
        lastConnectedTimestamp.isAcceptableOrUnknown(
          data['last_connected_timestamp']!,
          _lastConnectedTimestampMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {controlUnitIp},
  ];
  @override
  ControlUnit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ControlUnit(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      controlUnitIp: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}control_unit_ip'],
      )!,
      controlUnitPort: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}control_unit_port'],
      )!,
      totalCandidates: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_candidates'],
      )!,
      totalPolledVotes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_polled_votes'],
      )!,
      isConnected: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_connected'],
      )!,
      lastConnectedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_connected_timestamp'],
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
  final String controlUnitIp;
  final int controlUnitPort;
  final int totalCandidates;
  final int totalPolledVotes;
  final int isConnected;
  final int lastConnectedTimestamp;
  const ControlUnit({
    required this.id,
    required this.controlUnitIp,
    required this.controlUnitPort,
    required this.totalCandidates,
    required this.totalPolledVotes,
    required this.isConnected,
    required this.lastConnectedTimestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['control_unit_ip'] = Variable<String>(controlUnitIp);
    map['control_unit_port'] = Variable<int>(controlUnitPort);
    map['total_candidates'] = Variable<int>(totalCandidates);
    map['total_polled_votes'] = Variable<int>(totalPolledVotes);
    map['is_connected'] = Variable<int>(isConnected);
    map['last_connected_timestamp'] = Variable<int>(lastConnectedTimestamp);
    return map;
  }

  ControlUnitsCompanion toCompanion(bool nullToAbsent) {
    return ControlUnitsCompanion(
      id: Value(id),
      controlUnitIp: Value(controlUnitIp),
      controlUnitPort: Value(controlUnitPort),
      totalCandidates: Value(totalCandidates),
      totalPolledVotes: Value(totalPolledVotes),
      isConnected: Value(isConnected),
      lastConnectedTimestamp: Value(lastConnectedTimestamp),
    );
  }

  factory ControlUnit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ControlUnit(
      id: serializer.fromJson<int>(json['id']),
      controlUnitIp: serializer.fromJson<String>(json['controlUnitIp']),
      controlUnitPort: serializer.fromJson<int>(json['controlUnitPort']),
      totalCandidates: serializer.fromJson<int>(json['totalCandidates']),
      totalPolledVotes: serializer.fromJson<int>(json['totalPolledVotes']),
      isConnected: serializer.fromJson<int>(json['isConnected']),
      lastConnectedTimestamp: serializer.fromJson<int>(
        json['lastConnectedTimestamp'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'controlUnitIp': serializer.toJson<String>(controlUnitIp),
      'controlUnitPort': serializer.toJson<int>(controlUnitPort),
      'totalCandidates': serializer.toJson<int>(totalCandidates),
      'totalPolledVotes': serializer.toJson<int>(totalPolledVotes),
      'isConnected': serializer.toJson<int>(isConnected),
      'lastConnectedTimestamp': serializer.toJson<int>(lastConnectedTimestamp),
    };
  }

  ControlUnit copyWith({
    int? id,
    String? controlUnitIp,
    int? controlUnitPort,
    int? totalCandidates,
    int? totalPolledVotes,
    int? isConnected,
    int? lastConnectedTimestamp,
  }) => ControlUnit(
    id: id ?? this.id,
    controlUnitIp: controlUnitIp ?? this.controlUnitIp,
    controlUnitPort: controlUnitPort ?? this.controlUnitPort,
    totalCandidates: totalCandidates ?? this.totalCandidates,
    totalPolledVotes: totalPolledVotes ?? this.totalPolledVotes,
    isConnected: isConnected ?? this.isConnected,
    lastConnectedTimestamp:
        lastConnectedTimestamp ?? this.lastConnectedTimestamp,
  );
  ControlUnit copyWithCompanion(ControlUnitsCompanion data) {
    return ControlUnit(
      id: data.id.present ? data.id.value : this.id,
      controlUnitIp: data.controlUnitIp.present
          ? data.controlUnitIp.value
          : this.controlUnitIp,
      controlUnitPort: data.controlUnitPort.present
          ? data.controlUnitPort.value
          : this.controlUnitPort,
      totalCandidates: data.totalCandidates.present
          ? data.totalCandidates.value
          : this.totalCandidates,
      totalPolledVotes: data.totalPolledVotes.present
          ? data.totalPolledVotes.value
          : this.totalPolledVotes,
      isConnected: data.isConnected.present
          ? data.isConnected.value
          : this.isConnected,
      lastConnectedTimestamp: data.lastConnectedTimestamp.present
          ? data.lastConnectedTimestamp.value
          : this.lastConnectedTimestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ControlUnit(')
          ..write('id: $id, ')
          ..write('controlUnitIp: $controlUnitIp, ')
          ..write('controlUnitPort: $controlUnitPort, ')
          ..write('totalCandidates: $totalCandidates, ')
          ..write('totalPolledVotes: $totalPolledVotes, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastConnectedTimestamp: $lastConnectedTimestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    controlUnitIp,
    controlUnitPort,
    totalCandidates,
    totalPolledVotes,
    isConnected,
    lastConnectedTimestamp,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ControlUnit &&
          other.id == this.id &&
          other.controlUnitIp == this.controlUnitIp &&
          other.controlUnitPort == this.controlUnitPort &&
          other.totalCandidates == this.totalCandidates &&
          other.totalPolledVotes == this.totalPolledVotes &&
          other.isConnected == this.isConnected &&
          other.lastConnectedTimestamp == this.lastConnectedTimestamp);
}

class ControlUnitsCompanion extends UpdateCompanion<ControlUnit> {
  final Value<int> id;
  final Value<String> controlUnitIp;
  final Value<int> controlUnitPort;
  final Value<int> totalCandidates;
  final Value<int> totalPolledVotes;
  final Value<int> isConnected;
  final Value<int> lastConnectedTimestamp;
  const ControlUnitsCompanion({
    this.id = const Value.absent(),
    this.controlUnitIp = const Value.absent(),
    this.controlUnitPort = const Value.absent(),
    this.totalCandidates = const Value.absent(),
    this.totalPolledVotes = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastConnectedTimestamp = const Value.absent(),
  });
  ControlUnitsCompanion.insert({
    this.id = const Value.absent(),
    required String controlUnitIp,
    this.controlUnitPort = const Value.absent(),
    this.totalCandidates = const Value.absent(),
    this.totalPolledVotes = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastConnectedTimestamp = const Value.absent(),
  }) : controlUnitIp = Value(controlUnitIp);
  static Insertable<ControlUnit> custom({
    Expression<int>? id,
    Expression<String>? controlUnitIp,
    Expression<int>? controlUnitPort,
    Expression<int>? totalCandidates,
    Expression<int>? totalPolledVotes,
    Expression<int>? isConnected,
    Expression<int>? lastConnectedTimestamp,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (controlUnitIp != null) 'control_unit_ip': controlUnitIp,
      if (controlUnitPort != null) 'control_unit_port': controlUnitPort,
      if (totalCandidates != null) 'total_candidates': totalCandidates,
      if (totalPolledVotes != null) 'total_polled_votes': totalPolledVotes,
      if (isConnected != null) 'is_connected': isConnected,
      if (lastConnectedTimestamp != null)
        'last_connected_timestamp': lastConnectedTimestamp,
    });
  }

  ControlUnitsCompanion copyWith({
    Value<int>? id,
    Value<String>? controlUnitIp,
    Value<int>? controlUnitPort,
    Value<int>? totalCandidates,
    Value<int>? totalPolledVotes,
    Value<int>? isConnected,
    Value<int>? lastConnectedTimestamp,
  }) {
    return ControlUnitsCompanion(
      id: id ?? this.id,
      controlUnitIp: controlUnitIp ?? this.controlUnitIp,
      controlUnitPort: controlUnitPort ?? this.controlUnitPort,
      totalCandidates: totalCandidates ?? this.totalCandidates,
      totalPolledVotes: totalPolledVotes ?? this.totalPolledVotes,
      isConnected: isConnected ?? this.isConnected,
      lastConnectedTimestamp:
          lastConnectedTimestamp ?? this.lastConnectedTimestamp,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (controlUnitIp.present) {
      map['control_unit_ip'] = Variable<String>(controlUnitIp.value);
    }
    if (controlUnitPort.present) {
      map['control_unit_port'] = Variable<int>(controlUnitPort.value);
    }
    if (totalCandidates.present) {
      map['total_candidates'] = Variable<int>(totalCandidates.value);
    }
    if (totalPolledVotes.present) {
      map['total_polled_votes'] = Variable<int>(totalPolledVotes.value);
    }
    if (isConnected.present) {
      map['is_connected'] = Variable<int>(isConnected.value);
    }
    if (lastConnectedTimestamp.present) {
      map['last_connected_timestamp'] = Variable<int>(
        lastConnectedTimestamp.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ControlUnitsCompanion(')
          ..write('id: $id, ')
          ..write('controlUnitIp: $controlUnitIp, ')
          ..write('controlUnitPort: $controlUnitPort, ')
          ..write('totalCandidates: $totalCandidates, ')
          ..write('totalPolledVotes: $totalPolledVotes, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastConnectedTimestamp: $lastConnectedTimestamp')
          ..write(')'))
        .toString();
  }
}

class $CuCandidateResultsTable extends CuCandidateResults
    with TableInfo<$CuCandidateResultsTable, CuCandidateResult> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CuCandidateResultsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _controlUnitIdMeta = const VerificationMeta(
    'controlUnitId',
  );
  @override
  late final GeneratedColumn<int> controlUnitId = GeneratedColumn<int>(
    'control_unit_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES control_units (id)',
    ),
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
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    controlUnitId,
    candidateName,
    voteCount,
    receivedTimestamp,
    messageId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cu_candidate_results';
  @override
  VerificationContext validateIntegrity(
    Insertable<CuCandidateResult> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('control_unit_id')) {
      context.handle(
        _controlUnitIdMeta,
        controlUnitId.isAcceptableOrUnknown(
          data['control_unit_id']!,
          _controlUnitIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_controlUnitIdMeta);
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
    if (data.containsKey('received_timestamp')) {
      context.handle(
        _receivedTimestampMeta,
        receivedTimestamp.isAcceptableOrUnknown(
          data['received_timestamp']!,
          _receivedTimestampMeta,
        ),
      );
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {controlUnitId, candidateName},
  ];
  @override
  CuCandidateResult map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CuCandidateResult(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      controlUnitId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}control_unit_id'],
      )!,
      candidateName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}candidate_name'],
      )!,
      voteCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}vote_count'],
      )!,
      receivedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}received_timestamp'],
      )!,
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      )!,
    );
  }

  @override
  $CuCandidateResultsTable createAlias(String alias) {
    return $CuCandidateResultsTable(attachedDatabase, alias);
  }
}

class CuCandidateResult extends DataClass
    implements Insertable<CuCandidateResult> {
  final int id;
  final int controlUnitId;
  final String candidateName;
  final int voteCount;
  final int receivedTimestamp;
  final String messageId;
  const CuCandidateResult({
    required this.id,
    required this.controlUnitId,
    required this.candidateName,
    required this.voteCount,
    required this.receivedTimestamp,
    required this.messageId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['control_unit_id'] = Variable<int>(controlUnitId);
    map['candidate_name'] = Variable<String>(candidateName);
    map['vote_count'] = Variable<int>(voteCount);
    map['received_timestamp'] = Variable<int>(receivedTimestamp);
    map['message_id'] = Variable<String>(messageId);
    return map;
  }

  CuCandidateResultsCompanion toCompanion(bool nullToAbsent) {
    return CuCandidateResultsCompanion(
      id: Value(id),
      controlUnitId: Value(controlUnitId),
      candidateName: Value(candidateName),
      voteCount: Value(voteCount),
      receivedTimestamp: Value(receivedTimestamp),
      messageId: Value(messageId),
    );
  }

  factory CuCandidateResult.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CuCandidateResult(
      id: serializer.fromJson<int>(json['id']),
      controlUnitId: serializer.fromJson<int>(json['controlUnitId']),
      candidateName: serializer.fromJson<String>(json['candidateName']),
      voteCount: serializer.fromJson<int>(json['voteCount']),
      receivedTimestamp: serializer.fromJson<int>(json['receivedTimestamp']),
      messageId: serializer.fromJson<String>(json['messageId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'controlUnitId': serializer.toJson<int>(controlUnitId),
      'candidateName': serializer.toJson<String>(candidateName),
      'voteCount': serializer.toJson<int>(voteCount),
      'receivedTimestamp': serializer.toJson<int>(receivedTimestamp),
      'messageId': serializer.toJson<String>(messageId),
    };
  }

  CuCandidateResult copyWith({
    int? id,
    int? controlUnitId,
    String? candidateName,
    int? voteCount,
    int? receivedTimestamp,
    String? messageId,
  }) => CuCandidateResult(
    id: id ?? this.id,
    controlUnitId: controlUnitId ?? this.controlUnitId,
    candidateName: candidateName ?? this.candidateName,
    voteCount: voteCount ?? this.voteCount,
    receivedTimestamp: receivedTimestamp ?? this.receivedTimestamp,
    messageId: messageId ?? this.messageId,
  );
  CuCandidateResult copyWithCompanion(CuCandidateResultsCompanion data) {
    return CuCandidateResult(
      id: data.id.present ? data.id.value : this.id,
      controlUnitId: data.controlUnitId.present
          ? data.controlUnitId.value
          : this.controlUnitId,
      candidateName: data.candidateName.present
          ? data.candidateName.value
          : this.candidateName,
      voteCount: data.voteCount.present ? data.voteCount.value : this.voteCount,
      receivedTimestamp: data.receivedTimestamp.present
          ? data.receivedTimestamp.value
          : this.receivedTimestamp,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CuCandidateResult(')
          ..write('id: $id, ')
          ..write('controlUnitId: $controlUnitId, ')
          ..write('candidateName: $candidateName, ')
          ..write('voteCount: $voteCount, ')
          ..write('receivedTimestamp: $receivedTimestamp, ')
          ..write('messageId: $messageId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    controlUnitId,
    candidateName,
    voteCount,
    receivedTimestamp,
    messageId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CuCandidateResult &&
          other.id == this.id &&
          other.controlUnitId == this.controlUnitId &&
          other.candidateName == this.candidateName &&
          other.voteCount == this.voteCount &&
          other.receivedTimestamp == this.receivedTimestamp &&
          other.messageId == this.messageId);
}

class CuCandidateResultsCompanion extends UpdateCompanion<CuCandidateResult> {
  final Value<int> id;
  final Value<int> controlUnitId;
  final Value<String> candidateName;
  final Value<int> voteCount;
  final Value<int> receivedTimestamp;
  final Value<String> messageId;
  const CuCandidateResultsCompanion({
    this.id = const Value.absent(),
    this.controlUnitId = const Value.absent(),
    this.candidateName = const Value.absent(),
    this.voteCount = const Value.absent(),
    this.receivedTimestamp = const Value.absent(),
    this.messageId = const Value.absent(),
  });
  CuCandidateResultsCompanion.insert({
    this.id = const Value.absent(),
    required int controlUnitId,
    required String candidateName,
    this.voteCount = const Value.absent(),
    this.receivedTimestamp = const Value.absent(),
    this.messageId = const Value.absent(),
  }) : controlUnitId = Value(controlUnitId),
       candidateName = Value(candidateName);
  static Insertable<CuCandidateResult> custom({
    Expression<int>? id,
    Expression<int>? controlUnitId,
    Expression<String>? candidateName,
    Expression<int>? voteCount,
    Expression<int>? receivedTimestamp,
    Expression<String>? messageId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (controlUnitId != null) 'control_unit_id': controlUnitId,
      if (candidateName != null) 'candidate_name': candidateName,
      if (voteCount != null) 'vote_count': voteCount,
      if (receivedTimestamp != null) 'received_timestamp': receivedTimestamp,
      if (messageId != null) 'message_id': messageId,
    });
  }

  CuCandidateResultsCompanion copyWith({
    Value<int>? id,
    Value<int>? controlUnitId,
    Value<String>? candidateName,
    Value<int>? voteCount,
    Value<int>? receivedTimestamp,
    Value<String>? messageId,
  }) {
    return CuCandidateResultsCompanion(
      id: id ?? this.id,
      controlUnitId: controlUnitId ?? this.controlUnitId,
      candidateName: candidateName ?? this.candidateName,
      voteCount: voteCount ?? this.voteCount,
      receivedTimestamp: receivedTimestamp ?? this.receivedTimestamp,
      messageId: messageId ?? this.messageId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (controlUnitId.present) {
      map['control_unit_id'] = Variable<int>(controlUnitId.value);
    }
    if (candidateName.present) {
      map['candidate_name'] = Variable<String>(candidateName.value);
    }
    if (voteCount.present) {
      map['vote_count'] = Variable<int>(voteCount.value);
    }
    if (receivedTimestamp.present) {
      map['received_timestamp'] = Variable<int>(receivedTimestamp.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CuCandidateResultsCompanion(')
          ..write('id: $id, ')
          ..write('controlUnitId: $controlUnitId, ')
          ..write('candidateName: $candidateName, ')
          ..write('voteCount: $voteCount, ')
          ..write('receivedTimestamp: $receivedTimestamp, ')
          ..write('messageId: $messageId')
          ..write(')'))
        .toString();
  }
}

class $CandidateCumulativeTable extends CandidateCumulative
    with TableInfo<$CandidateCumulativeTable, CandidateCumulativeData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CandidateCumulativeTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _cumulativeVotesMeta = const VerificationMeta(
    'cumulativeVotes',
  );
  @override
  late final GeneratedColumn<int> cumulativeVotes = GeneratedColumn<int>(
    'cumulative_votes',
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
    cumulativeVotes,
    updatedTimestamp,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'candidate_cumulative';
  @override
  VerificationContext validateIntegrity(
    Insertable<CandidateCumulativeData> instance, {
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
    if (data.containsKey('cumulative_votes')) {
      context.handle(
        _cumulativeVotesMeta,
        cumulativeVotes.isAcceptableOrUnknown(
          data['cumulative_votes']!,
          _cumulativeVotesMeta,
        ),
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
  CandidateCumulativeData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CandidateCumulativeData(
      candidateName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}candidate_name'],
      )!,
      cumulativeVotes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cumulative_votes'],
      )!,
      updatedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_timestamp'],
      )!,
    );
  }

  @override
  $CandidateCumulativeTable createAlias(String alias) {
    return $CandidateCumulativeTable(attachedDatabase, alias);
  }
}

class CandidateCumulativeData extends DataClass
    implements Insertable<CandidateCumulativeData> {
  final String candidateName;
  final int cumulativeVotes;
  final int updatedTimestamp;
  const CandidateCumulativeData({
    required this.candidateName,
    required this.cumulativeVotes,
    required this.updatedTimestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['candidate_name'] = Variable<String>(candidateName);
    map['cumulative_votes'] = Variable<int>(cumulativeVotes);
    map['updated_timestamp'] = Variable<int>(updatedTimestamp);
    return map;
  }

  CandidateCumulativeCompanion toCompanion(bool nullToAbsent) {
    return CandidateCumulativeCompanion(
      candidateName: Value(candidateName),
      cumulativeVotes: Value(cumulativeVotes),
      updatedTimestamp: Value(updatedTimestamp),
    );
  }

  factory CandidateCumulativeData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CandidateCumulativeData(
      candidateName: serializer.fromJson<String>(json['candidateName']),
      cumulativeVotes: serializer.fromJson<int>(json['cumulativeVotes']),
      updatedTimestamp: serializer.fromJson<int>(json['updatedTimestamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'candidateName': serializer.toJson<String>(candidateName),
      'cumulativeVotes': serializer.toJson<int>(cumulativeVotes),
      'updatedTimestamp': serializer.toJson<int>(updatedTimestamp),
    };
  }

  CandidateCumulativeData copyWith({
    String? candidateName,
    int? cumulativeVotes,
    int? updatedTimestamp,
  }) => CandidateCumulativeData(
    candidateName: candidateName ?? this.candidateName,
    cumulativeVotes: cumulativeVotes ?? this.cumulativeVotes,
    updatedTimestamp: updatedTimestamp ?? this.updatedTimestamp,
  );
  CandidateCumulativeData copyWithCompanion(CandidateCumulativeCompanion data) {
    return CandidateCumulativeData(
      candidateName: data.candidateName.present
          ? data.candidateName.value
          : this.candidateName,
      cumulativeVotes: data.cumulativeVotes.present
          ? data.cumulativeVotes.value
          : this.cumulativeVotes,
      updatedTimestamp: data.updatedTimestamp.present
          ? data.updatedTimestamp.value
          : this.updatedTimestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CandidateCumulativeData(')
          ..write('candidateName: $candidateName, ')
          ..write('cumulativeVotes: $cumulativeVotes, ')
          ..write('updatedTimestamp: $updatedTimestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(candidateName, cumulativeVotes, updatedTimestamp);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CandidateCumulativeData &&
          other.candidateName == this.candidateName &&
          other.cumulativeVotes == this.cumulativeVotes &&
          other.updatedTimestamp == this.updatedTimestamp);
}

class CandidateCumulativeCompanion
    extends UpdateCompanion<CandidateCumulativeData> {
  final Value<String> candidateName;
  final Value<int> cumulativeVotes;
  final Value<int> updatedTimestamp;
  final Value<int> rowid;
  const CandidateCumulativeCompanion({
    this.candidateName = const Value.absent(),
    this.cumulativeVotes = const Value.absent(),
    this.updatedTimestamp = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CandidateCumulativeCompanion.insert({
    required String candidateName,
    this.cumulativeVotes = const Value.absent(),
    this.updatedTimestamp = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : candidateName = Value(candidateName);
  static Insertable<CandidateCumulativeData> custom({
    Expression<String>? candidateName,
    Expression<int>? cumulativeVotes,
    Expression<int>? updatedTimestamp,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (candidateName != null) 'candidate_name': candidateName,
      if (cumulativeVotes != null) 'cumulative_votes': cumulativeVotes,
      if (updatedTimestamp != null) 'updated_timestamp': updatedTimestamp,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CandidateCumulativeCompanion copyWith({
    Value<String>? candidateName,
    Value<int>? cumulativeVotes,
    Value<int>? updatedTimestamp,
    Value<int>? rowid,
  }) {
    return CandidateCumulativeCompanion(
      candidateName: candidateName ?? this.candidateName,
      cumulativeVotes: cumulativeVotes ?? this.cumulativeVotes,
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
    if (cumulativeVotes.present) {
      map['cumulative_votes'] = Variable<int>(cumulativeVotes.value);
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
    return (StringBuffer('CandidateCumulativeCompanion(')
          ..write('candidateName: $candidateName, ')
          ..write('cumulativeVotes: $cumulativeVotes, ')
          ..write('updatedTimestamp: $updatedTimestamp, ')
          ..write('rowid: $rowid')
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
  static const VerificationMeta _pendingRoundMeta = const VerificationMeta(
    'pendingRound',
  );
  @override
  late final GeneratedColumn<int> pendingRound = GeneratedColumn<int>(
    'pending_round',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _displayedRoundMeta = const VerificationMeta(
    'displayedRound',
  );
  @override
  late final GeneratedColumn<int> displayedRound = GeneratedColumn<int>(
    'displayed_round',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [id, pendingRound, displayedRound];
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
    if (data.containsKey('pending_round')) {
      context.handle(
        _pendingRoundMeta,
        pendingRound.isAcceptableOrUnknown(
          data['pending_round']!,
          _pendingRoundMeta,
        ),
      );
    }
    if (data.containsKey('displayed_round')) {
      context.handle(
        _displayedRoundMeta,
        displayedRound.isAcceptableOrUnknown(
          data['displayed_round']!,
          _displayedRoundMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppStateData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppStateData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      pendingRound: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pending_round'],
      )!,
      displayedRound: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}displayed_round'],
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
  final int pendingRound;
  final int displayedRound;
  const AppStateData({
    required this.id,
    required this.pendingRound,
    required this.displayedRound,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['pending_round'] = Variable<int>(pendingRound);
    map['displayed_round'] = Variable<int>(displayedRound);
    return map;
  }

  AppStateCompanion toCompanion(bool nullToAbsent) {
    return AppStateCompanion(
      id: Value(id),
      pendingRound: Value(pendingRound),
      displayedRound: Value(displayedRound),
    );
  }

  factory AppStateData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppStateData(
      id: serializer.fromJson<int>(json['id']),
      pendingRound: serializer.fromJson<int>(json['pendingRound']),
      displayedRound: serializer.fromJson<int>(json['displayedRound']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'pendingRound': serializer.toJson<int>(pendingRound),
      'displayedRound': serializer.toJson<int>(displayedRound),
    };
  }

  AppStateData copyWith({int? id, int? pendingRound, int? displayedRound}) =>
      AppStateData(
        id: id ?? this.id,
        pendingRound: pendingRound ?? this.pendingRound,
        displayedRound: displayedRound ?? this.displayedRound,
      );
  AppStateData copyWithCompanion(AppStateCompanion data) {
    return AppStateData(
      id: data.id.present ? data.id.value : this.id,
      pendingRound: data.pendingRound.present
          ? data.pendingRound.value
          : this.pendingRound,
      displayedRound: data.displayedRound.present
          ? data.displayedRound.value
          : this.displayedRound,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppStateData(')
          ..write('id: $id, ')
          ..write('pendingRound: $pendingRound, ')
          ..write('displayedRound: $displayedRound')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, pendingRound, displayedRound);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppStateData &&
          other.id == this.id &&
          other.pendingRound == this.pendingRound &&
          other.displayedRound == this.displayedRound);
}

class AppStateCompanion extends UpdateCompanion<AppStateData> {
  final Value<int> id;
  final Value<int> pendingRound;
  final Value<int> displayedRound;
  const AppStateCompanion({
    this.id = const Value.absent(),
    this.pendingRound = const Value.absent(),
    this.displayedRound = const Value.absent(),
  });
  AppStateCompanion.insert({
    this.id = const Value.absent(),
    this.pendingRound = const Value.absent(),
    this.displayedRound = const Value.absent(),
  });
  static Insertable<AppStateData> custom({
    Expression<int>? id,
    Expression<int>? pendingRound,
    Expression<int>? displayedRound,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (pendingRound != null) 'pending_round': pendingRound,
      if (displayedRound != null) 'displayed_round': displayedRound,
    });
  }

  AppStateCompanion copyWith({
    Value<int>? id,
    Value<int>? pendingRound,
    Value<int>? displayedRound,
  }) {
    return AppStateCompanion(
      id: id ?? this.id,
      pendingRound: pendingRound ?? this.pendingRound,
      displayedRound: displayedRound ?? this.displayedRound,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (pendingRound.present) {
      map['pending_round'] = Variable<int>(pendingRound.value);
    }
    if (displayedRound.present) {
      map['displayed_round'] = Variable<int>(displayedRound.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppStateCompanion(')
          ..write('id: $id, ')
          ..write('pendingRound: $pendingRound, ')
          ..write('displayedRound: $displayedRound')
          ..write(')'))
        .toString();
  }
}

class $AuditLogTable extends AuditLog
    with TableInfo<$AuditLogTable, AuditLogData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AuditLogTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _auditedTableMeta = const VerificationMeta(
    'auditedTable',
  );
  @override
  late final GeneratedColumn<String> auditedTable = GeneratedColumn<String>(
    'audited_table',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _operationMeta = const VerificationMeta(
    'operation',
  );
  @override
  late final GeneratedColumn<String> operation = GeneratedColumn<String>(
    'operation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordDataMeta = const VerificationMeta(
    'recordData',
  );
  @override
  late final GeneratedColumn<String> recordData = GeneratedColumn<String>(
    'record_data',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timestampMeta = const VerificationMeta(
    'timestamp',
  );
  @override
  late final GeneratedColumn<int> timestamp = GeneratedColumn<int>(
    'timestamp',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    auditedTable,
    operation,
    recordData,
    timestamp,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'audit_log';
  @override
  VerificationContext validateIntegrity(
    Insertable<AuditLogData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('audited_table')) {
      context.handle(
        _auditedTableMeta,
        auditedTable.isAcceptableOrUnknown(
          data['audited_table']!,
          _auditedTableMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_auditedTableMeta);
    }
    if (data.containsKey('operation')) {
      context.handle(
        _operationMeta,
        operation.isAcceptableOrUnknown(data['operation']!, _operationMeta),
      );
    } else if (isInserting) {
      context.missing(_operationMeta);
    }
    if (data.containsKey('record_data')) {
      context.handle(
        _recordDataMeta,
        recordData.isAcceptableOrUnknown(data['record_data']!, _recordDataMeta),
      );
    } else if (isInserting) {
      context.missing(_recordDataMeta);
    }
    if (data.containsKey('timestamp')) {
      context.handle(
        _timestampMeta,
        timestamp.isAcceptableOrUnknown(data['timestamp']!, _timestampMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AuditLogData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AuditLogData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      auditedTable: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}audited_table'],
      )!,
      operation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation'],
      )!,
      recordData: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_data'],
      )!,
      timestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}timestamp'],
      )!,
    );
  }

  @override
  $AuditLogTable createAlias(String alias) {
    return $AuditLogTable(attachedDatabase, alias);
  }
}

class AuditLogData extends DataClass implements Insertable<AuditLogData> {
  final int id;
  final String auditedTable;
  final String operation;
  final String recordData;
  final int timestamp;
  const AuditLogData({
    required this.id,
    required this.auditedTable,
    required this.operation,
    required this.recordData,
    required this.timestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['audited_table'] = Variable<String>(auditedTable);
    map['operation'] = Variable<String>(operation);
    map['record_data'] = Variable<String>(recordData);
    map['timestamp'] = Variable<int>(timestamp);
    return map;
  }

  AuditLogCompanion toCompanion(bool nullToAbsent) {
    return AuditLogCompanion(
      id: Value(id),
      auditedTable: Value(auditedTable),
      operation: Value(operation),
      recordData: Value(recordData),
      timestamp: Value(timestamp),
    );
  }

  factory AuditLogData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AuditLogData(
      id: serializer.fromJson<int>(json['id']),
      auditedTable: serializer.fromJson<String>(json['auditedTable']),
      operation: serializer.fromJson<String>(json['operation']),
      recordData: serializer.fromJson<String>(json['recordData']),
      timestamp: serializer.fromJson<int>(json['timestamp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'auditedTable': serializer.toJson<String>(auditedTable),
      'operation': serializer.toJson<String>(operation),
      'recordData': serializer.toJson<String>(recordData),
      'timestamp': serializer.toJson<int>(timestamp),
    };
  }

  AuditLogData copyWith({
    int? id,
    String? auditedTable,
    String? operation,
    String? recordData,
    int? timestamp,
  }) => AuditLogData(
    id: id ?? this.id,
    auditedTable: auditedTable ?? this.auditedTable,
    operation: operation ?? this.operation,
    recordData: recordData ?? this.recordData,
    timestamp: timestamp ?? this.timestamp,
  );
  AuditLogData copyWithCompanion(AuditLogCompanion data) {
    return AuditLogData(
      id: data.id.present ? data.id.value : this.id,
      auditedTable: data.auditedTable.present
          ? data.auditedTable.value
          : this.auditedTable,
      operation: data.operation.present ? data.operation.value : this.operation,
      recordData: data.recordData.present
          ? data.recordData.value
          : this.recordData,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AuditLogData(')
          ..write('id: $id, ')
          ..write('auditedTable: $auditedTable, ')
          ..write('operation: $operation, ')
          ..write('recordData: $recordData, ')
          ..write('timestamp: $timestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, auditedTable, operation, recordData, timestamp);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AuditLogData &&
          other.id == this.id &&
          other.auditedTable == this.auditedTable &&
          other.operation == this.operation &&
          other.recordData == this.recordData &&
          other.timestamp == this.timestamp);
}

class AuditLogCompanion extends UpdateCompanion<AuditLogData> {
  final Value<int> id;
  final Value<String> auditedTable;
  final Value<String> operation;
  final Value<String> recordData;
  final Value<int> timestamp;
  const AuditLogCompanion({
    this.id = const Value.absent(),
    this.auditedTable = const Value.absent(),
    this.operation = const Value.absent(),
    this.recordData = const Value.absent(),
    this.timestamp = const Value.absent(),
  });
  AuditLogCompanion.insert({
    this.id = const Value.absent(),
    required String auditedTable,
    required String operation,
    required String recordData,
    this.timestamp = const Value.absent(),
  }) : auditedTable = Value(auditedTable),
       operation = Value(operation),
       recordData = Value(recordData);
  static Insertable<AuditLogData> custom({
    Expression<int>? id,
    Expression<String>? auditedTable,
    Expression<String>? operation,
    Expression<String>? recordData,
    Expression<int>? timestamp,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (auditedTable != null) 'audited_table': auditedTable,
      if (operation != null) 'operation': operation,
      if (recordData != null) 'record_data': recordData,
      if (timestamp != null) 'timestamp': timestamp,
    });
  }

  AuditLogCompanion copyWith({
    Value<int>? id,
    Value<String>? auditedTable,
    Value<String>? operation,
    Value<String>? recordData,
    Value<int>? timestamp,
  }) {
    return AuditLogCompanion(
      id: id ?? this.id,
      auditedTable: auditedTable ?? this.auditedTable,
      operation: operation ?? this.operation,
      recordData: recordData ?? this.recordData,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (auditedTable.present) {
      map['audited_table'] = Variable<String>(auditedTable.value);
    }
    if (operation.present) {
      map['operation'] = Variable<String>(operation.value);
    }
    if (recordData.present) {
      map['record_data'] = Variable<String>(recordData.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<int>(timestamp.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AuditLogCompanion(')
          ..write('id: $id, ')
          ..write('auditedTable: $auditedTable, ')
          ..write('operation: $operation, ')
          ..write('recordData: $recordData, ')
          ..write('timestamp: $timestamp')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ControlUnitsTable controlUnits = $ControlUnitsTable(this);
  late final $CuCandidateResultsTable cuCandidateResults =
      $CuCandidateResultsTable(this);
  late final $CandidateCumulativeTable candidateCumulative =
      $CandidateCumulativeTable(this);
  late final $AppStateTable appState = $AppStateTable(this);
  late final $AuditLogTable auditLog = $AuditLogTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    controlUnits,
    cuCandidateResults,
    candidateCumulative,
    appState,
    auditLog,
  ];
}

typedef $$ControlUnitsTableCreateCompanionBuilder =
    ControlUnitsCompanion Function({
      Value<int> id,
      required String controlUnitIp,
      Value<int> controlUnitPort,
      Value<int> totalCandidates,
      Value<int> totalPolledVotes,
      Value<int> isConnected,
      Value<int> lastConnectedTimestamp,
    });
typedef $$ControlUnitsTableUpdateCompanionBuilder =
    ControlUnitsCompanion Function({
      Value<int> id,
      Value<String> controlUnitIp,
      Value<int> controlUnitPort,
      Value<int> totalCandidates,
      Value<int> totalPolledVotes,
      Value<int> isConnected,
      Value<int> lastConnectedTimestamp,
    });

final class $$ControlUnitsTableReferences
    extends BaseReferences<_$AppDatabase, $ControlUnitsTable, ControlUnit> {
  $$ControlUnitsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$CuCandidateResultsTable, List<CuCandidateResult>>
  _cuCandidateResultsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.cuCandidateResults,
        aliasName: 'control_units__id__cu_candidate_results__control_unit_id',
      );

  $$CuCandidateResultsTableProcessedTableManager get cuCandidateResultsRefs {
    final manager = $$CuCandidateResultsTableTableManager(
      $_db,
      $_db.cuCandidateResults,
    ).filter((f) => f.controlUnitId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _cuCandidateResultsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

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

  ColumnFilters<String> get controlUnitIp => $composableBuilder(
    column: $table.controlUnitIp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get controlUnitPort => $composableBuilder(
    column: $table.controlUnitPort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalCandidates => $composableBuilder(
    column: $table.totalCandidates,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalPolledVotes => $composableBuilder(
    column: $table.totalPolledVotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastConnectedTimestamp => $composableBuilder(
    column: $table.lastConnectedTimestamp,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> cuCandidateResultsRefs(
    Expression<bool> Function($$CuCandidateResultsTableFilterComposer f) f,
  ) {
    final $$CuCandidateResultsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cuCandidateResults,
      getReferencedColumn: (t) => t.controlUnitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CuCandidateResultsTableFilterComposer(
            $db: $db,
            $table: $db.cuCandidateResults,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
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

  ColumnOrderings<String> get controlUnitIp => $composableBuilder(
    column: $table.controlUnitIp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get controlUnitPort => $composableBuilder(
    column: $table.controlUnitPort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalCandidates => $composableBuilder(
    column: $table.totalCandidates,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalPolledVotes => $composableBuilder(
    column: $table.totalPolledVotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastConnectedTimestamp => $composableBuilder(
    column: $table.lastConnectedTimestamp,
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

  GeneratedColumn<String> get controlUnitIp => $composableBuilder(
    column: $table.controlUnitIp,
    builder: (column) => column,
  );

  GeneratedColumn<int> get controlUnitPort => $composableBuilder(
    column: $table.controlUnitPort,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalCandidates => $composableBuilder(
    column: $table.totalCandidates,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalPolledVotes => $composableBuilder(
    column: $table.totalPolledVotes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastConnectedTimestamp => $composableBuilder(
    column: $table.lastConnectedTimestamp,
    builder: (column) => column,
  );

  Expression<T> cuCandidateResultsRefs<T extends Object>(
    Expression<T> Function($$CuCandidateResultsTableAnnotationComposer a) f,
  ) {
    final $$CuCandidateResultsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.cuCandidateResults,
          getReferencedColumn: (t) => t.controlUnitId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$CuCandidateResultsTableAnnotationComposer(
                $db: $db,
                $table: $db.cuCandidateResults,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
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
          (ControlUnit, $$ControlUnitsTableReferences),
          ControlUnit,
          PrefetchHooks Function({bool cuCandidateResultsRefs})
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
                Value<String> controlUnitIp = const Value.absent(),
                Value<int> controlUnitPort = const Value.absent(),
                Value<int> totalCandidates = const Value.absent(),
                Value<int> totalPolledVotes = const Value.absent(),
                Value<int> isConnected = const Value.absent(),
                Value<int> lastConnectedTimestamp = const Value.absent(),
              }) => ControlUnitsCompanion(
                id: id,
                controlUnitIp: controlUnitIp,
                controlUnitPort: controlUnitPort,
                totalCandidates: totalCandidates,
                totalPolledVotes: totalPolledVotes,
                isConnected: isConnected,
                lastConnectedTimestamp: lastConnectedTimestamp,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String controlUnitIp,
                Value<int> controlUnitPort = const Value.absent(),
                Value<int> totalCandidates = const Value.absent(),
                Value<int> totalPolledVotes = const Value.absent(),
                Value<int> isConnected = const Value.absent(),
                Value<int> lastConnectedTimestamp = const Value.absent(),
              }) => ControlUnitsCompanion.insert(
                id: id,
                controlUnitIp: controlUnitIp,
                controlUnitPort: controlUnitPort,
                totalCandidates: totalCandidates,
                totalPolledVotes: totalPolledVotes,
                isConnected: isConnected,
                lastConnectedTimestamp: lastConnectedTimestamp,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ControlUnitsTable, ControlUnit>(table),
                  $$ControlUnitsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({cuCandidateResultsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (cuCandidateResultsRefs) db.cuCandidateResults,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (cuCandidateResultsRefs)
                    await $_getPrefetchedData<
                      ControlUnit,
                      $ControlUnitsTable,
                      CuCandidateResult
                    >(
                      currentTable: table,
                      referencedTable: $$ControlUnitsTableReferences
                          ._cuCandidateResultsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$ControlUnitsTableReferences(
                            db,
                            table,
                            p0,
                          ).cuCandidateResultsRefs,
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where(
                            (e) => e.controlUnitId == item.id,
                          ),
                      typedResults: items,
                    ),
                ];
              },
            );
          },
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
      (ControlUnit, $$ControlUnitsTableReferences),
      ControlUnit,
      PrefetchHooks Function({bool cuCandidateResultsRefs})
    >;
typedef $$CuCandidateResultsTableCreateCompanionBuilder =
    CuCandidateResultsCompanion Function({
      Value<int> id,
      required int controlUnitId,
      required String candidateName,
      Value<int> voteCount,
      Value<int> receivedTimestamp,
      Value<String> messageId,
    });
typedef $$CuCandidateResultsTableUpdateCompanionBuilder =
    CuCandidateResultsCompanion Function({
      Value<int> id,
      Value<int> controlUnitId,
      Value<String> candidateName,
      Value<int> voteCount,
      Value<int> receivedTimestamp,
      Value<String> messageId,
    });

final class $$CuCandidateResultsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $CuCandidateResultsTable,
          CuCandidateResult
        > {
  $$CuCandidateResultsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ControlUnitsTable _controlUnitIdTable(_$AppDatabase db) => db
      .controlUnits
      .createAlias('cu_candidate_results__control_unit_id__control_units__id');

  $$ControlUnitsTableProcessedTableManager get controlUnitId {
    final $_column = $_itemColumn<int>('control_unit_id')!;

    final manager = $$ControlUnitsTableTableManager(
      $_db,
      $_db.controlUnits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_controlUnitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$CuCandidateResultsTableFilterComposer
    extends Composer<_$AppDatabase, $CuCandidateResultsTable> {
  $$CuCandidateResultsTableFilterComposer({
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

  ColumnFilters<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get voteCount => $composableBuilder(
    column: $table.voteCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  $$ControlUnitsTableFilterComposer get controlUnitId {
    final $$ControlUnitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.controlUnitId,
      referencedTable: $db.controlUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ControlUnitsTableFilterComposer(
            $db: $db,
            $table: $db.controlUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CuCandidateResultsTableOrderingComposer
    extends Composer<_$AppDatabase, $CuCandidateResultsTable> {
  $$CuCandidateResultsTableOrderingComposer({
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

  ColumnOrderings<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get voteCount => $composableBuilder(
    column: $table.voteCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  $$ControlUnitsTableOrderingComposer get controlUnitId {
    final $$ControlUnitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.controlUnitId,
      referencedTable: $db.controlUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ControlUnitsTableOrderingComposer(
            $db: $db,
            $table: $db.controlUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CuCandidateResultsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CuCandidateResultsTable> {
  $$CuCandidateResultsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get voteCount =>
      $composableBuilder(column: $table.voteCount, builder: (column) => column);

  GeneratedColumn<int> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => column,
  );

  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  $$ControlUnitsTableAnnotationComposer get controlUnitId {
    final $$ControlUnitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.controlUnitId,
      referencedTable: $db.controlUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ControlUnitsTableAnnotationComposer(
            $db: $db,
            $table: $db.controlUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CuCandidateResultsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CuCandidateResultsTable,
          CuCandidateResult,
          $$CuCandidateResultsTableFilterComposer,
          $$CuCandidateResultsTableOrderingComposer,
          $$CuCandidateResultsTableAnnotationComposer,
          $$CuCandidateResultsTableCreateCompanionBuilder,
          $$CuCandidateResultsTableUpdateCompanionBuilder,
          (CuCandidateResult, $$CuCandidateResultsTableReferences),
          CuCandidateResult,
          PrefetchHooks Function({bool controlUnitId})
        > {
  $$CuCandidateResultsTableTableManager(
    _$AppDatabase db,
    $CuCandidateResultsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CuCandidateResultsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CuCandidateResultsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CuCandidateResultsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> controlUnitId = const Value.absent(),
                Value<String> candidateName = const Value.absent(),
                Value<int> voteCount = const Value.absent(),
                Value<int> receivedTimestamp = const Value.absent(),
                Value<String> messageId = const Value.absent(),
              }) => CuCandidateResultsCompanion(
                id: id,
                controlUnitId: controlUnitId,
                candidateName: candidateName,
                voteCount: voteCount,
                receivedTimestamp: receivedTimestamp,
                messageId: messageId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int controlUnitId,
                required String candidateName,
                Value<int> voteCount = const Value.absent(),
                Value<int> receivedTimestamp = const Value.absent(),
                Value<String> messageId = const Value.absent(),
              }) => CuCandidateResultsCompanion.insert(
                id: id,
                controlUnitId: controlUnitId,
                candidateName: candidateName,
                voteCount: voteCount,
                receivedTimestamp: receivedTimestamp,
                messageId: messageId,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CuCandidateResultsTable, CuCandidateResult>(
                    table,
                  ),
                  $$CuCandidateResultsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({controlUnitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (controlUnitId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.controlUnitId,
                                referencedTable:
                                    $$CuCandidateResultsTableReferences
                                        ._controlUnitIdTable(db),
                                referencedColumn:
                                    $$CuCandidateResultsTableReferences
                                        ._controlUnitIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$CuCandidateResultsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CuCandidateResultsTable,
      CuCandidateResult,
      $$CuCandidateResultsTableFilterComposer,
      $$CuCandidateResultsTableOrderingComposer,
      $$CuCandidateResultsTableAnnotationComposer,
      $$CuCandidateResultsTableCreateCompanionBuilder,
      $$CuCandidateResultsTableUpdateCompanionBuilder,
      (CuCandidateResult, $$CuCandidateResultsTableReferences),
      CuCandidateResult,
      PrefetchHooks Function({bool controlUnitId})
    >;
typedef $$CandidateCumulativeTableCreateCompanionBuilder =
    CandidateCumulativeCompanion Function({
      required String candidateName,
      Value<int> cumulativeVotes,
      Value<int> updatedTimestamp,
      Value<int> rowid,
    });
typedef $$CandidateCumulativeTableUpdateCompanionBuilder =
    CandidateCumulativeCompanion Function({
      Value<String> candidateName,
      Value<int> cumulativeVotes,
      Value<int> updatedTimestamp,
      Value<int> rowid,
    });

class $$CandidateCumulativeTableFilterComposer
    extends Composer<_$AppDatabase, $CandidateCumulativeTable> {
  $$CandidateCumulativeTableFilterComposer({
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

  ColumnFilters<int> get cumulativeVotes => $composableBuilder(
    column: $table.cumulativeVotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CandidateCumulativeTableOrderingComposer
    extends Composer<_$AppDatabase, $CandidateCumulativeTable> {
  $$CandidateCumulativeTableOrderingComposer({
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

  ColumnOrderings<int> get cumulativeVotes => $composableBuilder(
    column: $table.cumulativeVotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CandidateCumulativeTableAnnotationComposer
    extends Composer<_$AppDatabase, $CandidateCumulativeTable> {
  $$CandidateCumulativeTableAnnotationComposer({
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

  GeneratedColumn<int> get cumulativeVotes => $composableBuilder(
    column: $table.cumulativeVotes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedTimestamp => $composableBuilder(
    column: $table.updatedTimestamp,
    builder: (column) => column,
  );
}

class $$CandidateCumulativeTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CandidateCumulativeTable,
          CandidateCumulativeData,
          $$CandidateCumulativeTableFilterComposer,
          $$CandidateCumulativeTableOrderingComposer,
          $$CandidateCumulativeTableAnnotationComposer,
          $$CandidateCumulativeTableCreateCompanionBuilder,
          $$CandidateCumulativeTableUpdateCompanionBuilder,
          (
            CandidateCumulativeData,
            BaseReferences<
              _$AppDatabase,
              $CandidateCumulativeTable,
              CandidateCumulativeData
            >,
          ),
          CandidateCumulativeData,
          PrefetchHooks Function()
        > {
  $$CandidateCumulativeTableTableManager(
    _$AppDatabase db,
    $CandidateCumulativeTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CandidateCumulativeTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CandidateCumulativeTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$CandidateCumulativeTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> candidateName = const Value.absent(),
                Value<int> cumulativeVotes = const Value.absent(),
                Value<int> updatedTimestamp = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CandidateCumulativeCompanion(
                candidateName: candidateName,
                cumulativeVotes: cumulativeVotes,
                updatedTimestamp: updatedTimestamp,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String candidateName,
                Value<int> cumulativeVotes = const Value.absent(),
                Value<int> updatedTimestamp = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CandidateCumulativeCompanion.insert(
                candidateName: candidateName,
                cumulativeVotes: cumulativeVotes,
                updatedTimestamp: updatedTimestamp,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $CandidateCumulativeTable,
                    CandidateCumulativeData
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CandidateCumulativeTable,
                    CandidateCumulativeData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CandidateCumulativeTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CandidateCumulativeTable,
      CandidateCumulativeData,
      $$CandidateCumulativeTableFilterComposer,
      $$CandidateCumulativeTableOrderingComposer,
      $$CandidateCumulativeTableAnnotationComposer,
      $$CandidateCumulativeTableCreateCompanionBuilder,
      $$CandidateCumulativeTableUpdateCompanionBuilder,
      (
        CandidateCumulativeData,
        BaseReferences<
          _$AppDatabase,
          $CandidateCumulativeTable,
          CandidateCumulativeData
        >,
      ),
      CandidateCumulativeData,
      PrefetchHooks Function()
    >;
typedef $$AppStateTableCreateCompanionBuilder =
    AppStateCompanion Function({
      Value<int> id,
      Value<int> pendingRound,
      Value<int> displayedRound,
    });
typedef $$AppStateTableUpdateCompanionBuilder =
    AppStateCompanion Function({
      Value<int> id,
      Value<int> pendingRound,
      Value<int> displayedRound,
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

  ColumnFilters<int> get pendingRound => $composableBuilder(
    column: $table.pendingRound,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get displayedRound => $composableBuilder(
    column: $table.displayedRound,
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

  ColumnOrderings<int> get pendingRound => $composableBuilder(
    column: $table.pendingRound,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get displayedRound => $composableBuilder(
    column: $table.displayedRound,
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

  GeneratedColumn<int> get pendingRound => $composableBuilder(
    column: $table.pendingRound,
    builder: (column) => column,
  );

  GeneratedColumn<int> get displayedRound => $composableBuilder(
    column: $table.displayedRound,
    builder: (column) => column,
  );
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
                Value<int> pendingRound = const Value.absent(),
                Value<int> displayedRound = const Value.absent(),
              }) => AppStateCompanion(
                id: id,
                pendingRound: pendingRound,
                displayedRound: displayedRound,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> pendingRound = const Value.absent(),
                Value<int> displayedRound = const Value.absent(),
              }) => AppStateCompanion.insert(
                id: id,
                pendingRound: pendingRound,
                displayedRound: displayedRound,
              ),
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
typedef $$AuditLogTableCreateCompanionBuilder =
    AuditLogCompanion Function({
      Value<int> id,
      required String auditedTable,
      required String operation,
      required String recordData,
      Value<int> timestamp,
    });
typedef $$AuditLogTableUpdateCompanionBuilder =
    AuditLogCompanion Function({
      Value<int> id,
      Value<String> auditedTable,
      Value<String> operation,
      Value<String> recordData,
      Value<int> timestamp,
    });

class $$AuditLogTableFilterComposer
    extends Composer<_$AppDatabase, $AuditLogTable> {
  $$AuditLogTableFilterComposer({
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

  ColumnFilters<String> get auditedTable => $composableBuilder(
    column: $table.auditedTable,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordData => $composableBuilder(
    column: $table.recordData,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AuditLogTableOrderingComposer
    extends Composer<_$AppDatabase, $AuditLogTable> {
  $$AuditLogTableOrderingComposer({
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

  ColumnOrderings<String> get auditedTable => $composableBuilder(
    column: $table.auditedTable,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordData => $composableBuilder(
    column: $table.recordData,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AuditLogTableAnnotationComposer
    extends Composer<_$AppDatabase, $AuditLogTable> {
  $$AuditLogTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get auditedTable => $composableBuilder(
    column: $table.auditedTable,
    builder: (column) => column,
  );

  GeneratedColumn<String> get operation =>
      $composableBuilder(column: $table.operation, builder: (column) => column);

  GeneratedColumn<String> get recordData => $composableBuilder(
    column: $table.recordData,
    builder: (column) => column,
  );

  GeneratedColumn<int> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);
}

class $$AuditLogTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AuditLogTable,
          AuditLogData,
          $$AuditLogTableFilterComposer,
          $$AuditLogTableOrderingComposer,
          $$AuditLogTableAnnotationComposer,
          $$AuditLogTableCreateCompanionBuilder,
          $$AuditLogTableUpdateCompanionBuilder,
          (
            AuditLogData,
            BaseReferences<_$AppDatabase, $AuditLogTable, AuditLogData>,
          ),
          AuditLogData,
          PrefetchHooks Function()
        > {
  $$AuditLogTableTableManager(_$AppDatabase db, $AuditLogTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AuditLogTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AuditLogTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AuditLogTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> auditedTable = const Value.absent(),
                Value<String> operation = const Value.absent(),
                Value<String> recordData = const Value.absent(),
                Value<int> timestamp = const Value.absent(),
              }) => AuditLogCompanion(
                id: id,
                auditedTable: auditedTable,
                operation: operation,
                recordData: recordData,
                timestamp: timestamp,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String auditedTable,
                required String operation,
                required String recordData,
                Value<int> timestamp = const Value.absent(),
              }) => AuditLogCompanion.insert(
                id: id,
                auditedTable: auditedTable,
                operation: operation,
                recordData: recordData,
                timestamp: timestamp,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AuditLogTable, AuditLogData>(table),
                  BaseReferences<_$AppDatabase, $AuditLogTable, AuditLogData>(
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

typedef $$AuditLogTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AuditLogTable,
      AuditLogData,
      $$AuditLogTableFilterComposer,
      $$AuditLogTableOrderingComposer,
      $$AuditLogTableAnnotationComposer,
      $$AuditLogTableCreateCompanionBuilder,
      $$AuditLogTableUpdateCompanionBuilder,
      (
        AuditLogData,
        BaseReferences<_$AppDatabase, $AuditLogTable, AuditLogData>,
      ),
      AuditLogData,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ControlUnitsTableTableManager get controlUnits =>
      $$ControlUnitsTableTableManager(_db, _db.controlUnits);
  $$CuCandidateResultsTableTableManager get cuCandidateResults =>
      $$CuCandidateResultsTableTableManager(_db, _db.cuCandidateResults);
  $$CandidateCumulativeTableTableManager get candidateCumulative =>
      $$CandidateCumulativeTableTableManager(_db, _db.candidateCumulative);
  $$AppStateTableTableManager get appState =>
      $$AppStateTableTableManager(_db, _db.appState);
  $$AuditLogTableTableManager get auditLog =>
      $$AuditLogTableTableManager(_db, _db.auditLog);
}
