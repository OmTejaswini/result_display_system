import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../database/database.dart';

class Form20CuRow {
  final String cuLabel;
  final int votes;
  final int validVotes;
  final int rejectedVotes;
  final int tenderedVotes;

  const Form20CuRow({
    required this.cuLabel,
    required this.votes,
    required this.validVotes,
    this.rejectedVotes = 0,
    this.tenderedVotes = 0,
  });
}

class Form20ReportData {
  final List<Form20CuRow> rows;
  final int totalPollingStationVotes;
  final int postalBallotVotes;
  final int totalVotesPolled;
  final String place;
  final String dateText;

  const Form20ReportData({
    required this.rows,
    required this.totalPollingStationVotes,
    required this.postalBallotVotes,
    required this.totalVotesPolled,
    required this.place,
    required this.dateText,
  });
}

class Form20PdfService {
  Form20PdfService._();

  static const String fileName = 'Form_20_Final_Result_Sheet.pdf';
  static const String defaultPlace = 'Bangalore';

  /// Fetches cumulative CU-wise totals from [database], merging any unsaved
  /// in-memory CU snapshots without creating duplicates or double-counting.
  static Future<Form20ReportData> fetchReportData({
    required AppDatabase database,
    Map<String, Map<String, int>> inMemoryCuResults = const {},
    Map<String, int> inMemoryCuTotalPolled = const {},
    DateTime? reportDate,
  }) async {
    final List<ControlUnit> dbCus = await database.getAllControlUnits();
    dbCus.sort((a, b) => a.id.compareTo(b.id));

    final Map<String, Map<String, int>> dbCuResults = await database
        .getAllCuCandidateResults();

    // Keyed strictly by unique CU identifier so each CU appears once.
    final Map<String, int> cuVotesById = {};

    for (final cu in dbCus) {
      final candMap = dbCuResults[cu.controlUnitIp] ?? const <String, int>{};
      final candSum = candMap.values.fold<int>(0, (sum, v) => sum + v);
      cuVotesById[cu.controlUnitIp] = math.max(cu.totalPolledVotes, candSum);
    }

    for (final entry in inMemoryCuResults.entries) {
      if (entry.value.isEmpty) continue;
      final candSum = entry.value.values.fold<int>(0, (sum, v) => sum + v);
      final existing = cuVotesById[entry.key] ?? 0;
      if (!cuVotesById.containsKey(entry.key) || candSum > existing) {
        cuVotesById[entry.key] = math.max(existing, candSum);
      }
    }

    for (final entry in inMemoryCuTotalPolled.entries) {
      final existing = cuVotesById[entry.key] ?? 0;
      if (!cuVotesById.containsKey(entry.key) || entry.value > existing) {
        cuVotesById[entry.key] = math.max(existing, entry.value);
      }
    }

    final rows = <Form20CuRow>[];
    int index = 0;
    for (final entry in cuVotesById.entries) {
      index++;
      final votes = entry.value;
      rows.add(
        Form20CuRow(
          cuLabel: 'CU-$index',
          votes: votes,
          validVotes: votes,
          rejectedVotes: 0,
          tenderedVotes: 0,
        ),
      );
    }

    final totalPollingStationVotes = rows.fold<int>(
      0,
      (sum, row) => sum + row.votes,
    );
    const int postalBallotVotes = 0;
    final totalVotesPolled = totalPollingStationVotes + postalBallotVotes;

    final now = reportDate ?? DateTime.now();
    final formattedDate = DateFormat('dd/MM/yyyy').format(now);

    return Form20ReportData(
      rows: rows,
      totalPollingStationVotes: totalPollingStationVotes,
      postalBallotVotes: postalBallotVotes,
      totalVotesPolled: totalVotesPolled,
      place: defaultPlace,
      dateText: formattedDate,
    );
  }

