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

  /// CU label used for UI grouping (e.g. 'CU1'). Keyed to AppConfig.cuIds.
  TextColumn get cuId => text()();

  /// Physical CU serial number from the SLNUM field in each POLLRESULT block.
  /// Used as the true unique device identifier for audit and deduplication.
  TextColumn get cuSlNum => text().withDefault(const Constant(''))();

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
// Every incoming message (POLLRESULT block) from CUs is stored here for
// deduplication, auditability, and replay protection.
class MessageLog extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Unique dedup key: SLNUM|totalPolled|sorted-candidate-votes.
  TextColumn get messageId => text()();
  TextColumn get cuId => text()();
  TextColumn get messageType => text()();

  /// JSON payload of the message for audit purposes.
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
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 6;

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
      await customStatement(
        'CREATE TABLE IF NOT EXISTS cu_serial_results ('
        'sl_num TEXT PRIMARY KEY, '
        'cu_id TEXT NOT NULL DEFAULT \'\', '
        'total_polled INTEGER NOT NULL DEFAULT 0, '
        'votes_json TEXT NOT NULL DEFAULT \'{}\', '
        'updated_timestamp INTEGER NOT NULL DEFAULT 0'
        ')',
      );
    },
  );

  // ── Helpers ───────────────────────────────────────────────────────────────

  static int _nowMs() => DateTime.now().millisecondsSinceEpoch;

  // ── Core transaction: process a full POLLRESULT block ─────────────────────

  /// Process a complete incoming POLLRESULT block atomically, validating by
  /// [slNum] (physical CU serial number).
  ///
  /// - If [slNum] has NOT been received previously, its votes are added to
  ///   `candidate_totals`.
  /// - If [slNum] WAS already received in the past, its stored values are
  ///   overridden with [candidateVotes] and `candidate_totals` is adjusted by
  ///   `(newCount - oldCount)` for every candidate.
  Future<PollCommitResult> processFullPollResult({
    required String cuLabel,
    required String slNum,
    required String dedupKey,
    required Map<String, int> candidateVotes,
    required int totalPolled,
    DateTime? receivedAt,
  }) async {
    final now = receivedAt ?? DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final auditId = '$dedupKey#${now.microsecondsSinceEpoch}';
    var wasOverride = false;
    var previousVotes = <String, int>{};
    var updatedTotals = <String, int>{};

    await transaction(() async {
      // 1. Check whether this serial number has previously been counted.
      final existingSerialRows = await customSelect(
        'SELECT votes_json FROM cu_serial_results WHERE sl_num = ?',
        variables: [Variable.withString(slNum)],
      ).get();

      if (existingSerialRows.isNotEmpty) {
        wasOverride = true;
        final rawJson = existingSerialRows.first.read<String>('votes_json');
        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        previousVotes = {
          for (final e in decoded.entries) e.key: (e.value as num).toInt(),
        };
      }

      // Override or insert the per-serial-number snapshot.
      await customInsert(
        'INSERT INTO cu_serial_results '
        '(sl_num, cu_id, total_polled, votes_json, updated_timestamp) '
        'VALUES (?, ?, ?, ?, ?) '
        'ON CONFLICT(sl_num) DO UPDATE SET '
        'cu_id = excluded.cu_id, '
        'total_polled = excluded.total_polled, '
        'votes_json = excluded.votes_json, '
        'updated_timestamp = excluded.updated_timestamp',
        variables: [
          Variable.withString(slNum),
          Variable.withString(cuLabel),
          Variable.withInt(totalPolled),
          Variable.withString(jsonEncode(candidateVotes)),
          Variable.withInt(nowMs),
        ],
      );

      // Audit every processed block in message_log.
      await customInsert(
        'INSERT OR REPLACE INTO message_log '
        '(message_id, cu_id, message_type, payload, status, received_timestamp, processed_timestamp) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
        variables: [
          Variable.withString(auditId),
          Variable.withString(cuLabel),
          Variable.withString(wasOverride ? 'POLL_OVERRIDE' : 'POLL_RESULT'),
          Variable.withString(
            jsonEncode({
              'slnum': slNum,
              'total_polled': totalPolled,
              'cu_label': cuLabel,
              'override': wasOverride,
              'votes': candidateVotes,
            }),
          ),
          Variable.withString('processed'),
          Variable.withInt(nowMs),
          Variable.withInt(nowMs),
        ],
      );

      // 2. Upsert control_units row with SLNUM and connection info.
      await customInsert(
        'INSERT INTO control_units '
        '(cu_id, cu_sl_num, last_seen_timestamp, is_connected, total_votes) '
        'VALUES (?, ?, ?, 1, ?) '
        'ON CONFLICT(cu_id) DO UPDATE SET '
        'cu_sl_num = excluded.cu_sl_num, '
        'last_seen_timestamp = excluded.last_seen_timestamp, '
        'is_connected = 1, '
        'total_votes = excluded.total_votes',
        variables: [
          Variable.withString(cuLabel),
          Variable.withString(slNum),
          Variable.withInt(nowMs),
          Variable.withInt(totalPolled),
        ],
      );

      // 3. Reset this CU port's current-round counts to 0 before writing the
      // incoming round's candidate counts.
      await customUpdate(
        'UPDATE cu_candidate_counts SET vote_count = 0, updated_timestamp = ? '
        'WHERE cu_id = ?',
        variables: [
          Variable.withInt(nowMs),
          Variable.withString(cuLabel),
        ],
        updates: {cuCandidateCounts},
      );

      for (final entry in candidateVotes.entries) {
        final candName = entry.key;
        final voteCount = entry.value;

        await customInsert(
          'INSERT INTO cu_candidate_counts '
          '(cu_id, candidate_name, vote_count, updated_timestamp) '
          'VALUES (?, ?, ?, ?) '
          'ON CONFLICT(cu_id, candidate_name) DO UPDATE SET '
          'vote_count = excluded.vote_count, '
          'updated_timestamp = excluded.updated_timestamp',
          variables: [
            Variable.withString(cuLabel),
            Variable.withString(candName),
            Variable.withInt(voteCount),
            Variable.withInt(nowMs),
          ],
        );
      }

      // 4. Adjust candidate_totals by (newCount - oldCount) for this serial.
      final allCandidates = <String>{
        ...previousVotes.keys,
        ...candidateVotes.keys,
      };
      for (final candName in allCandidates) {
        final oldCount = previousVotes[candName] ?? 0;
        final newCount = candidateVotes[candName] ?? 0;
        final delta = newCount - oldCount;

        if (candidateVotes.containsKey(candName) || delta != 0) {
          await customInsert(
            'INSERT INTO candidate_totals '
            '(candidate_name, total_votes, updated_timestamp) '
            'VALUES (?, ?, ?) '
            'ON CONFLICT(candidate_name) DO UPDATE SET '
            'total_votes = MAX(0, total_votes + ?), '
            'updated_timestamp = excluded.updated_timestamp',
            variables: [
              Variable.withString(candName),
              Variable.withInt(newCount.clamp(0, 999999999)),
              Variable.withInt(nowMs),
              Variable.withInt(delta),
            ],
          );
        }
      }

      // 5. Update control_units total_candidates count.
      await customUpdate(
        'UPDATE control_units SET total_candidates = ? WHERE cu_id = ?',
        variables: [
          Variable.withInt(candidateVotes.length),
          Variable.withString(cuLabel),
        ],
        updates: {controlUnits},
      );

      // 6. Read authoritative cumulative totals after adjustment.
      final totalRows = await select(candidateTotals).get();
      updatedTotals = {
        for (final r in totalRows) r.candidateName: r.totalVotes,
      };
    });

    return PollCommitResult(
      wasOverride: wasOverride,
      previousVotes: Map.unmodifiable(previousVotes),
      updatedTotals: Map.unmodifiable(updatedTotals),
    );
  }

  // ── CU connection status ───────────────────────────────────────────────────

  Future<void> markCuConnected(
    String cuId, {
    String ip = '',
    int port = 0,
    String slNum = '',
  }) async {
    await customInsert(
      'INSERT INTO control_units '
      '(cu_id, cu_ip, cu_port, cu_sl_num, is_connected, last_seen_timestamp) '
      'VALUES (?, ?, ?, ?, 1, ?) '
      'ON CONFLICT(cu_id) DO UPDATE SET '
      'cu_ip = excluded.cu_ip, '
      'cu_port = excluded.cu_port, '
      // Only overwrite SLNUM if the new value is non-empty.
      'cu_sl_num = CASE WHEN excluded.cu_sl_num != \'\' '
      '  THEN excluded.cu_sl_num ELSE cu_sl_num END, '
      'is_connected = 1, '
      'last_seen_timestamp = excluded.last_seen_timestamp',
      variables: [
        Variable.withString(cuId),
        Variable.withString(ip),
        Variable.withInt(port),
        Variable.withString(slNum),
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

  // ── Query: per-serial-number stored votes ────────────────────────────────

  /// Returns all previously counted serial numbers and their stored vote maps:
  /// `{ slNum: { candidateName: voteCount } }`.
  Future<Map<String, Map<String, int>>> getAllSerialVotes() async {
    final rows = await customSelect(
      'SELECT sl_num, votes_json FROM cu_serial_results',
    ).get();
    final result = <String, Map<String, int>>{};
    for (final row in rows) {
      final slNum = row.read<String>('sl_num');
      final rawJson = row.read<String>('votes_json');
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      result[slNum] = {
        for (final e in decoded.entries) e.key: (e.value as num).toInt(),
      };
    }
    return result;
  }

  // ── Hard reset ────────────────────────────────────────────────────────────

  Future<void> hardReset() async {
    await transaction(() async {
      await delete(cuCandidateCounts).go();
      await delete(candidateTotals).go();
      await delete(messageLog).go();
      await delete(controlUnits).go();
      await delete(appState).go();
      await customStatement('DELETE FROM cu_serial_results');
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

class PollCommitResult {
  final bool wasOverride;
  final Map<String, int> previousVotes;
  final Map<String, int> updatedTotals;

  const PollCommitResult({
    required this.wasOverride,
    required this.previousVotes,
    required this.updatedTotals,
  });
}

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
