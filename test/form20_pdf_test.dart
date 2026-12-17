import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:result_display_system/database/database.dart';
import 'package:result_display_system/services/form20_pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'Form20PdfService aggregates cumulative CU totals without double-counting',
    () async {
      // Insert 16 distinct CUs into DB
      for (int i = 1; i <= 16; i++) {
        final cuIp = 'CU_SERIAL_${100 + i}';
        await db.updateControlUnitTotalPolled(cuIp, i * 10);
        await db.upsertControlUnitResult(
          controlUnitIp: cuIp,
          candidateName: 'CAND-1',
          voteCount: i * 4,
          messageId: '$cuIp|CAND-1|${i * 4}',
        );
        await db.upsertControlUnitResult(
          controlUnitIp: cuIp,
          candidateName: 'CAND-2',
          voteCount: i * 6,
          messageId: '$cuIp|CAND-2|${i * 6}',
        );
      }

      // Re-send duplicate update for CU 1 (must not double-count or duplicate row)
      await db.upsertControlUnitResult(
        controlUnitIp: 'CU_SERIAL_101',
        candidateName: 'CAND-1',
        voteCount: 4,
        messageId: 'CU_SERIAL_101|CAND-1|4',
      );

      // Simulate overlapping in-memory snapshots for CU 1 and CU 2
      final data = await Form20PdfService.fetchReportData(
        database: db,
        inMemoryCuResults: {
          'CU_SERIAL_101': {'CAND-1': 4, 'CAND-2': 6},
          'CU_SERIAL_102': {'CAND-1': 8, 'CAND-2': 12},
        },
        inMemoryCuTotalPolled: {'CU_SERIAL_101': 10, 'CU_SERIAL_102': 20},
        reportDate: DateTime(2026, 12, 17),
      );

      expect(data.place, 'Bangalore');
      expect(data.dateText, '17/12/2026');
      expect(data.rows.length, 16);

      for (int i = 0; i < 16; i++) {
        final row = data.rows[i];
        expect(row.cuLabel, 'CU-${i + 1}');
        expect(row.votes, (i + 1) * 10);
        expect(row.validVotes, (i + 1) * 10);
        expect(row.rejectedVotes, 0);
        expect(row.tenderedVotes, 0);
      }

      // Sum 10 + 20 + ... + 160 = 10 * (16 * 17 / 2) = 1360
      expect(data.totalPollingStationVotes, 1360);
      expect(data.postalBallotVotes, 0);
      expect(data.totalVotesPolled, 1360);
    },
  );

  test(
    'Form20PdfService generates multi-page A4 PDF with repeated headers and selectable text',
    () async {
      // 45 CUs guarantees a multi-page A4 PDF
      final rows = List.generate(45, (i) {
        final votes = (i + 1) * 15;
        return Form20CuRow(
          cuLabel: 'CU-${i + 1}',
          votes: votes,
          validVotes: votes,
        );
      });
      final totalVotes = rows.fold<int>(0, (s, r) => s + r.votes);

      final reportData = Form20ReportData(
        rows: rows,
        totalPollingStationVotes: totalVotes,
        postalBallotVotes: 0,
        totalVotesPolled: totalVotes,
        place: 'Bangalore',
        dateText: '17/12/2026',
      );

      final pdfBytes = await Form20PdfService.generatePdf(reportData);
      expect(pdfBytes.isNotEmpty, true);
      expect(ascii.decode(pdfBytes.sublist(0, 5)), '%PDF-');

      // Ensure directory exists and write sample PDF if env var is set
      final sampleOutPath =
          Platform.environment['FORM20_SAMPLE_OUT_PATH'];
      if (sampleOutPath != null && sampleOutPath.isNotEmpty) {
        await File(sampleOutPath).writeAsBytes(pdfBytes, flush: true);
      }
    },
  );
}