  /// Generates an A4 Form 20 (Part I) Final Result Sheet PDF with selectable
  /// text and repeated table headers across pages.
  static Future<Uint8List> generatePdf(Form20ReportData data) async {
    final regular = pw.Font.times();
    final bold = pw.Font.timesBold();
    final italic = pw.Font.timesItalic();

    final baseStyle = pw.TextStyle(
      font: regular,
      fontSize: 10,
      color: PdfColors.black,
    );
    final boldStyle = pw.TextStyle(
      font: bold,
      fontSize: 10,
      color: PdfColors.black,
    );
    final italicStyle = pw.TextStyle(
      font: italic,
      fontSize: 10,
      color: PdfColors.black,
    );

    final pdf = pw.Document();

    const mainColumnWidths = <int, pw.TableColumnWidth>{
      0: pw.FlexColumnWidth(1.4),
      1: pw.FlexColumnWidth(2.4),
      2: pw.FlexColumnWidth(1.5),
      3: pw.FlexColumnWidth(1.5),
      4: pw.FlexColumnWidth(1.8),
    };

    const summaryColumnWidths = <int, pw.TableColumnWidth>{
      0: pw.FlexColumnWidth(3.8),
      1: pw.FlexColumnWidth(1.5),
      2: pw.FlexColumnWidth(1.5),
      3: pw.FlexColumnWidth(1.8),
    };

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 34),
        build: (pw.Context context) {
          return [
            _buildFormHeader(
              baseStyle: baseStyle,
              boldStyle: boldStyle,
              italicStyle: italicStyle,
            ),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
              columnWidths: mainColumnWidths,
              children: [
                pw.TableRow(
                  repeat: true,
                  verticalAlignment: pw.TableCellVerticalAlignment.middle,
                  children: [
                    _tableCell(
                      'Serial No. of\nPolling\nStation',
                      boldStyle,
                      align: pw.Alignment.centerLeft,
                      textAlign: pw.TextAlign.left,
                      verticalPadding: 6,
                    ),
                    _tableCell(
                      'No. of valid votes cast\n(Votes Polled)',
                      boldStyle,
                      align: pw.Alignment.center,
                      textAlign: pw.TextAlign.center,
                      verticalPadding: 6,
                    ),
                    _tableCell(
                      'Total of\nvalid Votes',
                      boldStyle,
                      align: pw.Alignment.center,
                      textAlign: pw.TextAlign.center,
                      verticalPadding: 6,
                    ),
                    _tableCell(
                      'No. of rejected\nvotes',
                      boldStyle,
                      align: pw.Alignment.center,
                      textAlign: pw.TextAlign.center,
                      verticalPadding: 6,
                    ),
                    _tableCell(
                      'Total No. of\ntendered votes',
                      boldStyle,
                      align: pw.Alignment.center,
                      textAlign: pw.TextAlign.center,
                      verticalPadding: 6,
                    ),
                  ],
                ),
                ...data.rows.map(
                  (row) => pw.TableRow(
                    verticalAlignment: pw.TableCellVerticalAlignment.middle,
                    children: [
                      _tableCell(
                        row.cuLabel,
                        baseStyle,
                        align: pw.Alignment.centerLeft,
                        textAlign: pw.TextAlign.left,
                      ),
                      _tableCell(
                        '${row.votes}',
                        baseStyle,
                        align: pw.Alignment.center,
                        textAlign: pw.TextAlign.center,
                      ),
                      _tableCell(
                        '${row.validVotes}',
                        baseStyle,
                        align: pw.Alignment.center,
                        textAlign: pw.TextAlign.center,
                      ),
                      _tableCell(
                        '${row.rejectedVotes}',
                        baseStyle,
                        align: pw.Alignment.center,
                        textAlign: pw.TextAlign.center,
                      ),
                      _tableCell(
                        '${row.tenderedVotes}',
                        baseStyle,
                        align: pw.Alignment.center,
                        textAlign: pw.TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
                  columnWidths: summaryColumnWidths,
                  children: [
                    _summaryRow(
                      label: 'TOTAL No. of votes recorded at Polling Stations.',
                      value: '${data.totalPollingStationVotes}',
                      style: boldStyle,
                    ),
                    _summaryRow(
                      label:
                          'No. of votes recorded on postal ballot papers.\n'
                          '(To be filled in the case of election from an Assembly constituency.)',
                      value: '${data.postalBallotVotes}',
                      style: baseStyle,
                    ),
                    _summaryRow(
                      label: 'TOTAL votes polled.',
                      value: '${data.totalVotesPolled}',
                      style: boldStyle,
                    ),
                  ],
                ),
                pw.SizedBox(height: 22),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Place: ${data.place}', style: baseStyle),
                        pw.SizedBox(height: 8),
                        pw.Text('Date: ${data.dateText}', style: baseStyle),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.SizedBox(height: 28),
                        pw.Text('Returning Officer.', style: baseStyle),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  /// Saves the generated Form 20 PDF to the system Downloads folder (or
  /// Documents folder fallback) as [fileName] and returns the file path.
  static Future<String> savePdfToDownloads(Uint8List pdfBytes) async {
    final directory =
        await getDownloadsDirectory() ??
        await getApplicationDocumentsDirectory();
    final pdfFilePath = p.join(directory.path, fileName);
    await File(pdfFilePath).writeAsBytes(pdfBytes, flush: true);
    return pdfFilePath;
  }

  static pw.Widget _buildFormHeader({
    required pw.TextStyle baseStyle,
    required pw.TextStyle boldStyle,
    required pw.TextStyle italicStyle,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Center(
          child: pw.Text(
            'FORM 20',
            style: boldStyle.copyWith(fontSize: 12),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Center(
          child: pw.RichText(
            text: pw.TextSpan(
              style: baseStyle.copyWith(fontSize: 10.5),
              children: [
                const pw.TextSpan(text: '['),
                pw.TextSpan(
                  text: 'See',
                  style: italicStyle.copyWith(fontSize: 10.5),
                ),
                const pw.TextSpan(text: ' rule 56(7)]'),
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Center(
          child: pw.Text(
            'Final Result Sheet',
            style: italicStyle.copyWith(fontSize: 10.5),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Center(
          child: pw.Text(
            '(To be used for recording the result of voting at polling stations other than notified polling stations)',
            textAlign: pw.TextAlign.center,
            style: italicStyle.copyWith(fontSize: 9.5),
          ),
        ),
        pw.SizedBox(height: 10),
        pw.RichText(
          text: pw.TextSpan(
            style: baseStyle.copyWith(fontSize: 10),
            children: [
              const pw.TextSpan(text: 'Election to the '),
              pw.TextSpan(
                text: 'Assembly Segment',
                style: boldStyle.copyWith(fontSize: 10),
              ),
              const pw.TextSpan(text: ' from the '),
              pw.TextSpan(
                text: 'Parliament',
                style: boldStyle.copyWith(fontSize: 10),
              ),
              const pw.TextSpan(text: ' constituency.'),
            ],
          ),
        ),
        pw.SizedBox(height: 14),
        pw.Center(
          child: pw.Text(
            'PART I',
            style: boldStyle.copyWith(fontSize: 11),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Center(
          child: pw.Text(
            '(To be used both for Parliamentary and Assembly elections)',
            style: italicStyle.copyWith(fontSize: 9.5),
          ),
        ),
        pw.SizedBox(height: 10),
        pw.RichText(
          text: pw.TextSpan(
            style: baseStyle.copyWith(fontSize: 10),
            children: [
              const pw.TextSpan(
                text:
                    'Name of the Assembly segment (in the case of election from\n'
                    'a Parliamentary constituency): ',
              ),
              pw.TextSpan(
                text: 'Bangalore',
                style: boldStyle.copyWith(fontSize: 10),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.RichText(
            textAlign: pw.TextAlign.right,
            text: pw.TextSpan(
              style: baseStyle.copyWith(fontSize: 10),
              children: [
                const pw.TextSpan(
                  text:
                      'Total No. of\n'
                      'electors in Assembly\n'
                      'constituency/segment: ',
                ),
                pw.TextSpan(
                  text: '16',
                  style: boldStyle.copyWith(fontSize: 10),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static pw.TableRow _summaryRow({
    required String label,
    required String value,
    required pw.TextStyle style,
  }) {
    return pw.TableRow(
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        _tableCell(
          label,
          style,
          align: pw.Alignment.centerLeft,
          textAlign: pw.TextAlign.left,
          verticalPadding: 5,
        ),
        _tableCell(
          value,
          style,
          align: pw.Alignment.center,
          textAlign: pw.TextAlign.center,
          verticalPadding: 5,
        ),
        _tableCell(
          '0',
          style,
          align: pw.Alignment.center,
          textAlign: pw.TextAlign.center,
          verticalPadding: 5,
        ),
        _tableCell(
          '0',
          style,
          align: pw.Alignment.center,
          textAlign: pw.TextAlign.center,
          verticalPadding: 5,
        ),
      ],
    );
  }

  static pw.Widget _tableCell(
    String text,
    pw.TextStyle style, {
    required pw.Alignment align,
    required pw.TextAlign textAlign,
    double verticalPadding = 4.5,
  }) {
    return pw.Container(
      alignment: align,
      padding: pw.EdgeInsets.symmetric(horizontal: 6, vertical: verticalPadding),
      child: pw.Text(text, textAlign: textAlign, style: style),
    );
  }
}
