import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'database.g.dart';

// ── 1. control_units ─────────────────────────────────────────────────────────
// Stores the details and current polling information of each Control Unit.
class ControlUnits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get controlUnitIp => text()();
  IntColumn get controlUnitPort => integer().withDefault(const Constant(0))();
  IntColumn get totalCandidates => integer().withDefault(const Constant(0))();
  IntColumn get totalPolledVotes => integer().withDefault(const Constant(0))();
  IntColumn get isConnected => integer().withDefault(const Constant(0))();
  IntColumn get lastConnectedTimestamp =>
      integer().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {controlUnitIp},
  ];
}

// ── 2. cu_candidate_results ──────────────────────────────────────────────────
// Stores the CURRENT/LATEST vote count reported by each CU for each candidate.
// Unique on (control_unit_id, candidate_name) — ONE row per CU+candidate.
// Round number is NOT part of the unique key; updates replace the existing row.
class CuCandidateResults extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get controlUnitId => integer().references(ControlUnits, #id)();
  TextColumn get candidateName => text()();
  IntColumn get voteCount => integer().withDefault(const Constant(0))();
  IntColumn get receivedTimestamp => integer().withDefault(const Constant(0))();
  TextColumn get messageId => text().withDefault(const Constant(''))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {controlUnitId, candidateName},
  ];
}

// ── 3. candidate_cumulative ──────────────────────────────────────────────────
// Stores the total cumulative votes for each candidate across all rounds.
// Updated atomically with cu_candidate_results via delta logic.
class CandidateCumulative extends Table {
  TextColumn get candidateName => text()();
  IntColumn get cumulativeVotes => integer().withDefault(const Constant(0))();
  IntColumn get updatedTimestamp => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {candidateName};
}

// ── 4. app_state ─────────────────────────────────────────────────────────────
// Stores the current round/display state (single row).
class AppState extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get pendingRound => integer().withDefault(const Constant(0))();
  IntColumn get displayedRound => integer().withDefault(const Constant(0))();
}

// ── 5. audit_log ─────────────────────────────────────────────────────────────
// Stores database audit information.
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get auditedTable => text()();
  TextColumn get operation => text()();
  TextColumn get recordData => text()();
  IntColumn get timestamp => integer().withDefault(const Constant(0))();
}

// ─────────────────────────────────────────────────────────────────────────────

