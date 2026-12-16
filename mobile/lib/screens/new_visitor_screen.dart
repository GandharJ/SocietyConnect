import 'package:flutter/material.dart';

import '../api.dart';

class NewVisitorScreen extends StatefulWidget {
  const NewVisitorScreen({super.key, required this.api});

  final Api api;

  @override
  State<NewVisitorScreen> createState() => _NewVisitorScreenState();
}

class _NewVisitorScreenState extends State<NewVisitorScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _purpose = TextEditingController();
  List<dynamic> _flats = [];
  int? _flatId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadFlats();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _purpose.dispose();
    super.dispose();
  }

  Future<void> _loadFlats() async {
    try {
      final flats = await widget.api.flats();
      if (mounted) setState(() => _flats = flats);
    } on ApiException catch (e) {
      _show(e.message);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_flatId == null ||
        _name.text.trim().isEmpty ||
        _purpose.text.trim().isEmpty) {
      _show('Choose a flat and enter the name and purpose');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.api.addVisitor(_flatId!, _name.text.trim(),
          _phone.text.trim(), _purpose.text.trim());
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      _show(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New visitor')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          DropdownButton<int>(
            isExpanded: true,
            hint: const Text('Flat'),
            value: _flatId,
            items: [
              for (final f in _flats)
                DropdownMenuItem<int>(
                    value: f['id'], child: Text(f['number'])),
            ],
            onChanged: (value) => setState(() => _flatId = value),
          ),
          TextField(
            controller: _name,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Visitor name'),
          ),
          TextField(
            controller: _phone,
            maxLength: 15,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone (optional)'),
          ),
          TextField(
            controller: _purpose,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Purpose'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Ask resident for approval'),
          ),
        ],
      ),
    );
  }
}
