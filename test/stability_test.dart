import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:result_display_system/app_config.dart';
import 'package:result_display_system/services/camera_service.dart';
import 'package:result_display_system/services/cu_connection_service.dart';
import 'package:result_display_system/utils/stability_logger.dart';
import 'package:result_display_system/widgets/camera_view.dart';

Uint8List _be32Frame(List<int> payload) {
  final len = payload.length;
  return Uint8List.fromList([
    (len >> 24) & 0xFF,
    (len >> 16) & 0xFF,
    (len >> 8) & 0xFF,
    len & 0xFF,
    ...payload,
  ]);
}

final Uint8List _samplePng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

void main() {
  test('StabilityLogger logs without throwing', () {
    expect(
      () => StabilityLogger.log('Test', StateError('test'), StackTrace.current),
      returnsNormally,
    );
  });

  test('CuConnectionService survives abrupt peer reset and oversized non-newline payload', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    int connectionNum = 0;
    final secondDone = Completer<void>();

    server.listen((client) {
      unawaited(client.done.catchError((Object _) {}));
      connectionNum++;
      if (connectionNum == 1) {
        // Immediately destroy socket on connect to test socket.done error handling.
        client.destroy();
      } else {
        client.listen((_) {
          try {
            // Send > 1 MB without newline to exercise overflow protection, then valid line.
            client.add(Uint8List(1100 * 1024)..fillRange(0, 1100 * 1024, 0x41));
            client.write('\nSLNUM,SN-RECOVER\nEND\n');
          } catch (_) {}
        });
      }
    });

    final cu = CuConnectionService(
      cuId: 'CU-01',
      cuIp: '127.0.0.1',
      cuPort: server.port,
      connectTimeout: const Duration(seconds: 2),
      reconnectInterval: const Duration(seconds: 1),
    );

    final events = <CuEvent>[];
    final sub = cu.events.listen((e) {
      events.add(e);
      if (e.type == CuEventType.end && !secondDone.isCompleted) {
        secondDone.complete();
      }
    });

    try {
      cu.start();
      await secondDone.future.timeout(const Duration(seconds: 6));
      expect(events.any((e) => e.slnum == 'SN-RECOVER'), isTrue);
    } finally {
      await sub.cancel();
      await cu.dispose();
      await server.close();
    }
  });

  testWidgets('CameraView handles rapid duplicate/distinct frames and clean disposal', (tester) async {
    final service = CameraService.instance;
    final prevIps = List<String>.from(AppConfig.cameraIps);
    final prevPorts = List<int>.from(AppConfig.cameraPorts);

    ServerSocket? server;
    await tester.runAsync(() async {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server!.listen((client) {
        unawaited(client.done.catchError((Object _) {}));
        client.listen((chunk) {
          if (String.fromCharCodes(chunk).contains('\n')) {
            try {
              for (int i = 0; i < 5; i++) {
                client.add(_be32Frame(_samplePng));
              }
            } catch (_) {}
          }
        });
      });
    });

    AppConfig.cameraIps = ['127.0.0.1'];
    AppConfig.cameraPorts = [server!.port];

    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CameraView(cameraService: service),
          ),
        ),
      );

      final finder = find.byWidgetPredicate(
        (w) => w is RawImage && w.fit == BoxFit.cover,
      );
      for (int i = 0; i < 20; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump();
        if (finder.evaluate().isNotEmpty) break;
      }

      expect(finder, findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
      await tester.runAsync(() async {
        await service.stopConnections();
        await server?.close();
      });
      AppConfig.cameraIps = prevIps;
      AppConfig.cameraPorts = prevPorts;
    }
  });
}
