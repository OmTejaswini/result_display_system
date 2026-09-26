import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'database.g.dart';

// Control Unit Results Table
// Unique constraint on (controlUnitIp, roundNumber, candidateName) to prevent duplicates.
class ControlUnitResults extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get controlUnitIp => text()();
  IntColumn get roundNumber => integer()();
  TextColumn get candidateName => text()();
  IntColumn get voteCount => integer()();
  DateTimeColumn get timestamp => dateTime()();
  // receivedTimestamp: exact wall-clock time the candidate line was received
  // from the CU. Used to replay results with the same inter-candidate delay.
  DateTimeColumn get receivedTimestamp => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
    {controlUnitIp, roundNumber, candidateName},
  ];
}

// App State Table — persists round display state (single row).
class AppState extends Table {
  IntColumn get id => integer().autoIncrement()();
  // Last round number fully received from CU (stored in DB). 0 = none.
  IntColumn get pendingRound => integer().withDefault(const Constant(0))();
  // Round number currently shown on the display. 0 = nothing shown.
  IntColumn get displayedRound => integer().withDefault(const Constant(0))();
}

// Audit Table
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get auditedTable => text()();
  TextColumn get operation => text()(); // INSERT, UPDATE, DELETE
  TextColumn get recordData => text()(); // JSON string of the record
  DateTimeColumn get timestamp => dateTime()();
}

