// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ControlUnitResultsTable extends ControlUnitResults
    with TableInfo<$ControlUnitResultsTable, ControlUnitResult> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ControlUnitResultsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _roundNumberMeta = const VerificationMeta(
    'roundNumber',
  );
  @override
  late final GeneratedColumn<int> roundNumber = GeneratedColumn<int>(
    'round_number',
    aliasedName,
    false,
    type: DriftSqlType.int,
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
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timestampMeta = const VerificationMeta(
    'timestamp',
  );
  @override
  late final GeneratedColumn<DateTime> timestamp = GeneratedColumn<DateTime>(
    'timestamp',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _receivedTimestampMeta = const VerificationMeta(
    'receivedTimestamp',
  );
  @override
  late final GeneratedColumn<DateTime> receivedTimestamp =
      GeneratedColumn<DateTime>(
        'received_timestamp',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
        defaultValue: currentDateAndTime,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    controlUnitIp,
    roundNumber,
    candidateName,
    voteCount,
    timestamp,
    receivedTimestamp,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'control_unit_results';
  @override
  VerificationContext validateIntegrity(
    Insertable<ControlUnitResult> instance, {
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
    if (data.containsKey('round_number')) {
      context.handle(
        _roundNumberMeta,
        roundNumber.isAcceptableOrUnknown(
          data['round_number']!,
          _roundNumberMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_roundNumberMeta);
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
    } else if (isInserting) {
      context.missing(_voteCountMeta);
    }
    if (data.containsKey('timestamp')) {
      context.handle(
        _timestampMeta,
        timestamp.isAcceptableOrUnknown(data['timestamp']!, _timestampMeta),
      );
    } else if (isInserting) {
      context.missing(_timestampMeta);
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {controlUnitIp, roundNumber, candidateName},
  ];
  @override
  ControlUnitResult map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ControlUnitResult(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      controlUnitIp: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}control_unit_ip'],
      )!,
      roundNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}round_number'],
      )!,
      candidateName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}candidate_name'],
      )!,
      voteCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}vote_count'],
      )!,
      timestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}timestamp'],
      )!,
      receivedTimestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}received_timestamp'],
      )!,
    );
  }

  @override
  $ControlUnitResultsTable createAlias(String alias) {
    return $ControlUnitResultsTable(attachedDatabase, alias);
  }
}

