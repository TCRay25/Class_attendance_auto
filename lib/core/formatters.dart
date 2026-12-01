import 'package:intl/intl.dart';

class Fmt {
  static final DateFormat _date = DateFormat('dd MMM yyyy');
  static final DateFormat _dateTime = DateFormat('dd MMM, hh:mm a');
  static final DateFormat _time = DateFormat('hh:mm a');
  static final DateFormat _shortDate = DateFormat('dd/MM');

  static String date(DateTime value) => _date.format(value);
  static String dateTime(DateTime value) => _dateTime.format(value);
  static String time(DateTime value) => _time.format(value);
  static String shortDate(DateTime value) => _shortDate.format(value);
  static String percent(double value) => '${value.toStringAsFixed(1)}%';
  static String count(int value, String label) => '$value $label';

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}
