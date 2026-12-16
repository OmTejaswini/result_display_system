import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:result_display_system/app_config.dart';
import 'package:result_display_system/services/camera_service.dart';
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

Uint8List _le64Frame(List<int> payload) {
  final len = payload.length;
  return Uint8List.fromList([
    len & 0xFF,
    (len >> 8) & 0xFF,
    (len >> 16) & 0xFF,
    (len >> 24) & 0xFF,
    0,
    0,
    0,
    0,
    ...payload,
  ]);
}

/// Valid 1x1 transparent PNG.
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
  final service = CameraService.instance;

  tearDown(() async {
    await service.stopConnections();
  });

  group('CameraService frame parsing', () {
    test('parses single 4-byte big-endian JPEG frame without looping', () async {
      const key = 'test-cam-single';
      final emitted = <Uint8List>[];
      final sub = service.getImageStream(key).listen(emitted.add);

      final jpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0xFF, 0xD9];
      service.processIncomingBytesForTest(key, _be32Frame(jpeg));

      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));
      expect(emitted.single, equals(Uint8List.fromList(jpeg)));
      expect(service.getLatestFrame(key), equals(Uint8List.fromList(jpeg)));

      await sub.cancel();
    });

    test('reassembles frame split across arbitrary small chunks', () async {
      const key = 'test-cam-split';
      final emitted = <Uint8List>[];
      final sub = service.getImageStream(key).listen(emitted.add);

      final packet = _be32Frame(_samplePng);
      // Split across 1-byte and 3-byte chunks (including inside 4-byte header).
      for (int i = 0; i < packet.length; i += 3) {
        final end = (i + 3).clamp(0, packet.length);
        service.processIncomingBytesForTest(
          key,
          Uint8List.sublistView(packet, i, end),
        );
      }

      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));
      expect(emitted.single, equals(_samplePng));

      await sub.cancel();
    });

    test('coalesces multiple complete frames in one chunk to the latest frame', () async {
      const key = 'test-cam-batch';
      final emitted = <Uint8List>[];
      final sub = service.getImageStream(key).listen(emitted.add);

      final frame1 = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0xFF, 0xD9];
      final frame2 = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x02, 0xFF, 0xD9];
      final combined = Uint8List.fromList([
        ..._be32Frame(frame1),
        ..._be32Frame(frame2),
      ]);

      service.processIncomingBytesForTest(key, combined);

      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));
      expect(emitted.single, equals(Uint8List.fromList(frame2)));

      await sub.cancel();
    });

    test('extracts pickle-wrapped JPEG and strips trailing pickle bytes', () async {
      const key = 'test-cam-pickle';
      final emitted = <Uint8List>[];
      final sub = service.getImageStream(key).listen(emitted.add);

      final innerJpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x11, 0x22, 0xFF, 0xD9];
      final pickled = <int>[
        0x80, 0x04, 0x95, 0x10, 0x00, 0x00, // pickle header
        ...innerJpeg,
        0x94, 0x2E, // trailing pickle opcodes
      ];

      service.processIncomingBytesForTest(key, _be32Frame(pickled));

      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));
      expect(emitted.single, equals(Uint8List.fromList(innerJpeg)));

      await sub.cancel();
    });

    test('supports 8-byte little-endian frame header fallback and recovers from bogus data', () async {
      const key = 'test-cam-le64';
      final emitted = <Uint8List>[];
      final sub = service.getImageStream(key).listen(emitted.add);

      // First send bogus oversized header (> 15 MB) so buffer resets.
      service.processIncomingBytesForTest(
        key,
        Uint8List.fromList([0x7F, 0xFF, 0xFF, 0xFF, 0x01, 0x02, 0x03, 0x04]),
      );
      // Next send a valid 8-byte little-endian frame.
      service.processIncomingBytesForTest(key, _le64Frame(_samplePng));

      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));
      expect(emitted.single, equals(_samplePng));

      await sub.cancel();
    });

    test('streams frames over live TCP socket after sending IMAGE command', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final receivedRequests = <String>[];
      final completer = Completer<void>();

      server.listen((client) {
        final buf = <int>[];
        client.listen((chunk) {
          buf.addAll(chunk);
          final text = String.fromCharCodes(buf);
          if (text.contains('\n')) {
            receivedRequests.add(text.trim());
            client.add(_be32Frame(_samplePng));
            if (!completer.isCompleted) completer.complete();
          }
        });
      });

      final prevIps = List<String>.from(AppConfig.cameraIps);
      final prevPorts = List<int>.from(AppConfig.cameraPorts);

      AppConfig.cameraIps = ['127.0.0.1'];
      AppConfig.cameraPorts = [server.port];

      try {
        final ep = service.getEndpoints().single;
        final frameCompleter = Completer<Uint8List>();
        final sub = service.getImageStream(ep.key).listen((frame) {
          if (!frameCompleter.isCompleted) frameCompleter.complete(frame);
        });

        await service.connectToAllCameras();
        await completer.future.timeout(const Duration(seconds: 3));
        final frame =
            await frameCompleter.future.timeout(const Duration(seconds: 3));

        expect(receivedRequests, equals(['IMAGE']));
        expect(frame, equals(_samplePng));

        await sub.cancel();
      } finally {
        await service.stopConnections();
        await server.close();
        AppConfig.cameraIps = prevIps;
        AppConfig.cameraPorts = prevPorts;
      }
    });
  });

  group('CameraView widget rendering', () {
    testWidgets('decodes and renders incoming PNG frames without hanging', (tester) async {
      final prevIps = List<String>.from(AppConfig.cameraIps);
      final prevPorts = List<int>.from(AppConfig.cameraPorts);

      ServerSocket? server;
      await tester.runAsync(() async {
        server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        server!.listen((client) {
          client.listen((chunk) {
            if (String.fromCharCodes(chunk).contains('\n')) {
              client.add(_be32Frame(_samplePng));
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

        expect(find.text('Cam-01'), findsOneWidget);

        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.byWidgetPredicate(
            (w) => w is RawImage && w.fit == BoxFit.cover,
          ),
          findsOneWidget,
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await service.stopConnections();
          await server?.close();
        });
        AppConfig.cameraIps = prevIps;
        AppConfig.cameraPorts = prevPorts;
      }
    });
  });
}
