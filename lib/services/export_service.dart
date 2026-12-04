import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../core/formatters.dart';
import '../core/localization.dart';
import '../models/domain.dart';

enum ExportFormat { csv, xlsx, pdf }

class ExportService {
  String csvString(AttendanceSheet sheet, AppLanguage language) {
    final rows = <List<String>>[];
    rows.add([
      'Student ID',
      'Name',
      ...sheet.sessions.map((session) => Fmt.shortDate(session.startsAt)),
      'Total',
      'Present',
      'Absent',
      'Score (%)',
      'Status',
    ]);
    for (final row in sheet.rows) {
      rows.add([
        row.studentCode,
        row.name,
        ...sheet.sessions.map(
          (session) => _shortStatus(row.statuses[session.id]),
        ),
        row.totalSessions.toString(),
        row.presentCount.toString(),
        row.absentCount.toString(),
        Fmt.percent(row.percentage),
        row.atRisk ? 'BELOW TARGET' : 'OK',
      ]);
    }
    rows.add([]);
    rows.add([
      'Course',
      '${sheet.course.code} - ${sheet.course.title}',
      'Rule',
      'Score = (Present / Total Sessions) * 100% | Target >= ${sheet.threshold}%',
    ]);
    final body = Csv().encode(rows);
    return '\uFEFF$body';
  }

  Future<Uint8List> xlsxBytes(AttendanceSheet sheet) async {
    final excel = Excel.createExcel();
    final sheetName = 'Attendance';
    final target = excel[sheetName];
    target.appendRow([
      TextCellValue('Student ID'),
      TextCellValue('Name'),
      ...sheet.sessions.map(
        (session) => TextCellValue(Fmt.shortDate(session.startsAt)),
      ),
      TextCellValue('Total'),
      TextCellValue('Present'),
      TextCellValue('Absent'),
      TextCellValue('Score (%)'),
      TextCellValue('Below Target'),
    ]);
    for (final row in sheet.rows) {
      target.appendRow([
        TextCellValue(row.studentCode),
        TextCellValue(row.name),
        ...sheet.sessions.map(
          (session) => TextCellValue(_shortStatus(row.statuses[session.id])),
        ),
        IntCellValue(row.totalSessions),
        IntCellValue(row.presentCount),
        IntCellValue(row.absentCount),
        TextCellValue(Fmt.percent(row.percentage)),
        TextCellValue(row.atRisk ? 'YES' : 'NO'),
      ]);
    }
    final bytes = excel.save();
    if (bytes == null) {
      throw StateError('Could not build Excel file.');
    }
    return Uint8List.fromList(bytes);
  }

  Future<Uint8List> pdfBytes(
    AttendanceSheet sheet,
    AppLanguage language,
  ) async {
    final regular = await PdfGoogleFonts.notoSansBengaliRegular();
    final bold = await PdfGoogleFonts.notoSansBengaliBold();
    final document = pw.Document();
    final headers = <String>[
      'ID',
      'Name',
      ...sheet.sessions.map((session) => Fmt.shortDate(session.startsAt)),
      'Tot',
      'P',
      'A',
      '%',
    ];
    final data = sheet.rows
        .map(
          (row) => <String>[
            row.studentCode,
            row.name,
            ...sheet.sessions.map(
              (session) => _shortStatus(row.statuses[session.id]),
            ),
            row.totalSessions.toString(),
            row.presentCount.toString(),
            row.absentCount.toString(),
            row.percentage.toStringAsFixed(1),
          ],
        )
        .toList();

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        build: (context) => [
          pw.Text(
            L10n.t('app_title', language),
            style: pw.TextStyle(font: bold, fontSize: 18),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '${sheet.course.code} - ${sheet.course.title}',
            style: pw.TextStyle(font: bold, fontSize: 12),
          ),
          pw.Text(
            '${sheet.course.departmentName} · ${sheet.course.semesterName} · '
            '${sheet.course.termName} · Section ${sheet.course.section}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          if (sheet.sessions.isEmpty)
            pw.Text('No finalized sessions yet.')
          else
            pw.TableHelper.fromTextArray(
              headers: headers,
              data: data,
              headerStyle: pw.TextStyle(font: bold, fontSize: 7),
              cellStyle: pw.TextStyle(font: regular, fontSize: 7),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.indigo50,
              ),
              cellAlignment: pw.Alignment.centerLeft,
              headerAlignment: pw.Alignment.centerLeft,
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.4),
            ),
          pw.SizedBox(height: 10),
          pw.Text(
            'Rule: Score = (Present / Total Sessions) * 100% · Target: ${sheet.threshold}% · Generated ${Fmt.dateTime(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );
    return document.save();
  }

  Future<File> writeTemp(
    AttendanceSheet sheet,
    ExportFormat format,
    AppLanguage language,
  ) async {
    final directory = await getTemporaryDirectory();
    final base =
        '${sheet.course.code}_attendance_${DateTime.now().millisecondsSinceEpoch}';
    switch (format) {
      case ExportFormat.csv:
        final file = File('${directory.path}/$base.csv');
        await file.writeAsString(csvString(sheet, language));
        return file;
      case ExportFormat.xlsx:
        final file = File('${directory.path}/$base.xlsx');
        await file.writeAsBytes(await xlsxBytes(sheet));
        return file;
      case ExportFormat.pdf:
        final file = File('${directory.path}/$base.pdf');
        await file.writeAsBytes(await pdfBytes(sheet, language));
        return file;
    }
  }

  Future<void> share(
    AttendanceSheet sheet,
    ExportFormat format,
    AppLanguage language,
  ) async {
    final file = await writeTemp(sheet, format, language);
    final mime = switch (format) {
      ExportFormat.csv => 'text/csv',
      ExportFormat.xlsx =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ExportFormat.pdf => 'application/pdf',
    };
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mime)],
        subject: '${sheet.course.code} attendance',
      ),
    );
  }

  String _shortStatus(AttendanceStatus? status) => status?.shortLabel ?? 'A';
}
