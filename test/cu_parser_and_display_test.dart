import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:result_display_system/database/database.dart';
import 'package:result_display_system/services/cu_message_parser.dart';
import 'package:result_display_system/services/data_coordinator.dart';
import 'package:result_display_system/services/websocket_display_server.dart';

void main() {
  group('CuMessageParser', () {
    test('parses block terminated by END,None with PST/PET metadata line', () {
      const block = '''
POLLRESULT,PDT27-07-2S
PST11-17-15,PET11-17-40
SLNUM,BCUEI411
CANDIDATES,16
TOTALPOLLED,VOTES-135
CAND-1,VOTES-12
CAND-2,VOTES-8
CAND-16,VOTES-5
END,None
''';
      final result = CuMessageParser.parse(block);
      expect(result, isNotNull);
      expect(result!.slNum, 'BCUEI411');
      expect(result.pollDateTime, 'PDT27-07-2S');
      expect(result.pollEndTime, 'PST11-17-15,PET11-17-40');
      expect(result.totalCandidates, 16);
      expect(result.totalPolled, 135);
      expect(result.candidateVotes['CAND-1'], 12);
      expect(result.candidateVotes['CAND-2'], 8);
      expect(result.candidateVotes['CAND-16'], 5);
    });

    test('parses block terminated by bare END', () {
      const block = '''
POLLRESULT,PDT27-07-2S PST11-17-15,
PET11-17-40
SLNUM,BCUEI41061
CANDIDATES,2
TOTALPOLLED,VOTES-3
CAND-1,VOTES-1
CAND-2,VOTES-2
END
''';
      final result = CuMessageParser.parse(block);
      expect(result, isNotNull);
      expect(result!.slNum, 'BCUEI41061');
      expect(result.pollEndTime, 'PET11-17-40');
      expect(result.totalPolled, 3);
      expect(result.candidateVotes, {'CAND-1': 1, 'CAND-2': 2});
    });

    test('isEndLine recognizes END and END,None', () {
      expect(CuMessageParser.isEndLine('END'), isTrue);
      expect(CuMessageParser.isEndLine('END,None'), isTrue);
      expect(CuMessageParser.isEndLine('CAND-1,VOTES-0'), isFalse);
    });

    test('parseCandidateLine extracts candidate and vote count', () {
      final entry = CuMessageParser.parseCandidateLine('CAND-12,VOTES-42');
      expect(entry, isNotNull);
      expect(entry!.key, 'CAND-12');
      expect(entry.value, 42);
      expect(CuMessageParser.parseCandidateLine('SLNUM,BCUEI411'), isNull);
    });
  });

  group('WebSocketDisplayServer', () {
    test(
      'pushes snapshot with cu_data, cu_meta, and cumulative totals',
      () async {
        final server = WebSocketDisplayServer(port: 0);
        await server.start();

        try {
          // Verify /display1 and /display2 HTML columns and CU panel rendering.
          final client = HttpClient();
          final req1 = await client.get(
            '127.0.0.1',
            server.boundPort,
            '/display1',
          );
          final resp1 = await req1.close();
          expect(resp1.statusCode, HttpStatus.ok);
          final html1 = await utf8.decoder.bind(resp1).join();
          expect(html1, contains('Election Result Display — Display 1'));
          expect(html1, contains('<th class="num cu-col-a">CU1</th>'));
          expect(html1, contains('<th class="num cu-col-b">CU2</th>'));
          expect(html1, contains('<th class="num cum-col">Cumulative</th>'));
          expect(html1, contains('cu-meta-line'));
          expect(html1, contains('cu-current-view'));
          expect(html1, contains('id="cuA-meta"'));
          expect(html1, contains('id="cuA-current"'));
          expect(html1, contains(r'body.split(/[\s,]+/)'));
          expect(html1, isNot(contains("label: 'Poll'")));
          expect(html1, isNot(contains("label: 'PST'")));
          expect(html1, isNot(contains("label: 'PET'")));
          expect(html1, contains('font-size: clamp(20px, 2.2vw, 30px)'));

          final req2 = await client.get(
            '127.0.0.1',
            server.boundPort,
            '/display2',
          );
          final resp2 = await req2.close();
          expect(resp2.statusCode, HttpStatus.ok);
          final html2 = await utf8.decoder.bind(resp2).join();
          expect(html2, contains('Election Result Display — Display 2'));
          expect(html2, contains('<th class="num cu-col-a">CU3</th>'));
          expect(html2, contains('<th class="num cu-col-b">CU4</th>'));
          expect(html2, contains('<th class="num cum-col">Cumulative</th>'));
          client.close();

          final ws = await WebSocket.connect(
            'ws://127.0.0.1:${server.boundPort}/ws/display1',
          );
          final messages = <Map<String, dynamic>>[];
          final sub = ws.listen((data) {
            messages.add(jsonDecode(data as String) as Map<String, dynamic>);
          });

          server.pushUpdate(
            cumulative: {'CAND-1': 19},
            candidateNames: ['CAND-1'],
            cuData: {
              'CU1': {'CAND-1': 12},
              'CU2': {'CAND-1': 7},
              'CU3': {},
              'CU4': {},
            },
            cuMeta: {
              'CU1': ['POLLRESULT,PDT27-07-2S', 'SLNUM,BCUEI411'],
            },
            cuCurrentCandidate: {
              'CU1': {'name': 'CAND-1', 'votes': 12},
            },
            cuCompleted: {'CU1': false, 'CU2': true},
            cuStatus: {'CU1': true, 'CU2': true, 'CU3': false, 'CU4': false},
            totalPolled: 19,
          );

          await Future<void>.delayed(const Duration(milliseconds: 100));

          expect(messages, isNotEmpty);
          final streaming = messages.last;
          expect(streaming['type'], 'SNAPSHOT');
          expect(streaming['total_polled'], 19);
          expect(streaming['cumulative'], {'CAND-1': 19});
          expect((streaming['cu_data'] as Map)['CU1'], {'CAND-1': 12});
          expect((streaming['cu_meta'] as Map)['CU1'], [
            'POLLRESULT,PDT27-07-2S',
            'SLNUM,BCUEI411',
          ]);
          expect((streaming['cu_current_candidate'] as Map)['CU1'], {
            'name': 'CAND-1',
            'votes': 12,
          });
          expect((streaming['cu_completed'] as Map)['CU1'], isFalse);
          expect((streaming['cu_completed'] as Map)['CU2'], isTrue);

          // Simulate END received for CU1 -> transitions to table mode.
          server.pushUpdate(
            cumulative: {'CAND-1': 19},
            candidateNames: ['CAND-1'],
            cuData: {
              'CU1': {'CAND-1': 12},
              'CU2': {'CAND-1': 7},
              'CU3': {},
              'CU4': {},
            },
            cuMeta: {
              'CU1': ['POLLRESULT,PDT27-07-2S', 'SLNUM,BCUEI411'],
            },
            cuCurrentCandidate: const {},
            cuCompleted: {'CU1': true, 'CU2': true},
            cuStatus: {'CU1': true, 'CU2': true, 'CU3': false, 'CU4': false},
            totalPolled: 19,
          );

          await Future<void>.delayed(const Duration(milliseconds: 100));
          await sub.cancel();
          await ws.close();

          final completed = messages.last;
          expect((completed['cu_completed'] as Map)['CU1'], isTrue);
          expect(
            (completed['cu_current_candidate'] as Map).containsKey('CU1'),
            isFalse,
          );
        } finally {
          await server.stop();
        }
      },
    );
  });

  group('Multi-round persistence and cumulative retention', () {
    test(
      'resets CU columns to 0 on new round, retains cumulative in memory & DB, and restores on restart',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        final coordinator = DataCoordinator(database: db);

        try {
          // Round 1: CU1 & CU2 commit blocks to DB and coordinator.
          const r1Cu1Block = '''
POLLRESULT,PDT27-07-2S
PST11-17-15,PET11-17-40
SLNUM,BCUEI411
CANDIDATES,2
TOTALPOLLED,VOTES-20
CAND-1,VOTES-12
CAND-2,VOTES-8
END,None
''';
          const r1Cu2Block = '''
POLLRESULT,PDT27-07-2S
PST11-17-15,PET11-17-40
SLNUM,BCUEI412
CANDIDATES,2
TOTALPOLLED,VOTES-20
CAND-1,VOTES-7
CAND-2,VOTES-13
END,None
''';
          final r1Cu1 = CuMessageParser.parse(r1Cu1Block)!;
          final r1Cu2 = CuMessageParser.parse(r1Cu2Block)!;

          final r1Cu1Commit = await db.processFullPollResult(
            cuLabel: 'CU1',
            slNum: r1Cu1.slNum,
            dedupKey: r1Cu1.dedupKey,
            candidateVotes: r1Cu1.candidateVotes,
            totalPolled: r1Cu1.totalPolled,
          );
          expect(r1Cu1Commit.wasOverride, isFalse);
          await coordinator.handleCuDataForTest('CU1', r1Cu1, r1Cu1Commit);

          final r1Cu2Commit = await db.processFullPollResult(
            cuLabel: 'CU2',
            slNum: r1Cu2.slNum,
            dedupKey: r1Cu2.dedupKey,
            candidateVotes: r1Cu2.candidateVotes,
            totalPolled: r1Cu2.totalPolled,
          );
          expect(r1Cu2Commit.wasOverride, isFalse);
          await coordinator.handleCuDataForTest('CU2', r1Cu2, r1Cu2Commit);

          expect(coordinator.candidateTotals, {'CAND-1': 19, 'CAND-2': 21});
          expect(coordinator.cuCounts['CU1'], {'CAND-1': 12, 'CAND-2': 8});
          expect(coordinator.cuCounts['CU2'], {'CAND-1': 7, 'CAND-2': 13});

          // Round 2 starts on CU1 & CU2: CU columns reset to 0 while cumulative stays 19 / 21.
          coordinator.handleMetaLineForTest('CU1', 'POLLRESULT,PDT27-07-2S');
          coordinator.handleMetaLineForTest('CU2', 'POLLRESULT,PDT27-07-2S');

          expect(coordinator.cuCounts['CU1'], {'CAND-1': 0, 'CAND-2': 0});
          expect(coordinator.cuCounts['CU2'], {'CAND-1': 0, 'CAND-2': 0});
          expect(coordinator.candidateTotals, {'CAND-1': 19, 'CAND-2': 21});
          expect(coordinator.cuCompleted['CU1'], isFalse);

          // Live candidate line arrives on CU1: adds to cumulative without losing Round 1.
          coordinator.handleCandidateLineForTest('CU1', 'CAND-1', 5);
          expect(coordinator.cuCounts['CU1'], {'CAND-1': 5, 'CAND-2': 0});
          expect(coordinator.candidateTotals, {'CAND-1': 24, 'CAND-2': 21});
          expect(coordinator.cuCurrentCandidate['CU1'], {
            'name': 'CAND-1',
            'votes': 5,
          });

          // Complete Round 2 on CU1 in DB and coordinator.
          const r2Cu1Block = '''
POLLRESULT,PDT27-07-2S
PST11-17-15,PET11-17-40
SLNUM,BCUEI421
CANDIDATES,2
TOTALPOLLED,VOTES-7
CAND-1,VOTES-5
CAND-2,VOTES-2
END,None
''';
          final r2Cu1 = CuMessageParser.parse(r2Cu1Block)!;
          final r2Cu1Commit = await db.processFullPollResult(
            cuLabel: 'CU1',
            slNum: r2Cu1.slNum,
            dedupKey: r2Cu1.dedupKey,
            candidateVotes: r2Cu1.candidateVotes,
            totalPolled: r2Cu1.totalPolled,
          );
          expect(r2Cu1Commit.wasOverride, isFalse);
          await coordinator.handleCuDataForTest('CU1', r2Cu1, r2Cu1Commit);

          expect(coordinator.cuCounts['CU1'], {'CAND-1': 5, 'CAND-2': 2});
          expect(coordinator.candidateTotals, {'CAND-1': 24, 'CAND-2': 23});
          expect(await db.getCandidateTotals(), {'CAND-1': 24, 'CAND-2': 23});
          expect((await db.getAllCuCounts())['CU1'], {'CAND-1': 5, 'CAND-2': 2});

          // Simulate application restart with a fresh DataCoordinator on the same DB.
          final restartedCoordinator = DataCoordinator(database: db);
          await restartedCoordinator.loadPersistedStateForTest();

          expect(restartedCoordinator.candidateNames, ['CAND-1', 'CAND-2']);
          expect(restartedCoordinator.candidateTotals, {
            'CAND-1': 24,
            'CAND-2': 23,
          });
          expect(restartedCoordinator.cuCounts['CU1'], {'CAND-1': 5, 'CAND-2': 2});
          expect(restartedCoordinator.cuCounts['CU2'], {
            'CAND-1': 7,
            'CAND-2': 13,
          });
          expect(restartedCoordinator.cuCompleted['CU1'], isTrue);
          expect(restartedCoordinator.cuCompleted['CU2'], isTrue);
          expect(restartedCoordinator.cuMeta['CU1'], ['SLNUM,BCUEI421']);

          // Now re-send previously counted serial BCUEI411 (was 12, 8) with:
          // (a) identical counts -> override is a no-op on totals (24, 23).
          final sameRepeatCommit = await db.processFullPollResult(
            cuLabel: 'CU1',
            slNum: r1Cu1.slNum,
            dedupKey: r1Cu1.dedupKey,
            candidateVotes: r1Cu1.candidateVotes,
            totalPolled: r1Cu1.totalPolled,
          );
          expect(sameRepeatCommit.wasOverride, isTrue);
          expect(sameRepeatCommit.updatedTotals, {'CAND-1': 24, 'CAND-2': 23});
          await restartedCoordinator.handleCuDataForTest(
            'CU1',
            r1Cu1,
            sameRepeatCommit,
          );
          expect(restartedCoordinator.candidateTotals, {
            'CAND-1': 24,
            'CAND-2': 23,
          });

          // (b) updated counts for BCUEI411 (15, 6 instead of 12, 8) ->
          // streams delta (+3, -2), overrides stored serial values, and adjusts
          // totals to (27, 21) in both memory and DB.
          restartedCoordinator.handleMetaLineForTest(
            'CU1',
            'POLLRESULT,PDT27-07-2S',
          );
          restartedCoordinator.handleMetaLineForTest('CU1', 'SLNUM,BCUEI411');
          restartedCoordinator.handleCandidateLineForTest('CU1', 'CAND-1', 15);
          expect(restartedCoordinator.candidateTotals['CAND-1'], 27);

          const updatedBc411Block = '''
POLLRESULT,PDT27-07-2S
PST11-17-15,PET11-17-40
SLNUM,BCUEI411
CANDIDATES,2
TOTALPOLLED,VOTES-21
CAND-1,VOTES-15
CAND-2,VOTES-6
END,None
''';
          final updatedBc411 = CuMessageParser.parse(updatedBc411Block)!;
          final overrideCommit = await db.processFullPollResult(
            cuLabel: 'CU1',
            slNum: updatedBc411.slNum,
            dedupKey: updatedBc411.dedupKey,
            candidateVotes: updatedBc411.candidateVotes,
            totalPolled: updatedBc411.totalPolled,
          );
          expect(overrideCommit.wasOverride, isTrue);
          expect(overrideCommit.previousVotes, {'CAND-1': 12, 'CAND-2': 8});
          expect(overrideCommit.updatedTotals, {'CAND-1': 27, 'CAND-2': 21});
          await restartedCoordinator.handleCuDataForTest(
            'CU1',
            updatedBc411,
            overrideCommit,
          );

          expect(restartedCoordinator.candidateTotals, {
            'CAND-1': 27,
            'CAND-2': 21,
          });
          expect(restartedCoordinator.cuCounts['CU1'], {
            'CAND-1': 15,
            'CAND-2': 6,
          });
          expect(await db.getCandidateTotals(), {'CAND-1': 27, 'CAND-2': 21});
          expect((await db.getAllSerialVotes())['BCUEI411'], {
            'CAND-1': 15,
            'CAND-2': 6,
          });
        } finally {
          await db.close();
        }
      },
    );
  });
}
