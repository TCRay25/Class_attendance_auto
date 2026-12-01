import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/csv_parser.dart';

void main() {
  test('parses a CSV with a header', () {
    final result = StudentIdCsvParser.parse(
      'student_id,name,session\n'
      '2021001,Ayesha Siddika,2021\n'
      '2021002,Rafi Ahmed,2021\n',
    );
    expect(result.errors, isEmpty);
    expect(result.rows, hasLength(2));
    expect(result.rows.first.studentId, '2021001');
    expect(result.rows.first.fullName, 'Ayesha Siddika');
    expect(result.rows.first.sessionLabel, '2021');
  });

  test('parses a plain one-ID-per-line list and strips BOM', () {
    final result = StudentIdCsvParser.parse('\uFEFF2021001\n2021002\n');
    expect(result.errors, isEmpty);
    expect(result.rows.map((row) => row.studentId), ['2021001', '2021002']);
  });

  test('reports duplicate IDs', () {
    final result = StudentIdCsvParser.parse('2021001\n2021001\n');
    expect(result.rows, hasLength(1));
    expect(result.errors.single, contains('duplicate'));
  });

  test('reports empty files', () {
    final result = StudentIdCsvParser.parse('   ');
    expect(result.rows, isEmpty);
    expect(result.errors.single, contains('empty'));
  });

  test('reports rows with a missing ID', () {
    final result = StudentIdCsvParser.parse(
      'student_id,name\n'
      ',Missing ID\n'
      '2021002,Valid\n',
    );
    expect(result.rows, hasLength(1));
    expect(result.errors.single, contains('missing student ID'));
  });
}