class ControlUnitResult extends DataClass
    implements Insertable<ControlUnitResult> {
  final int id;
  final String controlUnitIp;
  final int roundNumber;
  final String candidateName;
  final int voteCount;
  final DateTime timestamp;
  final DateTime receivedTimestamp;
  const ControlUnitResult({
    required this.id,
    required this.controlUnitIp,
    required this.roundNumber,
    required this.candidateName,
    required this.voteCount,
    required this.timestamp,
    required this.receivedTimestamp,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['control_unit_ip'] = Variable<String>(controlUnitIp);
    map['round_number'] = Variable<int>(roundNumber);
    map['candidate_name'] = Variable<String>(candidateName);
    map['vote_count'] = Variable<int>(voteCount);
    map['timestamp'] = Variable<DateTime>(timestamp);
    map['received_timestamp'] = Variable<DateTime>(receivedTimestamp);
    return map;
  }

  ControlUnitResultsCompanion toCompanion(bool nullToAbsent) {
    return ControlUnitResultsCompanion(
      id: Value(id),
      controlUnitIp: Value(controlUnitIp),
      roundNumber: Value(roundNumber),
      candidateName: Value(candidateName),
      voteCount: Value(voteCount),
      timestamp: Value(timestamp),
      receivedTimestamp: Value(receivedTimestamp),
    );
  }

  factory ControlUnitResult.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ControlUnitResult(
      id: serializer.fromJson<int>(json['id']),
      controlUnitIp: serializer.fromJson<String>(json['controlUnitIp']),
      roundNumber: serializer.fromJson<int>(json['roundNumber']),
      candidateName: serializer.fromJson<String>(json['candidateName']),
      voteCount: serializer.fromJson<int>(json['voteCount']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
      receivedTimestamp: serializer.fromJson<DateTime>(
        json['receivedTimestamp'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'controlUnitIp': serializer.toJson<String>(controlUnitIp),
      'roundNumber': serializer.toJson<int>(roundNumber),
      'candidateName': serializer.toJson<String>(candidateName),
      'voteCount': serializer.toJson<int>(voteCount),
      'timestamp': serializer.toJson<DateTime>(timestamp),
      'receivedTimestamp': serializer.toJson<DateTime>(receivedTimestamp),
    };
  }

  ControlUnitResult copyWith({
    int? id,
    String? controlUnitIp,
    int? roundNumber,
    String? candidateName,
    int? voteCount,
    DateTime? timestamp,
    DateTime? receivedTimestamp,
  }) => ControlUnitResult(
    id: id ?? this.id,
    controlUnitIp: controlUnitIp ?? this.controlUnitIp,
    roundNumber: roundNumber ?? this.roundNumber,
    candidateName: candidateName ?? this.candidateName,
    voteCount: voteCount ?? this.voteCount,
    timestamp: timestamp ?? this.timestamp,
    receivedTimestamp: receivedTimestamp ?? this.receivedTimestamp,
  );
  ControlUnitResult copyWithCompanion(ControlUnitResultsCompanion data) {
    return ControlUnitResult(
      id: data.id.present ? data.id.value : this.id,
      controlUnitIp: data.controlUnitIp.present
          ? data.controlUnitIp.value
          : this.controlUnitIp,
      roundNumber: data.roundNumber.present
          ? data.roundNumber.value
          : this.roundNumber,
      candidateName: data.candidateName.present
          ? data.candidateName.value
          : this.candidateName,
      voteCount: data.voteCount.present ? data.voteCount.value : this.voteCount,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
      receivedTimestamp: data.receivedTimestamp.present
          ? data.receivedTimestamp.value
          : this.receivedTimestamp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ControlUnitResult(')
          ..write('id: $id, ')
          ..write('controlUnitIp: $controlUnitIp, ')
          ..write('roundNumber: $roundNumber, ')
          ..write('candidateName: $candidateName, ')
          ..write('voteCount: $voteCount, ')
          ..write('timestamp: $timestamp, ')
          ..write('receivedTimestamp: $receivedTimestamp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    controlUnitIp,
    roundNumber,
    candidateName,
    voteCount,
    timestamp,
    receivedTimestamp,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ControlUnitResult &&
          other.id == this.id &&
          other.controlUnitIp == this.controlUnitIp &&
          other.roundNumber == this.roundNumber &&
          other.candidateName == this.candidateName &&
          other.voteCount == this.voteCount &&
          other.timestamp == this.timestamp &&
          other.receivedTimestamp == this.receivedTimestamp);
}

class ControlUnitResultsCompanion extends UpdateCompanion<ControlUnitResult> {
  final Value<int> id;
  final Value<String> controlUnitIp;
  final Value<int> roundNumber;
  final Value<String> candidateName;
  final Value<int> voteCount;
  final Value<DateTime> timestamp;
  final Value<DateTime> receivedTimestamp;
  const ControlUnitResultsCompanion({
    this.id = const Value.absent(),
    this.controlUnitIp = const Value.absent(),
    this.roundNumber = const Value.absent(),
    this.candidateName = const Value.absent(),
    this.voteCount = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.receivedTimestamp = const Value.absent(),
  });
  ControlUnitResultsCompanion.insert({
    this.id = const Value.absent(),
    required String controlUnitIp,
    required int roundNumber,
    required String candidateName,
    required int voteCount,
    required DateTime timestamp,
    this.receivedTimestamp = const Value.absent(),
  }) : controlUnitIp = Value(controlUnitIp),
       roundNumber = Value(roundNumber),
       candidateName = Value(candidateName),
       voteCount = Value(voteCount),
       timestamp = Value(timestamp);
  static Insertable<ControlUnitResult> custom({
    Expression<int>? id,
    Expression<String>? controlUnitIp,
    Expression<int>? roundNumber,
    Expression<String>? candidateName,
    Expression<int>? voteCount,
    Expression<DateTime>? timestamp,
    Expression<DateTime>? receivedTimestamp,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (controlUnitIp != null) 'control_unit_ip': controlUnitIp,
      if (roundNumber != null) 'round_number': roundNumber,
      if (candidateName != null) 'candidate_name': candidateName,
      if (voteCount != null) 'vote_count': voteCount,
      if (timestamp != null) 'timestamp': timestamp,
      if (receivedTimestamp != null) 'received_timestamp': receivedTimestamp,
    });
  }

  ControlUnitResultsCompanion copyWith({
    Value<int>? id,
    Value<String>? controlUnitIp,
    Value<int>? roundNumber,
    Value<String>? candidateName,
    Value<int>? voteCount,
    Value<DateTime>? timestamp,
    Value<DateTime>? receivedTimestamp,
  }) {
    return ControlUnitResultsCompanion(
      id: id ?? this.id,
      controlUnitIp: controlUnitIp ?? this.controlUnitIp,
      roundNumber: roundNumber ?? this.roundNumber,
      candidateName: candidateName ?? this.candidateName,
      voteCount: voteCount ?? this.voteCount,
      timestamp: timestamp ?? this.timestamp,
      receivedTimestamp: receivedTimestamp ?? this.receivedTimestamp,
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
    if (roundNumber.present) {
      map['round_number'] = Variable<int>(roundNumber.value);
    }
    if (candidateName.present) {
      map['candidate_name'] = Variable<String>(candidateName.value);
    }
    if (voteCount.present) {
      map['vote_count'] = Variable<int>(voteCount.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<DateTime>(timestamp.value);
    }
    if (receivedTimestamp.present) {
      map['received_timestamp'] = Variable<DateTime>(receivedTimestamp.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ControlUnitResultsCompanion(')
          ..write('id: $id, ')
          ..write('controlUnitIp: $controlUnitIp, ')
          ..write('roundNumber: $roundNumber, ')
          ..write('candidateName: $candidateName, ')
          ..write('voteCount: $voteCount, ')
          ..write('timestamp: $timestamp, ')
          ..write('receivedTimestamp: $receivedTimestamp')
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
  late final GeneratedColumn<DateTime> timestamp = GeneratedColumn<DateTime>(
    'timestamp',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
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
    } else if (isInserting) {
      context.missing(_timestampMeta);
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
        DriftSqlType.dateTime,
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
  final DateTime timestamp;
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
    map['timestamp'] = Variable<DateTime>(timestamp);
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
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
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
      'timestamp': serializer.toJson<DateTime>(timestamp),
    };
  }

  AuditLogData copyWith({
    int? id,
    String? auditedTable,
    String? operation,
    String? recordData,
    DateTime? timestamp,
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
  final Value<DateTime> timestamp;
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
    required DateTime timestamp,
  }) : auditedTable = Value(auditedTable),
       operation = Value(operation),
       recordData = Value(recordData),
       timestamp = Value(timestamp);
  static Insertable<AuditLogData> custom({
    Expression<int>? id,
    Expression<String>? auditedTable,
    Expression<String>? operation,
    Expression<String>? recordData,
    Expression<DateTime>? timestamp,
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
    Value<DateTime>? timestamp,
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
      map['timestamp'] = Variable<DateTime>(timestamp.value);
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
  late final $ControlUnitResultsTable controlUnitResults =
      $ControlUnitResultsTable(this);
  late final $AppStateTable appState = $AppStateTable(this);
  late final $AuditLogTable auditLog = $AuditLogTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    controlUnitResults,
    appState,
    auditLog,
  ];
}

typedef $$ControlUnitResultsTableCreateCompanionBuilder =
    ControlUnitResultsCompanion Function({
      Value<int> id,
      required String controlUnitIp,
      required int roundNumber,
      required String candidateName,
      required int voteCount,
      required DateTime timestamp,
      Value<DateTime> receivedTimestamp,
    });
typedef $$ControlUnitResultsTableUpdateCompanionBuilder =
    ControlUnitResultsCompanion Function({
      Value<int> id,
      Value<String> controlUnitIp,
      Value<int> roundNumber,
      Value<String> candidateName,
      Value<int> voteCount,
      Value<DateTime> timestamp,
      Value<DateTime> receivedTimestamp,
    });

class $$ControlUnitResultsTableFilterComposer
    extends Composer<_$AppDatabase, $ControlUnitResultsTable> {
  $$ControlUnitResultsTableFilterComposer({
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

  ColumnFilters<int> get roundNumber => $composableBuilder(
    column: $table.roundNumber,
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

  ColumnFilters<DateTime> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ControlUnitResultsTableOrderingComposer
    extends Composer<_$AppDatabase, $ControlUnitResultsTable> {
  $$ControlUnitResultsTableOrderingComposer({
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

  ColumnOrderings<int> get roundNumber => $composableBuilder(
    column: $table.roundNumber,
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

  ColumnOrderings<DateTime> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ControlUnitResultsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ControlUnitResultsTable> {
  $$ControlUnitResultsTableAnnotationComposer({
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

  GeneratedColumn<int> get roundNumber => $composableBuilder(
    column: $table.roundNumber,
    builder: (column) => column,
  );

  GeneratedColumn<String> get candidateName => $composableBuilder(
    column: $table.candidateName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get voteCount =>
      $composableBuilder(column: $table.voteCount, builder: (column) => column);

  GeneratedColumn<DateTime> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);

  GeneratedColumn<DateTime> get receivedTimestamp => $composableBuilder(
    column: $table.receivedTimestamp,
    builder: (column) => column,
  );
}

class $$ControlUnitResultsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ControlUnitResultsTable,
          ControlUnitResult,
          $$ControlUnitResultsTableFilterComposer,
          $$ControlUnitResultsTableOrderingComposer,
          $$ControlUnitResultsTableAnnotationComposer,
          $$ControlUnitResultsTableCreateCompanionBuilder,
          $$ControlUnitResultsTableUpdateCompanionBuilder,
          (
            ControlUnitResult,
            BaseReferences<
              _$AppDatabase,
              $ControlUnitResultsTable,
              ControlUnitResult
            >,
          ),
          ControlUnitResult,
          PrefetchHooks Function()
        > {
  $$ControlUnitResultsTableTableManager(
    _$AppDatabase db,
    $ControlUnitResultsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ControlUnitResultsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ControlUnitResultsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ControlUnitResultsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> controlUnitIp = const Value.absent(),
                Value<int> roundNumber = const Value.absent(),
                Value<String> candidateName = const Value.absent(),
                Value<int> voteCount = const Value.absent(),
                Value<DateTime> timestamp = const Value.absent(),
                Value<DateTime> receivedTimestamp = const Value.absent(),
              }) => ControlUnitResultsCompanion(
                id: id,
                controlUnitIp: controlUnitIp,
                roundNumber: roundNumber,
                candidateName: candidateName,
                voteCount: voteCount,
                timestamp: timestamp,
                receivedTimestamp: receivedTimestamp,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String controlUnitIp,
                required int roundNumber,
                required String candidateName,
                required int voteCount,
                required DateTime timestamp,
                Value<DateTime> receivedTimestamp = const Value.absent(),
              }) => ControlUnitResultsCompanion.insert(
                id: id,
                controlUnitIp: controlUnitIp,
                roundNumber: roundNumber,
                candidateName: candidateName,
                voteCount: voteCount,
                timestamp: timestamp,
                receivedTimestamp: receivedTimestamp,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ControlUnitResultsTable, ControlUnitResult>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ControlUnitResultsTable,
                    ControlUnitResult
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ControlUnitResultsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ControlUnitResultsTable,
      ControlUnitResult,
      $$ControlUnitResultsTableFilterComposer,
      $$ControlUnitResultsTableOrderingComposer,
      $$ControlUnitResultsTableAnnotationComposer,
      $$ControlUnitResultsTableCreateCompanionBuilder,
      $$ControlUnitResultsTableUpdateCompanionBuilder,
      (
        ControlUnitResult,
        BaseReferences<
          _$AppDatabase,
          $ControlUnitResultsTable,
          ControlUnitResult
        >,
      ),
      ControlUnitResult,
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
      required DateTime timestamp,
    });
typedef $$AuditLogTableUpdateCompanionBuilder =
    AuditLogCompanion Function({
      Value<int> id,
      Value<String> auditedTable,
      Value<String> operation,
      Value<String> recordData,
      Value<DateTime> timestamp,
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

  ColumnFilters<DateTime> get timestamp => $composableBuilder(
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

  ColumnOrderings<DateTime> get timestamp => $composableBuilder(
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

  GeneratedColumn<DateTime> get timestamp =>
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
                Value<DateTime> timestamp = const Value.absent(),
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
                required DateTime timestamp,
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
  $$ControlUnitResultsTableTableManager get controlUnitResults =>
      $$ControlUnitResultsTableTableManager(_db, _db.controlUnitResults);
  $$AppStateTableTableManager get appState =>
      $$AppStateTableTableManager(_db, _db.appState);
  $$AuditLogTableTableManager get auditLog =>
      $$AuditLogTableTableManager(_db, _db.auditLog);
}
