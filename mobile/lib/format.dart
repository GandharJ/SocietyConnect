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
