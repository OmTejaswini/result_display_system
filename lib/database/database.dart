import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'database.g.dart';

// ── 1. control_units ─────────────────────────────────────────────────────────
// Stores each CU's identity and live connection state.
class ControlUnits extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Unique CU identifier sent by the Raspberry Pi (e.g., 'CU1').
  TextColumn get cuId => text()();
  TextColumn get cuIp => text().withDefault(const Constant(''))();
  IntColumn get cuPort => integer().withDefault(const Constant(0))();
  IntColumn get totalCandidates => integer().withDefault(const Constant(0))();
  IntColumn get totalVotes => integer().withDefault(const Constant(0))();

  /// 1 = connected, 0 = disconnected.
  IntColumn get isConnected => integer().withDefault(const Constant(0))();
  IntColumn get lastSeenTimestamp => integer().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {cuId},
  ];
}

// ── 2. cu_candidate_counts ───────────────────────────────────────────────────
// Latest vote count per CU per candidate. One row per (cu_id, candidate_name).
class CuCandidateCounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get cuId => text()();
  TextColumn get candidateName => text()();
  IntColumn get voteCount => integer().withDefault(const Constant(0))();
  IntColumn get updatedTimestamp => integer().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {cuId, candidateName},
  ];
}

// ── 3. candidate_totals ──────────────────────────────────────────────────────
// Cumulative votes across all 4 CUs for each candidate.
class CandidateTotals extends Table {
  TextColumn get candidateName => text()();
  IntColumn get totalVotes => integer().withDefault(const Constant(0))();
  IntColumn get updatedTimestamp => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {candidateName};
}

// ── 4. message_log ───────────────────────────────────────────────────────────
// Every incoming message from Raspberry Pis is stored here for deduplication,
// auditability, and replay protection.
class MessageLog extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Unique message ID from the sender (UUID or serial+sequence).
  TextColumn get messageId => text()();
  TextColumn get cuId => text()();
  TextColumn get messageType => text()();

  /// Full JSON payload of the message.
  TextColumn get payload => text()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get receivedTimestamp => integer().withDefault(const Constant(0))();
  IntColumn get processedTimestamp =>
      integer().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {messageId},
  ];
}

// ── 5. app_state ─────────────────────────────────────────────────────────────
class AppState extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {key},
  ];
}

// ─────────────────────────────────────────────────────────────────────────────

