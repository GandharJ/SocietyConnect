import 'package:flutter/material.dart';

/// Turns a server timestamp into dd/mm/yyyy hh:mm in the phone's time zone.
String formatDate(String iso) {
  final d = DateTime.parse(iso).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}  ${two(d.hour)}:${two(d.minute)}';
}

String statusLabel(String status) => status == 'InProgress' ? 'In progress' : status;

Color statusColor(String status) => switch (status) {
      'Open' => Colors.orange,
      'InProgress' => Colors.blue,
      _ => Colors.green,
    };

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// yyyy-MM-dd from the server to dd/MM/yyyy.
String formatDay(String iso) {
  final p = iso.split('-');
  return '${p[2]}/${p[1]}/${p[0]}';
}

/// Rupees with Indian digit grouping, for example ₹1,25,000.
String money(num value) {
  final text = value.toStringAsFixed(value % 1 == 0 ? 0 : 2);
  final parts = text.split('.');
  final digits = parts[0];
  var grouped = digits;
  if (digits.length > 3) {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    grouped = '${groups.join(',')},$last3';
  }
  return '\u20b9$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

Color billColor(String status) => switch (status) {
      'Paid' => Colors.green,
      'Overdue' => Colors.red,
      _ => Colors.orange,
    };
