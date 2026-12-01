import 'package:csv/csv.dart';

class ParsedStudentId {
  const ParsedStudentId({
    required this.studentId,
    this.fullName = '',
    this.sessionLabel = '',
  });

  final String studentId;
  final String fullName;
  final String sessionLabel;
}

class CsvParseResult {
  const CsvParseResult({required this.rows, required this.errors});

  final List<ParsedStudentId> rows;
  final List<String> errors;
}

class StudentIdCsvParser {
  static CsvParseResult parse(String content) {
    final cleaned = content.replaceFirst('\uFEFF', '').trim();
    if (cleaned.isEmpty) {
      return const CsvParseResult(rows: [], errors: ['CSV file is empty.']);
    }

    final rawRows = const CsvDecoder().convert(cleaned);

    final rows = <ParsedStudentId>[];
    final errors = <String>[];
    final seen = <String>{};
    var idIndex = 0;
    var nameIndex = 1;
    var sessionIndex = 2;
    var start = 0;

    if (rawRows.isNotEmpty) {
      final header = rawRows.first
          .map((cell) => cell.toString().trim().toLowerCase())
          .toList();
      final hasHeader = header.any(
        (cell) =>
            cell.contains('student') ||
            cell == 'id' ||
            cell.contains('name') ||
            cell.contains('roll'),
      );
      if (hasHeader) {
        start = 1;
        final foundId = header.indexWhere(
          (cell) =>
              cell.contains('student_id') ||
              cell.contains('student id') ||
              cell == 'id' ||
              cell.contains('roll'),
        );
        final foundName = header.indexWhere((cell) => cell.contains('name'));
        final foundSession = header.indexWhere(
          (cell) => cell.contains('session') || cell.contains('batch'),
        );
        idIndex = foundId >= 0 ? foundId : 0;
        nameIndex = foundName;
        sessionIndex = foundSession;
      }
    }

    for (var i = start; i < rawRows.length; i++) {
      final row = rawRows[i];
      if (row.every((cell) => cell.toString().trim().isEmpty)) continue;
      final id = idIndex < row.length ? row[idIndex].toString().trim() : '';
      if (id.isEmpty) {
        errors.add('Line ${i + 1}: missing student ID.');
        continue;
      }
      if (seen.contains(id)) {
        errors.add('Line ${i + 1}: duplicate student ID $id skipped.');
        continue;
      }
      seen.add(id);
      final name = nameIndex >= 0 && nameIndex < row.length
          ? row[nameIndex].toString().trim()
          : '';
      final session = sessionIndex >= 0 && sessionIndex < row.length
          ? row[sessionIndex].toString().trim()
          : '';
      rows.add(
        ParsedStudentId(studentId: id, fullName: name, sessionLabel: session),
      );
    }

    return CsvParseResult(rows: rows, errors: errors);
  }
}
