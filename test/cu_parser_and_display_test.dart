import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:result_display_system/services/cu_message_parser.dart';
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
}