@DriftDatabase(
  tables: [
    ControlUnits,
    CuCandidateResults,
    CandidateCumulative,
    AppState,
    AuditLog,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      // Full drop-and-recreate for any old schema version.
      if (from < 5) {
        await customStatement('DROP TABLE IF EXISTS control_unit_results');
        await customStatement('DROP TABLE IF EXISTS cu_candidate_results');
        await customStatement('DROP TABLE IF EXISTS candidate_cumulative');
        await customStatement('DROP TABLE IF EXISTS control_units');
        await customStatement('DROP TABLE IF EXISTS app_state');
        await customStatement('DROP TABLE IF EXISTS audit_log');

        await m.createTable(controlUnits);
        await m.createTable(cuCandidateResults);
        await m.createTable(candidateCumulative);
        await m.createTable(appState);
        await m.createTable(auditLog);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA busy_timeout=5000');
      await customStatement('PRAGMA journal_mode=WAL');
      await customStatement('PRAGMA foreign_keys=ON');
      try {
        await customStatement(
          'ALTER TABLE cu_candidate_results ADD COLUMN message_id TEXT DEFAULT ""',
        );
      } catch (_) {}
    },
  );

  // ── Helpers ───────────────────────────────────────────────────────────────

  static int _nowMs() => DateTime.now().millisecondsSinceEpoch;

  /// Serializes write transactions so concurrent CU updates never contend on
  /// SQLite locks or race on getOrCreateControlUnit.
  Future<void> _writeChain = Future<void>.value();

  Future<T> _withWriteLock<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _writeChain = _writeChain.then((_) async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  // ── App State helpers ──────────────────────────────────────────────────────

  Future<AppStateData> getOrCreateAppState() async {
    final rows = await select(appState).get();
    if (rows.isNotEmpty) return rows.first;
    final newId = await into(appState).insert(
      const AppStateCompanion(pendingRound: Value(0), displayedRound: Value(0)),
    );
    return (await (select(
      appState,
    )..where((t) => t.id.equals(newId))).getSingle());
  }

  Future<void> updateAppState({int? pendingRound, int? displayedRound}) async {
    final state = await getOrCreateAppState();
    await (update(appState)..where((t) => t.id.equals(state.id))).write(
      AppStateCompanion(
        pendingRound: pendingRound != null
            ? Value(pendingRound)
            : const Value.absent(),
        displayedRound: displayedRound != null
            ? Value(displayedRound)
            : const Value.absent(),
      ),
    );
  }

  // ── Control Unit helpers ───────────────────────────────────────────────────

  /// Get or create a control_unit row by IP. Returns the row id.
  Future<int> getOrCreateControlUnit(String cuIp, {int port = 0}) async {
    final existing = await (select(
      controlUnits,
    )..where((t) => t.controlUnitIp.equals(cuIp))).getSingleOrNull();
    if (existing != null) {
      await (update(
        controlUnits,
      )..where((t) => t.id.equals(existing.id))).write(
        ControlUnitsCompanion(
          isConnected: const Value(1),
          lastConnectedTimestamp: Value(_nowMs()),
          controlUnitPort: port > 0 ? Value(port) : const Value.absent(),
        ),
      );
      return existing.id;
    }
    return await into(controlUnits).insert(
      ControlUnitsCompanion(
        controlUnitIp: Value(cuIp),
        controlUnitPort: Value(port),
        isConnected: const Value(1),
        lastConnectedTimestamp: Value(_nowMs()),
      ),
    );
  }

  Future<void> markControlUnitDisconnected(String cuIp) {
    return _withWriteLock(() async {
      await (update(controlUnits)..where((t) => t.controlUnitIp.equals(cuIp)))
          .write(const ControlUnitsCompanion(isConnected: Value(0)));
    });
  }

  // ── Core upsert: CU result + cumulative (atomic) ──────────────────────────

  /// Insert or update a candidate result for a given CU.
  /// Computes delta between old and new vote count and adjusts
  /// candidate_cumulative accordingly — all inside a single transaction.
  Future<void> upsertControlUnitResult({
    required String controlUnitIp,
    required String candidateName,
    required int voteCount,
    DateTime? receivedAt,
    String messageId = '',
  }) {
    final now = receivedAt ?? DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;

    return _withWriteLock(() => transaction(() async {
      // 1. Ensure the CU row exists.
      final cuId = await getOrCreateControlUnit(controlUnitIp);

      // 2. Read existing result to compute delta.
      final existing =
          await (select(cuCandidateResults)..where(
                (t) =>
                    t.controlUnitId.equals(cuId) &
                    t.candidateName.equals(candidateName),
              ))
              .getSingleOrNull();

      final oldVote = existing?.voteCount ?? 0;
      final delta = voteCount - oldVote;

      // If exact same vote count is already recorded for this CU and candidate, nothing to change
      if (existing != null && delta == 0) {
        return;
      }

      // 3. Upsert the cu_candidate_results row.
      try {
        await customInsert(
          'INSERT INTO cu_candidate_results '
          '(control_unit_id, candidate_name, vote_count, received_timestamp, message_id) '
          'VALUES (?, ?, ?, ?, ?) '
          'ON CONFLICT(control_unit_id, candidate_name) DO UPDATE SET '
          'vote_count = excluded.vote_count, '
          'received_timestamp = excluded.received_timestamp, '
          'message_id = excluded.message_id',
          variables: [
            Variable.withInt(cuId),
            Variable.withString(candidateName),
            Variable.withInt(voteCount),
            Variable.withInt(nowMs),
            Variable.withString(messageId),
          ],
        );
      } catch (_) {
        await customInsert(
          'INSERT INTO cu_candidate_results '
          '(control_unit_id, candidate_name, vote_count, received_timestamp) '
          'VALUES (?, ?, ?, ?) '
          'ON CONFLICT(control_unit_id, candidate_name) DO UPDATE SET '
          'vote_count = excluded.vote_count, '
          'received_timestamp = excluded.received_timestamp',
          variables: [
            Variable.withInt(cuId),
            Variable.withString(candidateName),
            Variable.withInt(voteCount),
            Variable.withInt(nowMs),
          ],
        );
      }

      // 4. Update candidate_cumulative by delta.
      if (delta != 0) {
        final cumRow =
            await (select(candidateCumulative)
                  ..where((t) => t.candidateName.equals(candidateName)))
                .getSingleOrNull();

        if (cumRow == null) {
          await into(candidateCumulative).insert(
            CandidateCumulativeCompanion(
              candidateName: Value(candidateName),
              cumulativeVotes: Value(voteCount.clamp(0, 999999999)),
              updatedTimestamp: Value(nowMs),
            ),
          );
        } else {
          final newCumulative = (cumRow.cumulativeVotes + delta)
              .clamp(0, 999999999)
              .toInt();
          await (update(
            candidateCumulative,
          )..where((t) => t.candidateName.equals(candidateName))).write(
            CandidateCumulativeCompanion(
              cumulativeVotes: Value(newCumulative),
              updatedTimestamp: Value(nowMs),
            ),
          );
        }
      }

      // 5. Recalculate & update CU totals.
      await _recalcControlUnitTotals(cuId);

      // 6. Audit log.
      await into(auditLog).insert(
        AuditLogCompanion(
          auditedTable: const Value('cu_candidate_results'),
          operation: Value(existing == null ? 'INSERT' : 'UPDATE'),
          recordData: Value(
            jsonEncode({
              'cu_ip': controlUnitIp,
              'candidate': candidateName,
              'old_vote': oldVote,
              'new_vote': voteCount,
              'delta': delta,
            }),
          ),
          timestamp: Value(nowMs),
        ),
      );
    }));
  }

  Future<void> _recalcControlUnitTotals(int cuId) async {
    final rows = await (select(
      cuCandidateResults,
    )..where((t) => t.controlUnitId.equals(cuId))).get();
    final cu = await (select(
      controlUnits,
    )..where((t) => t.id.equals(cuId))).getSingleOrNull();
    final totalCandidates = rows.length;
    final candidateVotesSum = rows.fold<int>(0, (sum, r) => sum + r.voteCount);
    final currentPolled = cu?.totalPolledVotes ?? 0;
    // Retain explicit header TOTALPOLLED if already set higher than partial candidate sum
    final newPolled = candidateVotesSum > currentPolled
        ? candidateVotesSum
        : currentPolled;

    await (update(controlUnits)..where((t) => t.id.equals(cuId))).write(
      ControlUnitsCompanion(
        totalCandidates: Value(totalCandidates),
        totalPolledVotes: Value(newPolled),
      ),
    );
  }

  // ── Query: results for a CU ordered by receivedTimestamp ─────────────────

  Future<List<CuCandidateResult>> getLatestResultsOrderedByReceived(
    String cuIp,
  ) async {
    final cu = await (select(
      controlUnits,
    )..where((t) => t.controlUnitIp.equals(cuIp))).getSingleOrNull();
    if (cu == null) return [];
    return (select(cuCandidateResults)
          ..where((t) => t.controlUnitId.equals(cu.id))
          ..orderBy([(t) => OrderingTerm.asc(t.receivedTimestamp)]))
        .get();
  }

  // ── Query: cumulative results ──────────────────────────────────────────────

  Future<Map<String, int>> getCumulativeResults() async {
    final rows = await select(candidateCumulative).get();
    return {for (final r in rows) r.candidateName: r.cumulativeVotes};
  }

  // ── Query: all control units ──────────────────────────────────────────────

  Future<List<ControlUnit>> getAllControlUnits() async {
    return select(controlUnits).get();
  }

  // ── Query: all CU candidate results mapped by CU identifier ───────────────

  Future<Map<String, Map<String, int>>> getAllCuCandidateResults() async {
    final cus = await select(controlUnits).get();
    final result = <String, Map<String, int>>{};
    for (final cu in cus) {
      final rows = await (select(
        cuCandidateResults,
      )..where((t) => t.controlUnitId.equals(cu.id))).get();
      result[cu.controlUnitIp] = {
        for (final r in rows) r.candidateName: r.voteCount,
      };
    }
    return result;
  }

  // ── Update CU total polled votes ─────────────────────────────────────────

  Future<void> updateControlUnitTotalPolled(
    String cuIdentifier,
    int totalPolled,
  ) {
    return _withWriteLock(() => transaction(() async {
      final cuId = await getOrCreateControlUnit(cuIdentifier);
      await (update(controlUnits)..where((t) => t.id.equals(cuId))).write(
        ControlUnitsCompanion(
          totalPolledVotes: Value(totalPolled),
          lastConnectedTimestamp: Value(_nowMs()),
        ),
      );
    }));
  }

  // ── Total polled across all recorded CUs ──────────────────────────────────

  Future<int> getTotalPolledVotesAcrossAllCus() async {
    final cus = await select(controlUnits).get();
    return cus.fold<int>(0, (sum, cu) => sum + cu.totalPolledVotes);
  }

  // ── Query: highest stored round (via app_state) ───────────────────────────

  Future<int> getHighestStoredRound() async {
    final state = await getOrCreateAppState();
    return state.pendingRound;
  }

  // ── Query: last stored CU IP (most recently connected) ────────────────────
  /// Returns the controlUnitIp of the control unit that most recently connected
  /// (highest lastConnectedTimestamp). Used on app restart to identify which
  /// CU's data is pending display when the session was closed mid-round.
  Future<String?> getLastStoredCuIp() async {
    final rows =
        await (select(controlUnits)
              ..orderBy([(t) => OrderingTerm.desc(t.lastConnectedTimestamp)])
              ..limit(1))
            .get();
    return rows.isEmpty ? null : rows.first.controlUnitIp;
  }

  // ── Clear results for a CU (reconnect override) ───────────────────────────

  Future<void> clearResultsForCu(String cuIp) {
    return _withWriteLock(() => transaction(() async {
      final cu = await (select(
        controlUnits,
      )..where((t) => t.controlUnitIp.equals(cuIp))).getSingleOrNull();
      if (cu == null) return;

      final existing = await (select(
        cuCandidateResults,
      )..where((t) => t.controlUnitId.equals(cu.id))).get();

      for (final r in existing) {
        final cumRow =
            await (select(candidateCumulative)
                  ..where((t) => t.candidateName.equals(r.candidateName)))
                .getSingleOrNull();
        if (cumRow != null) {
          final newCum = (cumRow.cumulativeVotes - r.voteCount)
              .clamp(0, 999999999)
              .toInt();
          await (update(
            candidateCumulative,
          )..where((t) => t.candidateName.equals(r.candidateName))).write(
            CandidateCumulativeCompanion(
              cumulativeVotes: Value(newCum),
              updatedTimestamp: Value(_nowMs()),
            ),
          );
        }
      }

      await (delete(
        cuCandidateResults,
      )..where((t) => t.controlUnitId.equals(cu.id))).go();

      await (update(controlUnits)..where((t) => t.id.equals(cu.id))).write(
        const ControlUnitsCompanion(
          totalCandidates: Value(0),
          totalPolledVotes: Value(0),
        ),
      );
    }));
  }

  // ── Export ────────────────────────────────────────────────────────────────

  Future<List<ExportDataRow>> getAllDataForExport() async {
    final cus = await select(controlUnits).get();
    final List<ExportDataRow> result = [];
    for (final cu in cus) {
      final rows =
          await (select(cuCandidateResults)
                ..where((t) => t.controlUnitId.equals(cu.id))
                ..orderBy([(t) => OrderingTerm.asc(t.candidateName)]))
              .get();
      for (final r in rows) {
        result.add(
          ExportDataRow(
            id: r.id,
            controlUnitIp: cu.controlUnitIp,
            candidateName: r.candidateName,
            voteCount: r.voteCount,
            receivedTimestamp: DateTime.fromMillisecondsSinceEpoch(
              r.receivedTimestamp,
            ),
          ),
        );
      }
    }
    return result;
  }

  // ── Hard reset ────────────────────────────────────────────────────────────

  Future<void> hardReset() {
    return _withWriteLock(() => transaction(() async {
      await delete(cuCandidateResults).go();
      await delete(candidateCumulative).go();
      await delete(controlUnits).go();
      await delete(appState).go();
      await delete(auditLog).go();

      await into(appState).insert(
        const AppStateCompanion(
          pendingRound: Value(0),
          displayedRound: Value(0),
        ),
      );
      await into(auditLog).insert(
        AuditLogCompanion(
          auditedTable: const Value('all'),
          operation: const Value('HARD_RESET'),
          recordData: const Value('Hard reset performed'),
          timestamp: Value(_nowMs()),
        ),
      );
    }));
  }
}

// ── DB connection ─────────────────────────────────────────────────────────────

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'election_counting.db'));
    return NativeDatabase(file);
  });
}

// ── Export helper class ───────────────────────────────────────────────────────

class ExportDataRow {
  final int id;
  final String controlUnitIp;
  final String candidateName;
  final int voteCount;
  final DateTime receivedTimestamp;

  ExportDataRow({
    required this.id,
    required this.controlUnitIp,
    required this.candidateName,
    required this.voteCount,
    required this.receivedTimestamp,
  });
}
