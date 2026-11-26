import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:excel/excel.dart';
import 'package:csv/csv.dart';

void main() {
  test('verify export excel headers and column values', () async {
    final expectedHeaders = [
      'Sl. No. of candidate',
      'Name of candidate',
      'Number of votes as displayed on CU',
      'Number of test votes to be deducted as per item5ofPartI',
      'Number of valid votes. (3-4)',
    ];

    // Create Excel
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];

    sheet.appendRow(expectedHeaders.map((h) => TextCellValue(h)).toList());

    final testCandidates = [
      {'slNo': 1, 'name': 'Candidate A', 'votes': 150},
      {'slNo': 2, 'name': 'Candidate B', 'votes': 85},
    ];

    for (final c in testCandidates) {
      final slNo = c['slNo'] as int;
      final name = c['name'] as String;
      final votes = c['votes'] as int;
      const testVotes = 0;
      final validVotes = votes - testVotes;

      sheet.appendRow([
        IntCellValue(slNo),
        TextCellValue(name),
        IntCellValue(votes),
        IntCellValue(testVotes),
        IntCellValue(validVotes),
      ]);
    }

    final bytes = excel.save();
    expect(bytes, isNotNull);

    // Decode and verify
    final decodedExcel = Excel.decodeBytes(bytes!);
    final decodedSheet = decodedExcel['Sheet1'];
    expect(decodedSheet.rows.length, 3); // 1 header + 2 data rows

    // Header check
    final headerRow = decodedSheet.rows[0];
    for (int i = 0; i < expectedHeaders.length; i++) {
      expect(headerRow[i]?.value.toString(), expectedHeaders[i]);
    }

    // Data row 1 check
    final row1 = decodedSheet.rows[1];
    expect(row1[0]?.value.toString(), '1');
    expect(row1[1]?.value.toString(), 'Candidate A');
    expect(row1[2]?.value.toString(), '150');
    expect(row1[3]?.value.toString(), '0'); // Column 4 is 0
    expect(row1[4]?.value.toString(), '150'); // Column 5 is 150 (3-4)

    // Data row 2 check
    final row2 = decodedSheet.rows[2];
    expect(row2[0]?.value.toString(), '2');
    expect(row2[1]?.value.toString(), 'Candidate B');
    expect(row2[2]?.value.toString(), '85');
    expect(row2[3]?.value.toString(), '0'); // Column 4 is 0
    expect(row2[4]?.value.toString(), '85'); // Column 5 is 85 (3-4)
  });
}
