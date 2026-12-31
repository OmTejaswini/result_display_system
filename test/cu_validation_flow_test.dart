import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:result_display_system/app_config.dart';
import 'package:result_display_system/screens/counting_screen.dart';
import 'package:result_display_system/screens/mode_selection_screen.dart';
import 'package:result_display_system/services/cu_ids_storage_service.dart';
import 'package:result_display_system/windows/counting_window.dart';

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxTries = 60,
}) async {
  for (int i = 0; i < maxTries; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await tester.pump();
    if (condition()) return;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<String> tenCuIds = List.generate(
    10,
    (i) => 'CU-AUTH-${(i + 1).toString().padLeft(2, '0')}',
  );

  group('CuIdsStorageService persistence', () {
    test(
      'persists 10 CU IDs across simulated restarts and clears them on clearCuIds',
      () async {
        final Directory tempDir = await Directory.systemTemp.createTemp(
          'cu_ids_storage_test_',
        );
        CuIdsStorageService.instance.resetForTest(clearDirectoryProvider: true);
        CuIdsStorageService.instance.directoryProviderForTest = () async =>
            tempDir;

        try {
          expect(await CuIdsStorageService.instance.loadCuIds(), isEmpty);

          await CuIdsStorageService.instance.saveCuIds(tenCuIds);
          expect(CuIdsStorageService.instance.cachedCuIds, equals(tenCuIds));

          // Simulate app restart by clearing only in-memory cache
          CuIdsStorageService.instance.resetForTest();
          expect(CuIdsStorageService.instance.cachedCuIds, isEmpty);

          final reloaded = await CuIdsStorageService.instance.loadCuIds();
          expect(reloaded, equals(tenCuIds));

          // Simulate Hard Reset clearing persisted CU IDs
          await CuIdsStorageService.instance.clearCuIds();
          CuIdsStorageService.instance.resetForTest();
          expect(await CuIdsStorageService.instance.loadCuIds(), isEmpty);
        } finally {
          CuIdsStorageService.instance.resetForTest(
            clearDirectoryProvider: true,
          );
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );
  });

  group('ModeSelectionScreen 10 CU ID settings & start flow', () {
    testWidgets(
      'opens 10-CU-ID dialog on first-time Start when unconfigured, validates entries, saves, and navigates',
      (tester) async {
        final prevHosts = List<String>.from(AppConfig.cuHosts);
        final prevPorts = List<int>.from(AppConfig.cuPorts);
        final prevTimeout = AppConfig.cuConnectTimeoutSeconds;
        final prevReconnect = AppConfig.cuReconnectIntervalSeconds;

        CuIdsStorageService.instance.resetForTest(clearDirectoryProvider: true);

        // Point CountingScreen at unused localhost ports so it doesn't touch real devices
        AppConfig.cuHosts = ['127.0.0.1', '127.0.0.1', '127.0.0.1', '127.0.0.1'];
        AppConfig.cuPorts = [1, 2, 3, 4];
        AppConfig.cuConnectTimeoutSeconds = 1;
        AppConfig.cuReconnectIntervalSeconds = 10;

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          CuIdsStorageService.instance.resetForTest(
            clearDirectoryProvider: true,
          );
          AppConfig.cuHosts = prevHosts;
          AppConfig.cuPorts = prevPorts;
          AppConfig.cuConnectTimeoutSeconds = prevTimeout;
          AppConfig.cuReconnectIntervalSeconds = prevReconnect;
        });

        await tester.pumpWidget(const MaterialApp(home: ModeSelectionScreen()));
        await _pumpUntil(
          tester,
          () => find.text('Not Set').evaluate().isNotEmpty,
        );

        expect(find.byKey(const ValueKey('cu_settings_button')), findsOneWidget);
        expect(find.text('Not Set'), findsOneWidget);

        // First launch without saved IDs: clicking Start opens the 10 CU IDs dialog
        await tester.tap(find.text('Start'));
        await _pumpUntil(
          tester,
          () => find.text('Enter 10 Control Unit IDs').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(find.text('Enter 10 Control Unit IDs'), findsOneWidget);
        expect(find.text('Save & Start'), findsOneWidget);
        expect(find.byType(CountingWindow), findsNothing);

        // Submitting empty fields stays on dialog and displays validation error
        await tester.tap(find.text('Save & Start'));
        await tester.pump();
        expect(find.text('Enter 10 Control Unit IDs'), findsOneWidget);
        expect(find.textContaining('Please enter all 10 CU IDs'), findsOneWidget);

        // Enter duplicate IDs in fields 1 and 2
        await tester.enterText(
          find.byKey(const ValueKey('cu_id_input_1')),
          'DUP-CU-1',
        );
        await tester.enterText(
          find.byKey(const ValueKey('cu_id_input_2')),
          'dup-cu-1',
        );
        await tester.pump();
        expect(find.text('Duplicate CU ID'), findsNWidgets(2));

        // Cancel closes dialog without navigating
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Enter 10 Control Unit IDs'), findsNothing);
        expect(find.byType(CountingWindow), findsNothing);

        // Reopen via Start and fill all 10 unique CU IDs
        await tester.tap(find.text('Start'));
        await tester.pumpAndSettle();
        for (int i = 0; i < 10; i++) {
          await tester.enterText(
            find.byKey(ValueKey('cu_id_input_${i + 1}')),
            tenCuIds[i],
          );
        }
        await tester.pump();
        expect(find.text('10 / 10'), findsOneWidget);

        // Save & Start -> stores IDs, navigates to CountingWindow & renders 10 CU IDs in footer
        await tester.tap(find.text('Save & Start'));
        await _pumpUntil(
          tester,
          () => find.byType(CountingWindow).evaluate().isNotEmpty,
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(CountingWindow), findsOneWidget);
        expect(CuIdsStorageService.instance.cachedCuIds, equals(tenCuIds));
        expect(find.text('REGISTERED CUs'), findsOneWidget);
        for (final id in tenCuIds) {
          expect(find.text(id), findsOneWidget);
        }

        // Clean unmount and let 1s socket connect timeouts drain
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets(
      'top-right Settings button saves, pre-populates across restarts for editing, lets Start go directly to counting, and resets on Hard Reset',
      (tester) async {
        final prevHosts = List<String>.from(AppConfig.cuHosts);
        final prevPorts = List<int>.from(AppConfig.cuPorts);
        final prevTimeout = AppConfig.cuConnectTimeoutSeconds;
        final prevReconnect = AppConfig.cuReconnectIntervalSeconds;

        late Directory tempDir;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp(
            'cu_ids_widget_restart_',
          );
        });

        CuIdsStorageService.instance.resetForTest(clearDirectoryProvider: true);
        CuIdsStorageService.instance.directoryProviderForTest = () async =>
            tempDir;

        AppConfig.cuHosts = ['127.0.0.1', '127.0.0.1', '127.0.0.1', '127.0.0.1'];
        AppConfig.cuPorts = [1, 2, 3, 4];
        AppConfig.cuConnectTimeoutSeconds = 1;
        AppConfig.cuReconnectIntervalSeconds = 10;

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;

        try {
          await tester.pumpWidget(
            const MaterialApp(home: ModeSelectionScreen()),
          );
          await _pumpUntil(tester, () => find.text('Not Set').evaluate().isNotEmpty);
          expect(find.text('Not Set'), findsOneWidget);

          // Open Settings from top-right on first launch
          await tester.tap(find.byKey(const ValueKey('cu_settings_button')));
          await tester.pumpAndSettle();

          expect(find.text('Enter 10 Control Unit IDs'), findsOneWidget);
          expect(find.text('Save CU IDs'), findsOneWidget);

          for (int i = 0; i < 10; i++) {
            await tester.enterText(
              find.byKey(ValueKey('cu_id_input_${i + 1}')),
              tenCuIds[i],
            );
          }
          await tester.tap(find.text('Save CU IDs'));
          await _pumpUntil(
            tester,
            () =>
                CuIdsStorageService.instance.cachedCuIds.length == 10 &&
                find.text('10/10').evaluate().isNotEmpty,
          );
          await tester.pumpAndSettle();

          // Stays on landing screen with configured indicator
          expect(find.byType(CountingWindow), findsNothing);
          expect(find.text('10/10'), findsOneWidget);

          // Simulate app restart: clear widget tree & memory cache, keep disk tempDir
          await tester.pumpWidget(const SizedBox.shrink());
          CuIdsStorageService.instance.resetForTest();
          await tester.pumpWidget(
            const MaterialApp(home: ModeSelectionScreen()),
          );
          await _pumpUntil(tester, () => find.text('10/10').evaluate().isNotEmpty);
          expect(find.text('10/10'), findsOneWidget);

          // Clicking Settings re-opens in edit mode with previously saved CU IDs pre-populated
          await tester.tap(find.byKey(const ValueKey('cu_settings_button')));
          await tester.pumpAndSettle();
          expect(find.text('Edit 10 Control Unit IDs'), findsOneWidget);
          for (int i = 0; i < 10; i++) {
            final TextField field = tester.widget(
              find.byKey(ValueKey('cu_id_input_${i + 1}')),
            );
            expect(field.controller?.text, equals(tenCuIds[i]));
          }

          // Modify the first CU ID and save
          await tester.enterText(
            find.byKey(const ValueKey('cu_id_input_1')),
            'CU-EDITED-01',
          );
          await tester.tap(find.text('Save CU IDs'));
          await _pumpUntil(
            tester,
            () =>
                CuIdsStorageService.instance.cachedCuIds.isNotEmpty &&
                CuIdsStorageService.instance.cachedCuIds.first == 'CU-EDITED-01',
          );
          await tester.pumpAndSettle();
          expect(find.text('Edit 10 Control Unit IDs'), findsNothing);
          expect(CuIdsStorageService.instance.cachedCuIds.first, equals('CU-EDITED-01'));

          // Clicking Start now goes directly to CountingWindow WITHOUT showing dialog
          await tester.tap(find.text('Start'));
          await _pumpUntil(
            tester,
            () => find.byType(CountingWindow).evaluate().isNotEmpty,
          );
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('Enter 10 Control Unit IDs'), findsNothing);
          expect(find.text('Edit 10 Control Unit IDs'), findsNothing);
          expect(find.byType(CountingWindow), findsOneWidget);
          expect(find.text('CU-EDITED-01'), findsOneWidget);
          expect(find.text(tenCuIds[9]), findsOneWidget);

          // Simulate Hard Reset clearing persisted CU IDs, then restart landing screen
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          await tester.runAsync(() async {
            await CuIdsStorageService.instance.clearCuIds();
          });
          CuIdsStorageService.instance.resetForTest();

          await tester.pumpWidget(
            const MaterialApp(home: ModeSelectionScreen()),
          );
          await _pumpUntil(tester, () => find.text('Not Set').evaluate().isNotEmpty);
          await tester.pumpAndSettle();

          // After Hard Reset, clicking Start prompts for the 10 CU IDs again with blank inputs
          await tester.tap(find.text('Start'));
          await _pumpUntil(
            tester,
            () => find.text('Enter 10 Control Unit IDs').evaluate().isNotEmpty,
          );
          await tester.pumpAndSettle();
          expect(find.text('Enter 10 Control Unit IDs'), findsOneWidget);
          final TextField firstAfterReset = tester.widget(
            find.byKey(const ValueKey('cu_id_input_1')),
          );
          expect(firstAfterReset.controller?.text, isEmpty);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          await tester.runAsync(() async {
            await CuIdsStorageService.instance.waitForIdle();
            try {
              if (await tempDir.exists()) {
                await tempDir.delete(recursive: true);
              }
            } catch (_) {}
          });
          CuIdsStorageService.instance.resetForTest(
            clearDirectoryProvider: true,
          );
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          AppConfig.cuHosts = prevHosts;
          AppConfig.cuPorts = prevPorts;
          AppConfig.cuConnectTimeoutSeconds = prevTimeout;
          AppConfig.cuReconnectIntervalSeconds = prevReconnect;
        }
      },
    );
  });

  group('CountingScreen CU validation, pre-data total, scrolling & END popup', () {
    testWidgets(
      'displays initial total votes before candidates, enforces 10-ID whitelist, shows scrollable prev-2/current/next-2, and pops up all-4 match/mismatch after END from all 4',
      (tester) async {
        final prevHosts = List<String>.from(AppConfig.cuHosts);
        final prevPorts = List<int>.from(AppConfig.cuPorts);
        final prevTimeout = AppConfig.cuConnectTimeoutSeconds;
        final prevReconnect = AppConfig.cuReconnectIntervalSeconds;

        final List<ServerSocket> servers = [];
        final List<Socket?> clients = [null, null, null, null];
        final List<bool> textReceived = [false, false, false, false];

        await tester.runAsync(() async {
          for (int i = 0; i < 4; i++) {
            final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
            servers.add(srv);
            srv.listen((client) {
              clients[i] = client;
              String buf = '';
              client.listen((chunk) {
                buf += String.fromCharCodes(chunk);
                if (buf.contains('\n')) {
                  buf = '';
                  textReceived[i] = true;
                }
              });
            });
          }
        });

        AppConfig.cuHosts = ['127.0.0.1', '127.0.0.1', '127.0.0.1', '127.0.0.1'];
        AppConfig.cuPorts = servers.map((s) => s.port).toList();
        AppConfig.cuConnectTimeoutSeconds = 2;
        AppConfig.cuReconnectIntervalSeconds = 10;

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        try {
          await tester.pumpWidget(
            MaterialApp(home: CountingScreen(allowedCuIds: tenCuIds)),
          );

          // Wait for all 4 CU TCP sockets to connect & send TEXT
          await _pumpUntil(
            tester,
            () => textReceived.every((done) => done) &&
                clients.every((c) => c != null),
          );
          expect(textReceived.every((done) => done), isTrue);

          // Footer displays all 10 CU IDs side by side
          for (final id in tenCuIds) {
            expect(find.text(id), findsOneWidget);
          }

          // Step 1: Send SLNUM + CANDIDATES + TOTALPOLLED for CU-01 (valid), CU-02 (valid),
          // CU-03 (valid), and CU-04 (UNLISTED) BEFORE sending candidate data
          await tester.runAsync(() async {
            clients[0]!.write(
              'SLNUM,${tenCuIds[0]}\nCANDIDATES,8\nTOTALPOLLED,VOTES-150\n',
            );
            clients[1]!.write(
              'SLNUM,${tenCuIds[1]}\nCANDIDATES,4\nTOTALPOLLED,VOTES-100\n',
            );
            clients[2]!.write(
              'SLNUM,${tenCuIds[2]}\nCANDIDATES,4\nTOTALPOLLED,VOTES-200\n',
            );
            clients[3]!.write(
              'SLNUM,UNLISTED-999\nCANDIDATES,4\nTOTALPOLLED,VOTES-999\nCAND-1,VOTES-999\nEND\n',
            );
          });
          await _pumpUntil(
            tester,
            () =>
                find.text('TOTAL VOTES').evaluate().length == 3 &&
                find.text('CU ID: UNLISTED-999').evaluate().isNotEmpty,
          );

          // Valid CUs show initial TOTAL VOTES before candidate data arrives
          expect(find.text('TOTAL VOTES'), findsNWidgets(3));
          expect(find.text('150'), findsOneWidget);
          expect(find.text('100'), findsOneWidget);
          expect(find.text('200'), findsOneWidget);

          // Unlisted CU-04 shows its CU ID and blank body, and is NOT counted in Total Polled Votes
          expect(find.text('ID: UNLISTED-999'), findsOneWidget);
          expect(find.text('CU ID: UNLISTED-999'), findsOneWidget);
          expect(find.text('999'), findsNothing);
          // Total Polled Votes in header = 150 + 100 + 200 = 450 (excludes 999)
          expect(find.text('450'), findsOneWidget);

          // Step 2: Send CAND-1..5 to CU-01 (out of 8) to check single-candidate display & ±2 scrolling
          await tester.runAsync(() async {
            clients[0]!.write(
              'CAND-1,VOTES-10\nCAND-2,VOTES-20\nCAND-3,VOTES-30\nCAND-4,VOTES-40\nCAND-5,VOTES-25\n',
            );
          });
          await _pumpUntil(
            tester,
            () =>
                find.text('Total Votes: ').evaluate().isNotEmpty &&
                find.text('CAND-5').evaluate().isNotEmpty,
          );
          await tester.pumpAndSettle();

          // Only the current candidate (CAND-5) is shown at once — no +/- 1,2 or CURR UI badges
          final cu1ListFinder = find.byType(ListView).last;
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-5')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('25')),
            findsOneWidget,
          );
          expect(find.text('CURR'), findsNothing);
          expect(find.text('CAND-4'), findsNothing);
          expect(find.text('CAND-3'), findsNothing);
          expect(find.text('CAND-6'), findsNothing);
          expect(find.text('CAND-7'), findsNothing);
          expect(find.text('Total Votes: '), findsOneWidget);

          // Scroll up -1 -> shows only CAND-4 (40), then -2 -> shows only CAND-3 (30)
          await tester.drag(cu1ListFinder, const Offset(0, 220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-4')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('40')),
            findsOneWidget,
          );
          expect(find.text('PREVIOUS (-1)'), findsNothing);
          expect(find.text('CAND-5'), findsNothing);

          await tester.drag(cu1ListFinder, const Offset(0, 220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-3')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('30')),
            findsOneWidget,
          );
          expect(find.text('PREVIOUS (-2)'), findsNothing);

          // Cannot scroll past -2 (dragging up again stays at CAND-3)
          await tester.drag(cu1ListFinder, const Offset(0, 220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-3')),
            findsOneWidget,
          );
          expect(find.text('CAND-2'), findsNothing);

          // Scroll down back through CAND-4 -> CAND-5 -> CAND-6 (+1) -> CAND-7 (+2), capped at +2
          await tester.drag(cu1ListFinder, const Offset(0, -220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-4')),
            findsOneWidget,
          );

          await tester.drag(cu1ListFinder, const Offset(0, -220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-5')),
            findsOneWidget,
          );

          await tester.drag(cu1ListFinder, const Offset(0, -220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-6')),
            findsOneWidget,
          );
          expect(find.text('NEXT (+1)'), findsNothing);

          await tester.drag(cu1ListFinder, const Offset(0, -220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-7')),
            findsOneWidget,
          );
          expect(find.text('NEXT (+2)'), findsNothing);

          await tester.drag(cu1ListFinder, const Offset(0, -220));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: cu1ListFinder, matching: find.text('CAND-7')),
            findsOneWidget,
          );
          expect(find.text('CAND-8'), findsNothing);

          // Step 3: Send remaining candidates & END for CU-01, CU-02 (CU-03 still not ended!)
          await tester.runAsync(() async {
            clients[0]!.write(
              'CAND-6,VOTES-10\nCAND-7,VOTES-10\nCAND-8,VOTES-5\nEND\n',
            );
            clients[1]!.write(
              'CAND-1,VOTES-25\nCAND-2,VOTES-25\nCAND-3,VOTES-25\nCAND-4,VOTES-25\nEND\n',
            );
          });
          await _pumpUntil(
            tester,
            () => find.text('Matched').evaluate().length >= 2,
          );
          // CU-03 hasn't sent END yet -> validation popup must NOT appear yet!
          expect(find.text('CU Vote Count Validation'), findsNothing);

          // Now send CU-03 candidates + END (mismatched sum 180 vs 200)
          await tester.runAsync(() async {
            clients[2]!.write(
              'CAND-1,VOTES-50\nCAND-2,VOTES-50\nCAND-3,VOTES-50\nCAND-4,VOTES-30\nEND\n',
            );
          });
          await _pumpUntil(
            tester,
            () => find.text('CU Vote Count Validation').evaluate().isNotEmpty,
          );

          // Now all 4 slots have ended (3 valid + 1 unlisted) -> validation popup appears!
          expect(find.text('CU Vote Count Validation'), findsOneWidget);
          expect(find.text('Matched'), findsWidgets);
          expect(find.text('Mismatched'), findsOneWidget);
          expect(find.text('Unlisted CU ID'), findsOneWidget);
          expect(
            find.textContaining('CU total (200) vs Candidate sum (180)'),
            findsOneWidget,
          );

          // Pressing OK closes the popup
          await tester.tap(find.byKey(const ValueKey('cu_validation_ok_button')));
          await tester.pumpAndSettle();
          expect(find.text('CU Vote Count Validation'), findsNothing);

          // Clicking the interactive header validation chip re-opens the validation popup
          await tester.tap(find.text('Mismatch (1)'));
          await tester.pumpAndSettle();
          expect(find.text('CU Vote Count Validation'), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('cu_validation_ok_button')));
          await tester.pumpAndSettle();

          // Verify status icons were removed from 10-CU footer rectangles,
          // while hover tooltips remain intact.
          final matchedChipTooltip = find.byWidgetPredicate(
            (w) =>
                w is Tooltip &&
                (w.message?.contains('${tenCuIds[0]} • Matched') ?? false),
          );
          final mismatchedChipTooltip = find.byWidgetPredicate(
            (w) =>
                w is Tooltip &&
                (w.message?.contains('${tenCuIds[2]} • Mismatched') ?? false),
          );
          expect(matchedChipTooltip, findsOneWidget);
          expect(mismatchedChipTooltip, findsOneWidget);
          expect(
            find.descendant(
              of: matchedChipTooltip,
              matching: find.byType(Icon),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: mismatchedChipTooltip,
              matching: find.byType(Icon),
            ),
            findsNothing,
          );

          // Top Export dialog no longer contains the Form 20 option (only Excel & PDF)
          await tester.tap(find.byIcon(Icons.download_rounded).first);
          await tester.pumpAndSettle();
          expect(find.text('Export to Excel (.xlsx)'), findsOneWidget);
          expect(find.text('Export to PDF (.pdf)'), findsOneWidget);
          expect(
            find.text('Form 20 – Final Result Sheet (PDF)'),
            findsNothing,
          );
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();

          // Bottom-right Export Form 20 button is positioned right of all 10 CU chips & REGISTERED CUs
          final exportForm20Finder = find.byKey(
            const ValueKey('export_form20_button'),
          );
          expect(exportForm20Finder, findsOneWidget);
          expect(find.text('Export Form 20'), findsOneWidget);
          expect(
            tester.getTopLeft(exportForm20Finder).dx,
            greaterThan(tester.getTopRight(find.text(tenCuIds.last)).dx),
          );

          // Clicking a footer CU chip opens its interactive status detail dialog
          await tester.tap(find.text(tenCuIds[0]));
          await tester.pumpAndSettle();
          expect(find.text('Completed — Total Votes Matched'), findsOneWidget);
          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.text('Completed — Total Votes Matched'), findsNothing);

          // Individual CU download button is aligned to the rightmost end of its CU block
          final cu0FooterRowRight = tester
              .getTopRight(
                find
                    .ancestor(
                      of: find.byKey(const ValueKey('cu_download_button_0')),
                      matching: find.byType(Row),
                    )
                    .first,
              )
              .dx;
          final cu0DownloadRight = tester
              .getTopRight(find.byKey(const ValueKey('cu_download_button_0')))
              .dx;
          expect((cu0FooterRowRight - cu0DownloadRight).abs(), lessThan(1.0));
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(() async {
            for (final c in clients) {
              try {
                c?.destroy();
              } catch (_) {}
            }
            for (final s in servers) {
              await s.close();
            }
          });
          AppConfig.cuHosts = prevHosts;
          AppConfig.cuPorts = prevPorts;
          AppConfig.cuConnectTimeoutSeconds = prevTimeout;
          AppConfig.cuReconnectIntervalSeconds = prevReconnect;
        }
      },
    );

    testWidgets(
      'waits for END from all 4 valid CUs before showing popup with Matched/Mismatched per CU',
      (tester) async {
        final prevHosts = List<String>.from(AppConfig.cuHosts);
        final prevPorts = List<int>.from(AppConfig.cuPorts);
        final prevTimeout = AppConfig.cuConnectTimeoutSeconds;
        final prevReconnect = AppConfig.cuReconnectIntervalSeconds;

        final List<ServerSocket> servers = [];
        final List<Socket?> clients = [null, null, null, null];
        final List<bool> textReceived = [false, false, false, false];

        await tester.runAsync(() async {
          for (int i = 0; i < 4; i++) {
            final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
            servers.add(srv);
            srv.listen((client) {
              clients[i] = client;
              String buf = '';
              client.listen((chunk) {
                buf += String.fromCharCodes(chunk);
                if (buf.contains('\n')) {
                  buf = '';
                  textReceived[i] = true;
                }
              });
            });
          }
        });

        AppConfig.cuHosts = ['127.0.0.1', '127.0.0.1', '127.0.0.1', '127.0.0.1'];
        AppConfig.cuPorts = servers.map((s) => s.port).toList();
        AppConfig.cuConnectTimeoutSeconds = 2;
        AppConfig.cuReconnectIntervalSeconds = 10;

        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        try {
          await tester.pumpWidget(
            MaterialApp(home: CountingScreen(allowedCuIds: tenCuIds)),
          );

          await _pumpUntil(
            tester,
            () => textReceived.every((done) => done) &&
                clients.every((c) => c != null),
          );
          expect(textReceived.every((done) => done), isTrue);

          // First 3 valid CUs send data + END
          await tester.runAsync(() async {
            for (int i = 0; i < 3; i++) {
              clients[i]!.write(
                'SLNUM,${tenCuIds[i]}\nCANDIDATES,2\nTOTALPOLLED,VOTES-50\n'
                'CAND-1,VOTES-20\nCAND-2,VOTES-30\nEND\n',
              );
            }
          });
          await _pumpUntil(
            tester,
            () => find.text('Matched').evaluate().length == 3,
          );

          // Popup must NOT appear yet because CU-04 hasn't sent END!
          expect(find.text('CU Vote Count Validation'), findsNothing);

          // Now CU-04 sends mismatched data + END
          await tester.runAsync(() async {
            clients[3]!.write(
              'SLNUM,${tenCuIds[3]}\nCANDIDATES,2\nTOTALPOLLED,VOTES-80\n'
              'CAND-1,VOTES-30\nCAND-2,VOTES-40\nEND\n',
            );
          });
          await _pumpUntil(
            tester,
            () => find.text('CU Vote Count Validation').evaluate().isNotEmpty,
          );

          expect(find.text('CU Vote Count Validation'), findsOneWidget);
          expect(
            find.text('1 CU(s) mismatched • 3 CU(s) matched'),
            findsOneWidget,
          );
          expect(
            find.textContaining('CU total (80) vs Candidate sum (70)'),
            findsOneWidget,
          );

          await tester.tap(find.byKey(const ValueKey('cu_validation_ok_button')));
          await tester.pumpAndSettle();
          expect(find.text('CU Vote Count Validation'), findsNothing);

          // Clicking the interactive header validation chip re-opens the validation popup
          await tester.tap(find.text('Mismatch (1)'));
          await tester.pumpAndSettle();
          expect(find.text('CU Vote Count Validation'), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('cu_validation_ok_button')));
          await tester.pumpAndSettle();

          // Verify status icons were removed from 10-CU footer rectangles,
          // while hover tooltips remain intact.
          final matchedChipTooltip = find.byWidgetPredicate(
            (w) =>
                w is Tooltip &&
                (w.message?.contains('${tenCuIds[0]} • Matched') ?? false),
          );
          final mismatchedChipTooltip = find.byWidgetPredicate(
            (w) =>
                w is Tooltip &&
                (w.message?.contains('${tenCuIds[3]} • Mismatched') ?? false),
          );
          expect(matchedChipTooltip, findsOneWidget);
          expect(mismatchedChipTooltip, findsOneWidget);
          expect(
            find.descendant(
              of: matchedChipTooltip,
              matching: find.byType(Icon),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: mismatchedChipTooltip,
              matching: find.byType(Icon),
            ),
            findsNothing,
          );

          // Top Export dialog no longer contains the Form 20 option (only Excel & PDF)
          await tester.tap(find.byIcon(Icons.download_rounded).first);
          await tester.pumpAndSettle();
          expect(find.text('Export to Excel (.xlsx)'), findsOneWidget);
          expect(find.text('Export to PDF (.pdf)'), findsOneWidget);
          expect(
            find.text('Form 20 – Final Result Sheet (PDF)'),
            findsNothing,
          );
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();

          // Bottom-right Export Form 20 button is positioned right of all 10 CU chips & REGISTERED CUs
          final exportForm20Finder = find.byKey(
            const ValueKey('export_form20_button'),
          );
          expect(exportForm20Finder, findsOneWidget);
          expect(find.text('Export Form 20'), findsOneWidget);
          expect(
            tester.getTopLeft(exportForm20Finder).dx,
            greaterThan(tester.getTopRight(find.text(tenCuIds.last)).dx),
          );

          // Clicking a footer CU chip opens its interactive status detail dialog
          await tester.tap(find.text(tenCuIds[0]));
          await tester.pumpAndSettle();
          expect(find.text('Completed — Total Votes Matched'), findsOneWidget);
          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.text('Completed — Total Votes Matched'), findsNothing);

          // Individual CU download button is aligned to the rightmost end of its CU block
          final cu0FooterRowRight = tester
              .getTopRight(
                find
                    .ancestor(
                      of: find.byKey(const ValueKey('cu_download_button_0')),
                      matching: find.byType(Row),
                    )
                    .first,
              )
              .dx;
          final cu0DownloadRight = tester
              .getTopRight(find.byKey(const ValueKey('cu_download_button_0')))
              .dx;
          expect((cu0FooterRowRight - cu0DownloadRight).abs(), lessThan(1.0));
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(() async {
            for (final c in clients) {
              try {
                c?.destroy();
              } catch (_) {}
            }
            for (final s in servers) {
              await s.close();
            }
          });
          AppConfig.cuHosts = prevHosts;
          AppConfig.cuPorts = prevPorts;
          AppConfig.cuConnectTimeoutSeconds = prevTimeout;
          AppConfig.cuReconnectIntervalSeconds = prevReconnect;
        }
      },
    );

    testWidgets(
      'renders cleanly without overflow at minimum window size 800x600',
      (tester) async {
        final prevHosts = List<String>.from(AppConfig.cuHosts);
        final prevPorts = List<int>.from(AppConfig.cuPorts);
        final prevTimeout = AppConfig.cuConnectTimeoutSeconds;
        final prevReconnect = AppConfig.cuReconnectIntervalSeconds;

        AppConfig.cuHosts = ['127.0.0.1', '127.0.0.1', '127.0.0.1', '127.0.0.1'];
        AppConfig.cuPorts = [1, 2, 3, 4];
        AppConfig.cuConnectTimeoutSeconds = 1;
        AppConfig.cuReconnectIntervalSeconds = 10;

        CuIdsStorageService.instance.resetForTest(clearDirectoryProvider: true);

        tester.view.physicalSize = const Size(800, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          CuIdsStorageService.instance.resetForTest(
            clearDirectoryProvider: true,
          );
          AppConfig.cuHosts = prevHosts;
          AppConfig.cuPorts = prevPorts;
          AppConfig.cuConnectTimeoutSeconds = prevTimeout;
          AppConfig.cuReconnectIntervalSeconds = prevReconnect;
        });

        await tester.pumpWidget(const MaterialApp(home: ModeSelectionScreen()));
        await _pumpUntil(
          tester,
          () => find.text('Not Set').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('cu_settings_button')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('cu_settings_button')));
        await _pumpUntil(
          tester,
          () => find.text('Enter 10 Control Unit IDs').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(find.text('Enter 10 Control Unit IDs'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Start'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start'));
        await _pumpUntil(
          tester,
          () => find.text('Enter 10 Control Unit IDs').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(find.text('Enter 10 Control Unit IDs'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          MaterialApp(home: CountingScreen(allowedCuIds: tenCuIds)),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Export Form 20'), findsOneWidget);
        expect(find.text('REGISTERED CUs'), findsOneWidget);
        for (final id in tenCuIds) {
          expect(find.text(id), findsOneWidget);
        }

        // Tapping bottom-left Export Form 20 triggers the Form 20 export flow
        await tester.tap(find.byKey(const ValueKey('export_form20_button')));
        await _pumpUntil(
          tester,
          () => find.text('Export Failed').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'An error occurred while exporting Form 20 – Final Result Sheet.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      },
    );
  });
}
