import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

DateTime? readDate(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

final _dateTime = DateFormat('d MMM, h:mm a');
final _date = DateFormat('d MMM yyyy');

String formatDateTime(DateTime? value) => value == null ? '—' : _dateTime.format(value);

String formatDate(DateTime? value) => value == null ? '—' : _date.format(value);

/// "Today, 4:10 PM", "Yesterday, 9:02 AM" or "12 Mar, 4:10 PM".
String formatWhen(DateTime? value) {
  if (value == null) return '—';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(value.year, value.month, value.day);
  final time = DateFormat('h:mm a').format(value);
  if (day == today) return 'Today, $time';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, $time';
  return _dateTime.format(value);
}

/// 75 -> "1m 15s", 3700 -> "1h 1m"
String formatDuration(int seconds) {
  if (seconds <= 0) return '0s';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) return '${h}h ${m}m';
  if (m > 0) return '${m}m ${s}s';
  return '${s}s';
}

/// Media-player style clock: 65s -> "1:05"
String formatClock(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Keeps digits only and drops a leading +91 / 91 / 0 so numbers are stored
/// the same way no matter how they were typed.
String normalizePhone(String input) {
  var digits = input.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 12 && digits.startsWith('91')) digits = digits.substring(2);
  if (digits.length == 11 && digits.startsWith('0')) digits = digits.substring(1);
  return digits;
}

String displayPhone(String phone) {
  if (phone.length != 10) return phone;
  return '+91 ${phone.substring(0, 5)} ${phone.substring(5)}';
}
