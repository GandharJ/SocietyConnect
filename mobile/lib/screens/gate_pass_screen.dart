import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import 'scanner_screen.dart';

/// Guard: look up a pass by typing or scanning its code, then check the guest in.
class GatePassScreen extends StatefulWidget {
  const GatePassScreen({super.key, required this.api});

  final Api api;

  @override
  State<GatePassScreen> createState() => _GatePassScreenState();
}

class _GatePassScreenState extends State<GatePassScreen> {
  final _code = TextEditingController();
  Map<String, dynamic>? _pass;
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final code = _code.text.trim();
    setState(() {
      _busy = true;
      _pass = null;
      _message = null;
    });
    try {
      final pass = await widget.api.lookupPass(code);
      if (mounted) setState(() => _pass = pass);
    } on ApiException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (scanned == null) return;
    // The QR holds "SC:123456". A plain 6-digit code works too.
    final code = scanned.startsWith('SC:') ? scanned.substring(3) : scanned;
    _code.text = code.trim();
    await _lookup();
  }

  Future<void> _checkIn() async {
    final pass = _pass;
    if (pass == null) return;
    setState(() => _busy = true);
    try {
      await widget.api.redeemPass(pass['code']);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${pass['guestName']} checked in')));
      _code.clear();
      setState(() {
        _pass = null;
        _message = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pass = _pass;
    final valid = pass != null && pass['status'] == 'Valid';
    return Scaffold(
      appBar: AppBar(title: const Text('Check a visitor pass')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: _code,
            maxLength: 6,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '6-digit code'),
            onSubmitted: (_) => _lookup(),
          ),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                    onPressed: _busy ? null : _lookup,
                    child: const Text('Look up')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan QR'),
                  onPressed: _busy ? null : _scan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (_message != null)
            ListTile(
              leading: const Icon(Icons.error_outline, color: Colors.red),
              title: Text(_message!),
            ),
          if (pass != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pass['guestName'],
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text('Visiting flat ${pass['flat']} (${pass['resident']})'),
                    Text('Valid ${formatDay(pass['validFrom'])} to ${formatDay(pass['validTo'])}'),
                    Text('Entries used: ${pass['uses']} of ${pass['maxUses']}'),
                    const SizedBox(height: 8),
                    Text(
                      pass['status'],
                      style: TextStyle(
                          color: valid ? Colors.green : Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 18),
                    ),
                    const SizedBox(height: 12),
                    if (valid)
                      FilledButton.icon(
                        icon: const Icon(Icons.login),
                        label: const Text('Check in'),
                        onPressed: _busy ? null : _checkIn,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
