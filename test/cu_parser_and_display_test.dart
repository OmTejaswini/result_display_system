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
    test('pushes snapshot with cu_data, cu_meta, and cumulative totals', () async {
      final server = WebSocketDisplayServer(port: 0);
      await server.start();

      try {
        // Verify /display1 HTML is served cleanly.
        final client = HttpClient();
        final req = await client.get('127.0.0.1', server.boundPort, '/display1');
        final resp = await req.close();
        expect(resp.statusCode, HttpStatus.ok);
        final html = await utf8.decoder.bind(resp).join();
        expect(html, contains('Election Result Display — Display 1'));
        expect(html, contains('voteKeys.length > 0'));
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
          cuStatus: {'CU1': true, 'CU2': true, 'CU3': false, 'CU4': false},
          totalPolled: 19,
        );

        await Future<void>.delayed(const Duration(milliseconds: 100));
        await sub.cancel();
        await ws.close();

        expect(messages, isNotEmpty);
        final last = messages.last;
        expect(last['type'], 'SNAPSHOT');
        expect(last['total_polled'], 19);
        expect(last['cumulative'], {'CAND-1': 19});
        expect((last['cu_data'] as Map)['CU1'], {'CAND-1': 12});
        expect(
          (last['cu_meta'] as Map)['CU1'],
          ['POLLRESULT,PDT27-07-2S', 'SLNUM,BCUEI411'],
        );
      } finally {
        await server.stop();
      }
    });
  });
}
