import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../api.dart';
import '../format.dart';
import 'passes_screen.dart' show passColor;

/// Shows a pass with its QR code so the resident can send it to the guest.
class PassDetailScreen extends StatefulWidget {
  const PassDetailScreen({super.key, required this.api, required this.pass});

  final Api api;
  final Map<String, dynamic> pass;

  @override
  State<PassDetailScreen> createState() => _PassDetailScreenState();
}

class _PassDetailScreenState extends State<PassDetailScreen> {
  late String _status = widget.pass['status'];
  final _qrKey = GlobalKey();

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String get _message {
    final p = widget.pass;
    return 'SocietyConnect visitor pass for ${p['guestName']}\n'
        'Flat ${p['flat']}\n'
        'Code: ${p['code']}\n'
        'Valid ${formatDay(p['validFrom'])} to ${formatDay(p['validTo'])}\n'
        'Show this code or QR at the gate.';
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _message));
    _toast('Copied. Paste it into WhatsApp or a message.');
  }

  /// Turns the QR card into a picture and opens the phone's share sheet
  /// (WhatsApp, Messages, ...), so the guest receives the QR itself.
  Future<void> _share() async {
    try {
      final boundary =
          _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        _toast('Could not create the picture. Try again.');
        return;
      }
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        _toast('Could not create the picture. Try again.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/pass_${widget.pass['code']}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)], text: _message);
    } catch (_) {
      _toast('Could not share. Use "Copy details" and send the code instead.');
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel this pass?'),
        content: Text('${widget.pass['guestName']} will not be let in with it.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Cancel pass')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.cancelPass(widget.pass['id']);
      if (mounted) setState(() => _status = 'Cancelled');
    } on ApiException catch (e) {
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pass;
    return Scaffold(
      appBar: AppBar(title: const Text('Visitor pass')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(p['guestName'], style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            _status,
            style: TextStyle(
                color: passColor(_status), fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          // Everything inside this boundary is what gets shared as a picture.
          Center(
            child: RepaintBoundary(
              key: _qrKey,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Visitor pass for ${p['guestName']}',
                      style: const TextStyle(
                          color: Colors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Flat ${p['flat']}  \u2022  ${formatDay(p['validFrom'])} to ${formatDay(p['validTo'])}',
                      style: const TextStyle(color: Colors.black87),
                    ),
                    const SizedBox(height: 12),
                    QrImageView(data: 'SC:${p['code']}', size: 220),
                    const SizedBox(height: 8),
                    Text(
                      p['code'],
                      style: const TextStyle(
                          color: Colors.black,
                          fontSize: 32,
                          letterSpacing: 6,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('Valid ${formatDay(p['validFrom'])} to ${formatDay(p['validTo'])}\n'
              'Entries: ${p['maxUses']} allowed'),
          const SizedBox(height: 24),
          FilledButton.icon(
            icon: const Icon(Icons.share),
            label: const Text('Share QR and details'),
            onPressed: _share,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copy details as text'),
            onPressed: _copy,
          ),
          if (_status == 'Valid' || _status == 'Not started')
            TextButton(onPressed: _cancel, child: const Text('Cancel this pass')),
        ],
      ),
    );
  }
}