@DriftDatabase(
  tables: [
    ControlUnits,
    CuCandidateCounts,
    CandidateTotals,
    MessageLog,
    AppState,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      // Full drop-and-recreate for any schema version change.
      await customStatement('DROP TABLE IF EXISTS cu_candidate_results');
      await customStatement('DROP TABLE IF EXISTS candidate_cumulative');
      await customStatement('DROP TABLE IF EXISTS control_units');
      await customStatement('DROP TABLE IF EXISTS cu_candidate_counts');
      await customStatement('DROP TABLE IF EXISTS candidate_totals');
      await customStatement('DROP TABLE IF EXISTS message_log');
      await customStatement('DROP TABLE IF EXISTS app_state');
      await customStatement('DROP TABLE IF EXISTS audit_log');

      await m.createTable(controlUnits);
      await m.createTable(cuCandidateCounts);
      await m.createTable(candidateTotals);
      await m.createTable(messageLog);
      await m.createTable(appState);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA journal_mode=WAL');
      await customStatement('PRAGMA foreign_keys=ON');
      await customStatement('PRAGMA synchronous=NORMAL');
    },
  );

  // ── Helpers ───────────────────────────────────────────────────────────────

  static int _nowMs() => DateTime.now().millisecondsSinceEpoch;

  // ── Deduplication check ────────────────────────────────────────────────────

  /// Returns true if this message has already been processed (dedup).
  Future<bool> isMessageProcessed(String messageId) async {
    final row =
        await (select(messageLog)..where(
              (t) =>
                  t.messageId.equals(messageId) & t.status.equals('processed'),
            ))
            .getSingleOrNull();
    return row != null;
  }

  // ── Core upsert: thread-safe via SQLite transaction ────────────────────────

  /// Process an incoming count update message.
  /// Exactly-once semantics: checks messageId dedup before applying.
  /// Returns true if the message was newly processed, false if duplicate.
  Future<bool> processCandidateCountMessage({
    required String messageId,
    required String cuId,
    required String candidateName,
    required int voteCount,
    DateTime? receivedAt,
  }) async {
    final now = receivedAt ?? DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;

    bool wasNew = false;

    await transaction(() async {
      // 1. Insert into message_log — ON CONFLICT DO NOTHING to detect dups.
      final insertedRows = await customInsert(
        'INSERT OR IGNORE INTO message_log '
        '(message_id, cu_id, message_type, payload, status, received_timestamp) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        variables: [
          Variable.withString(messageId),
          Variable.withString(cuId),
          Variable.withString('COUNT_UPDATE'),
          Variable.withString(
            jsonEncode({
              'cu_id': cuId,
              'candidate': candidateName,
              'vote_count': voteCount,
            }),
          ),
          Variable.withString('pending'),
          Variable.withInt(nowMs),
        ],
      );

      // If 0 rows inserted, this is a duplicate — skip.
      if (insertedRows == 0) return;

      // 2. Ensure CU row exists / update last seen.
      await customInsert(
        'INSERT INTO control_units (cu_id, last_seen_timestamp, is_connected) '
        'VALUES (?, ?, 1) '
        'ON CONFLICT(cu_id) DO UPDATE SET '
        'last_seen_timestamp = excluded.last_seen_timestamp, '
        'is_connected = 1',
        variables: [Variable.withString(cuId), Variable.withInt(nowMs)],
      );

      // 3. Read old count for this CU+candidate to compute delta.
      final existing =
          await (select(cuCandidateCounts)..where(
                (t) =>
                    t.cuId.equals(cuId) & t.candidateName.equals(candidateName),
              ))
              .getSingleOrNull();

      final oldCount = existing?.voteCount ?? 0;
      final delta = voteCount - oldCount;

      // 4. Upsert cu_candidate_counts (one row per CU+candidate).
      await customInsert(
        'INSERT INTO cu_candidate_counts '
        '(cu_id, candidate_name, vote_count, updated_timestamp) '
        'VALUES (?, ?, ?, ?) '
        'ON CONFLICT(cu_id, candidate_name) DO UPDATE SET '
        'vote_count = excluded.vote_count, '
        'updated_timestamp = excluded.updated_timestamp',
        variables: [
          Variable.withString(cuId),
          Variable.withString(candidateName),
          Variable.withInt(voteCount),
          Variable.withInt(nowMs),
        ],
      );

      // 5. Update candidate_totals by delta (atomic increment).
      if (delta != 0) {
        await customInsert(
          'INSERT INTO candidate_totals (candidate_name, total_votes, updated_timestamp) '
          'VALUES (?, ?, ?) '
          'ON CONFLICT(candidate_name) DO UPDATE SET '
          'total_votes = MAX(0, total_votes + ?), '
          'updated_timestamp = excluded.updated_timestamp',
          variables: [
            Variable.withString(candidateName),
            Variable.withInt(voteCount.clamp(0, 999999999)),
            Variable.withInt(nowMs),
            Variable.withInt(delta),
          ],
        );
      }

      // 6. Recalculate CU totals.
      await _recalcCuTotals(cuId);

      // 7. Mark message as processed.
      await customUpdate(
        'UPDATE message_log SET status = ?, processed_timestamp = ? '
        'WHERE message_id = ?',
        variables: [
          Variable.withString('processed'),
          Variable.withInt(nowMs),
          Variable.withString(messageId),
        ],
        updates: {messageLog},
      );

      wasNew = true;
    });

    return wasNew;
  }

  Future<void> _recalcCuTotals(String cuId) async {
    final rows = await (select(
      cuCandidateCounts,
    )..where((t) => t.cuId.equals(cuId))).get();
    final totalVotes = rows.fold<int>(0, (sum, r) => sum + r.voteCount);
    await customUpdate(
      'UPDATE control_units SET total_candidates = ?, total_votes = ? '
      'WHERE cu_id = ?',
      variables: [
        Variable.withInt(rows.length),
        Variable.withInt(totalVotes),
        Variable.withString(cuId),
      ],
      updates: {controlUnits},
    );
  }

  // ── CU connection status ───────────────────────────────────────────────────

  Future<void> markCuConnected(
    String cuId, {
    String ip = '',
    int port = 0,
  }) async {
    await customInsert(
      'INSERT INTO control_units (cu_id, cu_ip, cu_port, is_connected, last_seen_timestamp) '
      'VALUES (?, ?, ?, 1, ?) '
      'ON CONFLICT(cu_id) DO UPDATE SET '
      'cu_ip = excluded.cu_ip, '
      'cu_port = excluded.cu_port, '
      'is_connected = 1, '
      'last_seen_timestamp = excluded.last_seen_timestamp',
      variables: [
        Variable.withString(cuId),
        Variable.withString(ip),
        Variable.withInt(port),
        Variable.withInt(_nowMs()),
      ],
    );
  }

  Future<void> markCuDisconnected(String cuId) async {
    await customUpdate(
      'UPDATE control_units SET is_connected = 0 WHERE cu_id = ?',
      variables: [Variable.withString(cuId)],
      updates: {controlUnits},
    );
  }

  // ── Query: counts for a single CU ─────────────────────────────────────────

  Future<Map<String, int>> getCountsForCu(String cuId) async {
    final rows =
        await (select(cuCandidateCounts)
              ..where((t) => t.cuId.equals(cuId))
              ..orderBy([(t) => OrderingTerm.asc(t.candidateName)]))
            .get();
    return {for (final r in rows) r.candidateName: r.voteCount};
  }

  /// Returns counts for all CUs keyed as { cuId: { candidateName: count } }.
  Future<Map<String, Map<String, int>>> getAllCuCounts() async {
    final rows = await select(cuCandidateCounts).get();
    final result = <String, Map<String, int>>{};
    for (final r in rows) {
      result.putIfAbsent(r.cuId, () => {})[r.candidateName] = r.voteCount;
    }
    return result;
  }

  // ── Query: cumulative totals ───────────────────────────────────────────────

  Future<Map<String, int>> getCandidateTotals() async {
    final rows = await select(candidateTotals).get();
    return {for (final r in rows) r.candidateName: r.totalVotes};
  }

  // ── Query: all control unit rows ──────────────────────────────────────────

  Future<List<ControlUnit>> getAllControlUnits() async {
    return select(controlUnits).get();
  }

  Future<ControlUnit?> getControlUnit(String cuId) async {
    return (select(
      controlUnits,
    )..where((t) => t.cuId.equals(cuId))).getSingleOrNull();
  }

  // ── Stream: watch candidate totals for real-time display ─────────────────

  Stream<Map<String, int>> watchCandidateTotals() {
    return select(candidateTotals).watch().map(
      (rows) => {for (final r in rows) r.candidateName: r.totalVotes},
    );
  }

  Stream<List<CuCandidateCount>> watchCuCounts(String cuId) {
    return (select(cuCandidateCounts)
          ..where((t) => t.cuId.equals(cuId))
          ..orderBy([(t) => OrderingTerm.asc(t.candidateName)]))
        .watch();
  }

  Stream<List<ControlUnit>> watchControlUnits() {
    return select(controlUnits).watch();
  }

  // ── Hard reset ────────────────────────────────────────────────────────────

  Future<void> hardReset() async {
    await transaction(() async {
      await delete(cuCandidateCounts).go();
      await delete(candidateTotals).go();
      await delete(messageLog).go();
      await delete(controlUnits).go();
      await delete(appState).go();
    });
  }

  // ── Export ────────────────────────────────────────────────────────────────

  Future<List<ExportRow>> getAllDataForExport() async {
    final rows = await select(cuCandidateCounts).get();
    return rows
        .map(
          (r) => ExportRow(
            cuId: r.cuId,
            candidateName: r.candidateName,
            voteCount: r.voteCount,
            updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedTimestamp),
          ),
        )
        .toList();
  }
}

// ── DB connection ─────────────────────────────────────────────────────────────

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'election_central.db'));
    return NativeDatabase(file);
  });
}

// ── Export helper ─────────────────────────────────────────────────────────────

class ExportRow {
  final String cuId;
  final String candidateName;
  final int voteCount;
  final DateTime updatedAt;

  ExportRow({
    required this.cuId,
    required this.candidateName,
    required this.voteCount,
    required this.updatedAt,
  });
}
