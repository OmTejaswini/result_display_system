import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:result_display_system/app_config.dart';
import 'package:result_display_system/database/database.dart';
import 'package:result_display_system/screens/counting_screen.dart';
import 'package:result_display_system/services/cu_connection_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppConfig multi-CU edge cases', () {
    test('supports 2 cu_hosts with singular cu_port and ignores empty hosts', () async {
      final prevHosts = List<String>.from(AppConfig.cuHosts);
      final prevPorts = List<int>.from(AppConfig.cuPorts);

      final tempDir = await Directory.systemTemp.createTemp('app_config_2cu_');
      final configFile = File(p.join(tempDir.path, 'config.json'));
      await configFile.writeAsString(
        jsonEncode({
          'cu_hosts': ['127.0.0.1', '127.0.0.2', ''],
          'cu_port': 65499,
        }),
      );

      final prevDir = Directory.current;
      Directory.current = tempDir;

      try {
        await AppConfig.loadExternalConfig();
        expect(AppConfig.cuHosts, ['127.0.0.1', '127.0.0.2']);
        expect(AppConfig.cuPorts, [65499, 65499]);
        expect(AppConfig.cuPortAt(0), 65499);
        expect(AppConfig.cuPortAt(1), 65499);
        expect(AppConfig.cuPortAt(3), 65499);
      } finally {
        Directory.current = prevDir;
        AppConfig.cuHosts = prevHosts;
        AppConfig.cuPorts = prevPorts;
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('CuConnectionService multi-CU', () {
    test('connects to 2 CUs concurrently and parses both streams cleanly', () async {
      final srv1 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final srv2 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);

      void serveCu(ServerSocket srv, String serial, int c1Votes, int c2Votes) {
        srv.listen((client) {
          String buf = '';
          client.listen((chunk) {
            buf += utf8.decode(chunk);
            if (buf.contains('\n')) {
              buf = '';
              client.write(
                'POLLRESULT,RESULT\n'
                'SLNUM,$serial\n'
                'CANDIDATES,2\n'
                'TOTALPOLLED,VOTES-${c1Votes + c2Votes}\n'
                'CAND-1,VOTES-$c1Votes\n'
                'CAND-2,$c2Votes\n'
                'END\n',
              );
            }
          });
        });
      }

      serveCu(srv1, 'SN-CU1', 12, 8);
      serveCu(srv2, 'SN-CU2', 5, 15);

      final cu1 = CuConnectionService(
        cuId: 'CU-01',
        cuIp: '127.0.0.1',
        cuPort: srv1.port,
      );
      final cu2 = CuConnectionService(
        cuId: 'CU-02',
        cuIp: '127.0.0.1',
        cuPort: srv2.port,
      );

      final events1 = <CuEvent>[];
      final events2 = <CuEvent>[];
      final done1 = Completer<void>();
      final done2 = Completer<void>();

      final sub1 = cu1.events.listen((e) {
        events1.add(e);
        if (e.type == CuEventType.end && !done1.isCompleted) {
          done1.complete();
        }
      });
      final sub2 = cu2.events.listen((e) {
        events2.add(e);
        if (e.type == CuEventType.end && !done2.isCompleted) {
          done2.complete();
        }
      });

      try {
        cu1.start();
        cu2.start();

        await Future.wait([
          done1.future.timeout(const Duration(seconds: 5)),
          done2.future.timeout(const Duration(seconds: 5)),
        ]);

        expect(cu1.isConnected, isTrue);
        expect(cu2.isConnected, isTrue);
        expect(
          events1.where((e) => e.slnum != null).map((e) => e.slnum).single,
          'SN-CU1',
        );
        expect(
          events2.where((e) => e.slnum != null).map((e) => e.slnum).single,
          'SN-CU2',
        );

        final c1 = events1.where((e) => e.type == CuEventType.candidate).toList();
        final c2 = events2.where((e) => e.type == CuEventType.candidate).toList();
        expect(c1.map((e) => (e.candKey, e.candVotes)), [('CAND-1', 12), ('CAND-2', 8)]);
        expect(c2.map((e) => (e.candKey, e.candVotes)), [('CAND-1', 5), ('CAND-2', 15)]);
      } finally {
        await sub1.cancel();
        await sub2.cancel();
        await cu1.dispose();
        await cu2.dispose();
        await srv1.close();
        await srv2.close();
      }
    });

    test('retries offline CU quickly via backoff instead of waiting 30s', () async {
      // Reserve an unused port, close it, then rebind after start() fails once.
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = probe.port;
      await probe.close();

      final cu = CuConnectionService(
        cuId: 'CU-01',
        cuIp: '127.0.0.1',
        cuPort: port,
        connectTimeout: const Duration(seconds: 2),
        reconnectInterval: const Duration(seconds: 30),
      );

      final connected = Completer<void>();
      final sub = cu.events.listen((e) {
        if (e.type == CuEventType.connected && !connected.isCompleted) {
          connected.complete();
        }
      });

      ServerSocket? delayedServer;
      try {
        cu.start();
        // Wait briefly so initial connect fails (ECONNREFUSED), then bind server.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        delayedServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);

        await connected.future.timeout(const Duration(seconds: 6));
        expect(cu.isConnected, isTrue);
      } finally {
        await sub.cancel();
        await cu.dispose();
        await delayedServer?.close();
      }
    });

    test('automatically reconnects quickly after disconnect/restart even with 30s reconnectInterval', () async {
      ServerSocket? srv1 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = srv1.port;

      void serve(ServerSocket srv, String serial, int votes, Completer<void> textSeen) {
        srv.listen((client) {
          String buf = '';
          client.listen((chunk) {
            buf += utf8.decode(chunk);
            if (buf.contains('\n')) {
              buf = '';
              if (!textSeen.isCompleted) textSeen.complete();
              client.write(
                'SLNUM,$serial\n'
                'CANDIDATES,1\n'
                'CAND-1,VOTES-$votes\n'
                'END\n',
              );
            }
          });
        });
      }

      final firstText = Completer<void>();
      final firstClientSockets = <Socket>[];
      srv1.listen((client) {
        firstClientSockets.add(client);
        String buf = '';
        client.listen((chunk) {
          buf += utf8.decode(chunk);
          if (buf.contains('\n')) {
            buf = '';
            if (!firstText.isCompleted) firstText.complete();
            client.write('SLNUM,SN-1\nCAND-1,VOTES-5\nEND\n');
          }
        });
      });

      final cu = CuConnectionService(
        cuId: 'CU-01',
        cuIp: '127.0.0.1',
        cuPort: port,
        connectTimeout: const Duration(seconds: 2),
        reconnectInterval: const Duration(seconds: 30),
      );

      final events = <CuEvent>[];
      final firstEnd = Completer<void>();
      final disconnected = Completer<void>();
      final secondEnd = Completer<void>();
      int endCount = 0;

      final sub = cu.events.listen((e) {
        events.add(e);
        if (e.type == CuEventType.end) {
          endCount++;
          if (endCount == 1 && !firstEnd.isCompleted) firstEnd.complete();
          if (endCount == 2 && !secondEnd.isCompleted) secondEnd.complete();
        } else if (e.type == CuEventType.disconnected && !disconnected.isCompleted) {
          disconnected.complete();
        }
      });

      ServerSocket? srv2;
      try {
        cu.start();
        await firstText.future.timeout(const Duration(seconds: 3));
        await firstEnd.future.timeout(const Duration(seconds: 3));

        // Simulate Python app closing / restarting
        for (final s in firstClientSockets) {
          s.destroy();
        }
        await srv1.close();
        srv1 = null;

        await disconnected.future.timeout(const Duration(seconds: 3));
        expect(cu.isConnected, isFalse);

        // Wait briefly while offline, then start the server again
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final secondText = Completer<void>();
        srv2 = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
        serve(srv2, 'SN-2', 9, secondText);

        // Should reconnect automatically in ~2s (not 30s) and receive new data
        await secondText.future.timeout(const Duration(seconds: 5));
        await secondEnd.future.timeout(const Duration(seconds: 5));
        expect(cu.isConnected, isTrue);
        expect(
          events.where((e) => e.slnum != null).map((e) => e.slnum).toList(),
          ['SN-1', 'SN-2'],
        );
      } finally {
        await sub.cancel();
        await cu.dispose();
        await srv1?.close();
        await srv2?.close();
      }
    });

    test('reload tears down existing socket and immediately reconnects', () async {
      final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      int connectCount = 0;
      final secondConnect = Completer<void>();

      srv.listen((client) {
        connectCount++;
        if (connectCount == 2 && !secondConnect.isCompleted) {
          secondConnect.complete();
        }
        client.listen((chunk) {
          if (utf8.decode(chunk).contains('\n')) {
            client.write('SLNUM,SN-R$connectCount\nEND\n');
          }
        });
      });

      final cu = CuConnectionService(
        cuId: 'CU-01',
        cuIp: '127.0.0.1',
        cuPort: srv.port,
      );

      final firstEnd = Completer<void>();
      final sub = cu.events.listen((e) {
        if (e.type == CuEventType.end && !firstEnd.isCompleted) {
          firstEnd.complete();
        }
      });

      try {
        cu.start();
        await firstEnd.future.timeout(const Duration(seconds: 3));
        expect(connectCount, 1);

        await cu.reload();
        await secondConnect.future.timeout(const Duration(seconds: 3));
        expect(connectCount, 2);
        expect(cu.isConnected, isTrue);
      } finally {
        await sub.cancel();
        await cu.dispose();
        await srv.close();
      }
    });
  });

  group('AppDatabase concurrent multi-CU writes', () {
    test('handles concurrent unawaited updates from 2+ CUs without lock errors', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      try {
        final futures = <Future<void>>[];
        for (int cu = 1; cu <= 4; cu++) {
          final cuId = 'SN-CONC-$cu';
          futures.add(db.updateControlUnitTotalPolled(cuId, 100 * cu));
          for (int cand = 1; cand <= 10; cand++) {
            futures.add(
              db.upsertControlUnitResult(
                controlUnitIp: cuId,
                candidateName: 'CAND-$cand',
                voteCount: cu * cand,
                messageId: '$cuId|CAND-$cand|${cu * cand}',
              ),
            );
          }
        }
        await Future.wait(futures);

        final cum = await db.getCumulativeResults();
        // Sum across cu=1..4 is 1+2+3+4 = 10 -> 10 * cand
        for (int cand = 1; cand <= 10; cand++) {
          expect(cum['CAND-$cand'], 10 * cand);
        }
        final cus = await db.getAllControlUnits();
        expect(cus.length, 4);
      } finally {
        await db.close();
      }
    });
  });

  group('CountingScreen multi-CU widget integration', () {
    testWidgets('shows Connected for 2 CUs simultaneously even with <4 configured hosts', (tester) async {
      final prevHosts = List<String>.from(AppConfig.cuHosts);
      final prevPorts = List<int>.from(AppConfig.cuPorts);
      final prevTimeout = AppConfig.cuConnectTimeoutSeconds;
      final prevReconnect = AppConfig.cuReconnectIntervalSeconds;

      ServerSocket? srv1;
      ServerSocket? srv2;
      await tester.runAsync(() async {
        srv1 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        srv2 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);

        void handle(ServerSocket srv, String serial, int votes) {
          srv.listen((client) {
            String buf = '';
            client.listen((chunk) {
              buf += utf8.decode(chunk);
              if (buf.contains('\n')) {
                buf = '';
                client.write(
                  'SLNUM,$serial\n'
                  'CANDIDATES,1\n'
                  'TOTALPOLLED,VOTES-$votes\n'
                  'CAND-1,VOTES-$votes\n'
                  'END\n',
                );
              }
            });
          });
        }

        handle(srv1!, 'CU1-TEST', 40);
        handle(srv2!, 'CU2-TEST', 60);
      });

      // Only 2 hosts configured (previously threw RangeError in CountingScreen!)
      AppConfig.cuHosts = ['127.0.0.1', '127.0.0.1'];
      AppConfig.cuPorts = [srv1!.port, srv2!.port];
      AppConfig.cuConnectTimeoutSeconds = 2;
      AppConfig.cuReconnectIntervalSeconds = 5;

      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      try {
        await tester.pumpWidget(
          const MaterialApp(
            home: CountingScreen(),
          ),
        );

        for (int i = 0; i < 20; i++) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          });
          await tester.pump();
          if (find.text('Connected').evaluate().length == 2 &&
              find.text('ID: CU1-TEST').evaluate().isNotEmpty &&
              find.text('ID: CU2-TEST').evaluate().isNotEmpty) {
            break;
          }
        }

        expect(find.text('LIVE'), findsOneWidget);
        expect(find.text('Connected'), findsNWidgets(2));
        expect(find.text('ID: CU1-TEST'), findsOneWidget);
        expect(find.text('ID: CU2-TEST'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await srv1?.close();
          await srv2?.close();
        });
        AppConfig.cuHosts = prevHosts;
        AppConfig.cuPorts = prevPorts;
        AppConfig.cuConnectTimeoutSeconds = prevTimeout;
        AppConfig.cuReconnectIntervalSeconds = prevReconnect;
      }
    });
  });
}
