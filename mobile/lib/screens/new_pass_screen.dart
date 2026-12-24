import 'package:flutter/material.dart';

import '../api.dart';

/// Creates a pass. Pops with the new pass when done.
class NewPassScreen extends StatefulWidget {
  const NewPassScreen({super.key, required this.api});

  final Api api;

  @override
  State<NewPassScreen> createState() => _NewPassScreenState();
}

class _NewPassScreenState extends State<NewPassScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now();
  int _uses = 1;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String _two(int n) => n.toString().padLeft(2, '0');
  String _iso(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
  String _show(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pick({required bool start}) async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _from : _to,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
      }
    });
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      _toast('Enter the guest name');
      return;
    }
    setState(() => _busy = true);
    try {
      final pass = await widget.api.createPass(_name.text.trim(),
          _phone.text.trim(), _iso(_from), _iso(_to), _uses);
      if (mounted) Navigator.pop(context, pass);
    } on ApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New visitor pass')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: _name,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Guest name'),
          ),
          TextField(
            controller: _phone,
            maxLength: 15,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Guest phone (optional)'),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: const Text('Valid from'),
            trailing: Text(_show(_from)),
            onTap: () => _pick(start: true),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: const Text('Valid until'),
            trailing: Text(_show(_to)),
            onTap: () => _pick(start: false),
          ),
          DropdownButton<int>(
            isExpanded: true,
            value: _uses,
            items: const [
              DropdownMenuItem(value: 1, child: Text('Single entry')),
              DropdownMenuItem(value: 2, child: Text('Up to 2 entries')),
              DropdownMenuItem(value: 5, child: Text('Up to 5 entries')),
              DropdownMenuItem(value: 10, child: Text('Up to 10 entries')),
              DropdownMenuItem(value: 20, child: Text('Up to 20 entries')),
            ],
            onChanged: (value) => setState(() => _uses = value ?? 1),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Create pass'),
          ),
        ],
      ),
    );
  }
}
