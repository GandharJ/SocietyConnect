import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import 'new_pass_screen.dart';
import 'pass_detail_screen.dart';

Color passColor(String status) => switch (status) {
      'Valid' => Colors.green,
      'Not started' => Colors.orange,
      _ => Colors.grey,
    };

/// A resident's visitor passes.
class PassesScreen extends StatefulWidget {
  const PassesScreen({super.key, required this.api});

  final Api api;

  @override
  State<PassesScreen> createState() => _PassesScreenState();
}

class _PassesScreenState extends State<PassesScreen> {
  List<dynamic> _passes = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final passes = await widget.api.myPasses();
      if (!mounted) return;
      setState(() {
        _passes = passes;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _new() async {
    final created = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => NewPassScreen(api: widget.api)),
    );
    await _load();
    if (created != null && mounted) await _open(created);
  }

  Future<void> _open(Map<String, dynamic> pass) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => PassDetailScreen(api: widget.api, pass: pass)),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Visitor passes')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('New pass'),
        onPressed: _new,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(_error!)),
            if (!_loading && _error == null && _passes.isEmpty)
              const ListTile(
                  title: Text('No passes yet. Tap New pass to invite a guest.')),
            for (final p in _passes)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: ListTile(
                  onTap: () => _open(p),
                  leading: const Icon(Icons.qr_code_2),
                  title: Text(p['guestName']),
                  subtitle: Text(
                      'Code ${p['code']}  •  ${formatDay(p['validFrom'])} to ${formatDay(p['validTo'])}\n'
                      'Used ${p['uses']} of ${p['maxUses']}'),
                  isThreeLine: true,
                  trailing: Text(p['status'],
                      style: TextStyle(
                          color: passColor(p['status']),
                          fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
