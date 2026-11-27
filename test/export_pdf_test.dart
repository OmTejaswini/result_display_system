import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  test('verify PDF generation for PART II: Result of Counting', () async {
    final pdf = pw.Document();

    final testRows = [
      {'slNo': 1, 'name': 'Candidate 1', 'votes': 150},
      {'slNo': 2, 'name': 'Candidate 2', 'votes': 85},
      {'slNo': 3, 'name': 'Candidate 3', 'votes': 42},
    ];

    final totalVotes = testRows.fold(0, (sum, r) => sum + (r['votes'] as int));

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                'PART II: Result of Counting',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#006666'),
                ),
              ),
              pw.SizedBox(height: 16),
              pw.Table(
                border: pw.TableBorder.all(
                  color: PdfColor.fromHex('#4A7A7A'),
                  width: 0.8,
                ),
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.2),
                  1: pw.FlexColumnWidth(2.6),
                  2: pw.FlexColumnWidth(1.8),
                  3: pw.FlexColumnWidth(1.8),
                  4: pw.FlexColumnWidth(1.6),
                },
                children: [
                  // Header Row 1
                  pw.TableRow(
                    children: [
                      _cell('Sl. No. of\ncandidate', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('Name of\ncandidate', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('Number of votes\nas displayed on\nCU', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('Number of\ntest votes to be\ndeducted as per\nitem5ofPartI', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('Number of valid\nvotes. (3-4)', isHeader: true, align: pw.Alignment.centerLeft),
                    ],
                  ),
                  // Header Row 2 (Column numbering: 1, 2, 3, 4, 5)
                  pw.TableRow(
                    children: [
                      _cell('1', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('2', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('3', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('4', isHeader: true, align: pw.Alignment.centerLeft),
                      _cell('5', isHeader: true, align: pw.Alignment.centerLeft),
                    ],
                  ),
                  // Data rows
                  ...testRows.map((r) {
                    final votes = r['votes'] as int;
                    return pw.TableRow(
                      children: [
                        _cell('${r['slNo']}.', align: pw.Alignment.centerLeft),
                        _cell('${r['name']}', align: pw.Alignment.centerLeft),
                        _cell('$votes', align: pw.Alignment.center),
                        _cell('0', align: pw.Alignment.center),
                        _cell('$votes', align: pw.Alignment.center),
                      ],
                    );
                  }),
                  // Total Row
                  pw.TableRow(
                    children: [
                      _cell('Total', isBold: true, align: pw.Alignment.centerLeft),
                      _cell('', isBold: true),
                      _cell('$totalVotes', isBold: true, align: pw.Alignment.center),
                      _cell('0', isBold: true, align: pw.Alignment.center),
                      _cell('$totalVotes', isBold: true, align: pw.Alignment.center),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    final bytes = await pdf.save();
    expect(bytes, isNotNull);
    expect(bytes.isNotEmpty, true);
  });

  test('verify CU-specific PDF generation with Control Unit ID at top right', () async {
    final pdf = pw.Document();
    const cuId = 'BCUEI111';

    final testRows = [
      {'slNo': 1, 'name': 'Candidate 1', 'votes': 25},
      {'slNo': 2, 'name': 'Candidate 2', 'votes': 15},
    ];

    final totalVotes = testRows.fold(0, (sum, r) => sum + (r['votes'] as int));

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 36),
        build: (pw.Context context) {
          return [
            pw.Align(
              alignment: pw.Alignment.topRight,
              child: pw.Text(
                'Control Unit: $cuId',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#000000'),
                ),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Center(
              child: pw.Text(
                'PART II: Result of Counting',
                style: pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#006666'),
                ),
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Table(
              border: pw.TableBorder.all(
                color: PdfColor.fromHex('#4A7A7A'),
                width: 0.8,
              ),
              columnWidths: const {
                0: pw.FlexColumnWidth(1.2),
                1: pw.FlexColumnWidth(2.6),
                2: pw.FlexColumnWidth(1.8),
                3: pw.FlexColumnWidth(1.8),
                4: pw.FlexColumnWidth(1.6),
              },
              children: [
                pw.TableRow(
                  children: [
                    _cell('Sl. No. of\ncandidate', isHeader: true),
                    _cell('Name of\ncandidate', isHeader: true),
                    _cell('Number of votes\nas displayed on\nCU', isHeader: true),
                    _cell('Number of\ntest votes to be\ndeducted as per\nitem5ofPartI', isHeader: true),
                    _cell('Number of valid\nvotes. (3-4)', isHeader: true),
                  ],
                ),
                pw.TableRow(
                  children: [
                    _cell('1', isHeader: true),
                    _cell('2', isHeader: true),
                    _cell('3', isHeader: true),
                    _cell('4', isHeader: true),
                    _cell('5', isHeader: true),
                  ],
                ),
                ...testRows.map((r) {
                  final votes = r['votes'] as int;
                  return pw.TableRow(
                    children: [
                      _cell('${r['slNo']}.'),
                      _cell('${r['name']}'),
                      _cell('$votes', align: pw.Alignment.center),
                      _cell('0', align: pw.Alignment.center),
                      _cell('$votes', align: pw.Alignment.center),
                    ],
                  );
                }),
                pw.TableRow(
                  children: [
                    _cell('Total', isBold: true),
                    _cell('', isBold: true),
                    _cell('$totalVotes', isBold: true, align: pw.Alignment.center),
                    _cell('0', isBold: true, align: pw.Alignment.center),
                    _cell('$totalVotes', isBold: true, align: pw.Alignment.center),
                  ],
                ),
              ],
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();
    expect(bytes, isNotNull);
    expect(bytes.isNotEmpty, true);
  });
}

pw.Widget _cell(
  String text, {
  bool isHeader = false,
  bool isBold = false,
  pw.Alignment align = pw.Alignment.centerLeft,
}) {
  return pw.Container(
    alignment: align,
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
    child: pw.Text(
      text,
      textAlign: align == pw.Alignment.center ? pw.TextAlign.center : pw.TextAlign.left,
      style: pw.TextStyle(
        fontSize: isHeader ? 10 : 10,
        fontWeight: (isHeader || isBold) ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: PdfColors.black,
      ),
    ),
  );
}
