import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'database.g.dart';

// Control Unit Results Table
class ControlUnitResults extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get controlUnitIp => text()();
  IntColumn get roundNumber => integer()();
  TextColumn get candidateName => text()();
  IntColumn get voteCount => integer()();
  DateTimeColumn get timestamp => dateTime()();
}

// Audit Table
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get auditedTable => text()();  // Changed from tableName to auditedTable
  TextColumn get operation => text()(); // INSERT, UPDATE, DELETE
  TextColumn get recordData => text()(); // JSON string of the record
  DateTimeColumn get timestamp => dateTime()();
}

@DriftDatabase(tables: [ControlUnitResults, AuditLog])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  // Insert control unit result with audit
  Future<int> insertControlUnitResult(ControlUnitResultsCompanion entry) async {
    return await transaction(() async {
      final id = await into(controlUnitResults).insert(entry);
      
      // Create audit log
      await into(auditLog).insert(
        AuditLogCompanion(
          auditedTable: const Value('control_unit_results'),
          operation: const Value('INSERT'),
          recordData: Value(entry.toString()),
          timestamp: Value(DateTime.now()),
        ),
      );
      
      return id;
    });
  }

  // Reset votes for current round (all control units)
  Future<void> resetCurrentRoundVotes(int roundNumber) async {
    return await transaction(() async {
      // Get all records for the current round
      final recordsToReset = await (select(controlUnitResults)
        ..where((tbl) => tbl.roundNumber.equals(roundNumber)))
        .get();
      
      // Update all records to zero
      for (final record in recordsToReset) {
        await (update(controlUnitResults)
          ..where((tbl) => tbl.id.equals(record.id)))
          .write(ControlUnitResultsCompanion(voteCount: const Value(0)));
        
        // Create audit log
        await into(auditLog).insert(
          AuditLogCompanion(
            auditedTable: const Value('control_unit_results'),
            operation: const Value('UPDATE_RESET'),
            recordData: Value('Reset round $roundNumber - ${record.candidateName} from ${record.voteCount} to 0'),
            timestamp: Value(DateTime.now()),
          ),
        );
      }
    });
  }

  // Reset votes for a specific control unit in current round
  Future<void> resetControlUnitVotes(String controlUnitIp, int roundNumber) async {
    return await transaction(() async {
      // Get all records for the specific control unit in current round
      final recordsToReset = await (select(controlUnitResults)
        ..where((tbl) => 
          tbl.controlUnitIp.equals(controlUnitIp) & 
          tbl.roundNumber.equals(roundNumber)))
        .get();
      
      // Update all records to zero
      for (final record in recordsToReset) {
        await (update(controlUnitResults)
          ..where((tbl) => tbl.id.equals(record.id)))
          .write(ControlUnitResultsCompanion(voteCount: const Value(0)));
        
        // Create audit log
        await into(auditLog).insert(
          AuditLogCompanion(
            auditedTable: const Value('control_unit_results'),
            operation: const Value('UPDATE_RESET_CU'),
            recordData: Value('Reset CU $controlUnitIp round $roundNumber - ${record.candidateName} from ${record.voteCount} to 0'),
            timestamp: Value(DateTime.now()),
          ),
        );
      }
    });
  }

  // Get round-wise aggregated results
  Future<List<RoundWiseResult>> getRoundWiseResults() async {
    final query = selectOnly(controlUnitResults)
      ..addColumns([
        controlUnitResults.roundNumber,
        controlUnitResults.candidateName,
        controlUnitResults.voteCount.sum(),
      ])
      ..groupBy([
        controlUnitResults.roundNumber,
        controlUnitResults.candidateName,
      ])
      ..orderBy([
        OrderingTerm(expression: controlUnitResults.roundNumber),
      ]);

    final results = await query.get();
    
    return results.map((row) {
      return RoundWiseResult(
        roundNumber: row.read(controlUnitResults.roundNumber)!,
        candidateName: row.read(controlUnitResults.candidateName)!,
        totalVotes: row.read(controlUnitResults.voteCount.sum()) ?? 0,
      );
    }).toList();
  }

  // Get total aggregated results (all rounds)
  Future<List<TotalResult>> getTotalResults() async {
    final query = selectOnly(controlUnitResults)
      ..addColumns([
        controlUnitResults.candidateName,
        controlUnitResults.voteCount.sum(),
      ])
      ..groupBy([
        controlUnitResults.candidateName,
      ]);

    final results = await query.get();
    
    return results.map((row) {
      return TotalResult(
        candidateName: row.read(controlUnitResults.candidateName)!,
        totalVotes: row.read(controlUnitResults.voteCount.sum()) ?? 0,
      );
    }).toList();
  }

  // Get latest results for each control unit
  Future<List<ControlUnitResult>> getLatestControlUnitResults() async {
    final subquery = selectOnly(controlUnitResults)
      ..addColumns([
        controlUnitResults.controlUnitIp,
        controlUnitResults.timestamp.max(),
      ])
      ..groupBy([controlUnitResults.controlUnitIp]);

    final latestTimestamps = await subquery.get();
    
    final results = <ControlUnitResult>[];
    
    for (final row in latestTimestamps) {
      final ip = row.read(controlUnitResults.controlUnitIp)!;
      final maxTime = row.read(controlUnitResults.timestamp.max())!;
      
      final query = select(controlUnitResults)
        ..where((tbl) => 
          tbl.controlUnitIp.equals(ip) & 
          tbl.timestamp.equals(maxTime)
        );
      
      final unitResults = await query.get();
      results.addAll(unitResults);
    }
    
    return results;
  }

  // Get all data for export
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

  // Clear all data (for testing)
  Future<void> clearAllData() async {
    await delete(controlUnitResults).go();
    await delete(auditLog).go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'election_counting.db'));
    return NativeDatabase(file);
  });
}

// Helper classes for query results
class RoundWiseResult {
  final int roundNumber;
  final String candidateName;
  final int totalVotes;

  RoundWiseResult({
    required this.roundNumber,
    required this.candidateName,
    required this.totalVotes,
  });
}

class TotalResult {
  final String candidateName;
  final int totalVotes;

  TotalResult({
    required this.candidateName,
    required this.totalVotes,
  });
}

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