@DriftDatabase(tables: [ControlUnitResults, AppState, AuditLog])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // v1 -> v2: Add AppState table; recreate control_unit_results.
        await customStatement('DROP TABLE IF EXISTS control_unit_results');
        await m.createTable(controlUnitResults);
        await m.createTable(appState);
      }
      if (from < 3) {
        // v2 -> v3: Add receivedTimestamp column to control_unit_results.
        // Use ALTER TABLE to add the new column with a default value.
        await customStatement(
          'ALTER TABLE control_unit_results '
          'ADD COLUMN received_timestamp INTEGER NOT NULL DEFAULT (strftime(\'%s\',\'now\') * 1000)',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA journal_mode=WAL');
      await customStatement('PRAGMA foreign_keys=ON');
    },
  );

  // ── App State helpers ─────────────────────────────────────────────────────

  /// Returns the single AppState row, creating it if it doesn't exist.
  Future<AppStateData> getOrCreateAppState() async {
    final rows = await select(appState).get();
    if (rows.isNotEmpty) return rows.first;
    final newId = await into(appState).insert(
      const AppStateCompanion(pendingRound: Value(0), displayedRound: Value(0)),
    );
    return (await (select(appState)..where((t) => t.id.equals(newId))).getSingle());
  }

  /// Update persistent round display state fields.
  Future<void> updateAppState({int? pendingRound, int? displayedRound}) async {
    final state = await getOrCreateAppState();
    await (update(appState)..where((t) => t.id.equals(state.id))).write(
      AppStateCompanion(
        pendingRound: pendingRound != null ? Value(pendingRound) : const Value.absent(),
        displayedRound: displayedRound != null ? Value(displayedRound) : const Value.absent(),
      ),
    );
  }

  // ── Upsert control unit result (prevents duplicates) ─────────────────────

  /// Insert or update a candidate result row for a given CU, round, candidate.
  /// [receivedAt] is the wall-clock time the CU line was received; used for
  /// replay timing. Defaults to DateTime.now().
  Future<void> upsertControlUnitResult({
    required String controlUnitIp,
    required int roundNumber,
    required String candidateName,
    required int voteCount,
    DateTime? receivedAt,
  }) async {
    final now = receivedAt ?? DateTime.now();
    await into(controlUnitResults).insertOnConflictUpdate(
      ControlUnitResultsCompanion.insert(
        controlUnitIp: controlUnitIp,
        roundNumber: roundNumber,
        candidateName: candidateName,
        voteCount: voteCount,
        timestamp: now,
        receivedTimestamp: Value(now),
      ),
    );
  }

  /// Delete all results for a given CU + round number.
  /// Used when a CU reconnects to override its previous data for that round.
  Future<void> deleteResultsForCuAndRound({
    required String controlUnitIp,
    required int roundNumber,
  }) async {
    await (delete(controlUnitResults)
      ..where((t) =>
          t.controlUnitIp.equals(controlUnitIp) &
          t.roundNumber.equals(roundNumber)))
      .go();
  }

  // ── Query: results for a specific round ──────────────────────────────────

  Future<List<ControlUnitResult>> getResultsForRound(int roundNumber) async {
    return (select(controlUnitResults)
      ..where((t) => t.roundNumber.equals(roundNumber))
      ..orderBy([(t) => OrderingTerm.asc(t.candidateName)]))
        .get();
  }

  /// Returns results for a round ordered by [receivedTimestamp] ascending.
  /// Used by the display engine to replay results in arrival order.
  Future<List<ControlUnitResult>> getResultsForRoundOrderedByReceived(
      int roundNumber) async {
    return (select(controlUnitResults)
      ..where((t) => t.roundNumber.equals(roundNumber))
      ..orderBy([(t) => OrderingTerm.asc(t.receivedTimestamp)]))
        .get();
  }

  // ── Query: cumulative candidate votes up to and including maxRound ────────

  Future<Map<String, int>> getCumulativeResults(int maxRound) async {
    if (maxRound <= 0) return {};
    final query = selectOnly(controlUnitResults)
      ..addColumns([controlUnitResults.candidateName, controlUnitResults.voteCount.sum()])
      ..where(controlUnitResults.roundNumber.isSmallerOrEqualValue(maxRound))
      ..groupBy([controlUnitResults.candidateName]);

    final rows = await query.get();
    final result = <String, int>{};
    for (final row in rows) {
      final name = row.read(controlUnitResults.candidateName);
      final votes = row.read(controlUnitResults.voteCount.sum()) ?? 0;
      if (name != null) result[name] = votes;
    }
    return result;
  }

  // ── Query: highest round number stored ───────────────────────────────────

  Future<int> getHighestStoredRound() async {
    final query = selectOnly(controlUnitResults)
      ..addColumns([controlUnitResults.roundNumber.max()]);
    final row = await query.getSingleOrNull();
    return row?.read(controlUnitResults.roundNumber.max()) ?? 0;
  }

  // ── Export ───────────────────────────────────────────────────────────────

  Future<List<ExportDataRow>> getAllDataForExport() async {
    final allResults = await (select(controlUnitResults)
      ..orderBy([
        (t) => OrderingTerm(expression: t.roundNumber),
        (t) => OrderingTerm(expression: t.controlUnitIp),
        (t) => OrderingTerm(expression: t.candidateName),
      ]))
      .get();

    return allResults.map((result) {
      return ExportDataRow(
        id: result.id,
        controlUnitIp: result.controlUnitIp,
        roundNumber: result.roundNumber,
        candidateName: result.candidateName,
        voteCount: result.voteCount,
        timestamp: result.timestamp,
      );
    }).toList();
  }

  // ── Hard reset ───────────────────────────────────────────────────────────

  /// Wipe all counting data and reset app state to initial values.
  Future<void> hardReset() async {
    await transaction(() async {
      await delete(controlUnitResults).go();
      await delete(appState).go();
      // Insert a fresh state row
      await into(appState).insert(
        const AppStateCompanion(pendingRound: Value(0), displayedRound: Value(0)),
      );
      await into(auditLog).insert(
        AuditLogCompanion(
          auditedTable: const Value('all'),
          operation: const Value('HARD_RESET'),
          recordData: const Value('Hard reset performed'),
          timestamp: Value(DateTime.now()),
        ),
      );
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'election_counting.db'));
    return NativeDatabase(file);
  });
}

// Helper class for export
class ExportDataRow {
  final int id;
  final String controlUnitIp;
  final int roundNumber;
  final String candidateName;
  final int voteCount;
  final DateTime timestamp;

  ExportDataRow({
    required this.id,
    required this.controlUnitIp,
    required this.roundNumber,
    required this.candidateName,
    required this.voteCount,
    required this.timestamp,
  });
}