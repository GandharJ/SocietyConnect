import 'package:flutter/material.dart';

import '../api.dart';

class AddResidentScreen extends StatefulWidget {
  const AddResidentScreen({super.key, required this.api});

  final Api api;

  @override
  State<AddResidentScreen> createState() => _AddResidentScreenState();
}

class _AddResidentScreenState extends State<AddResidentScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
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
    _password.dispose();
    super.dispose();
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadFlats() async {
    try {
      final flats = await widget.api.flats();
      if (mounted) setState(() => _flats = flats);
    } on ApiException catch (e) {
      _show(e.message);
    }
  }

  Future<void> _save() async {
    if (_flatId == null || _name.text.trim().isEmpty) {
      _show('Choose a flat and enter the name');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.api.addResident(_name.text.trim(), _phone.text.trim(),
          _flatId!, _password.text);
      if (!mounted) return;
      // Show the details once, so the admin can pass them to the resident.
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Resident added'),
          content: Text('Tell ${_name.text.trim()} to log in with:\n\n'
              'Phone: ${_phone.text.trim()}\n'
              'Temporary password: ${_password.text}\n\n'
              'They will be asked to choose their own password.'),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Done')),
          ],
        ),
      );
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
      appBar: AppBar(title: const Text('Add resident')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          DropdownButton<int>(
            isExpanded: true,
            hint: const Text('Flat'),
            value: _flatId,
            items: [
              for (final f in _flats)
                DropdownMenuItem<int>(value: f['id'], child: Text(f['number'])),
            ],
            onChanged: (value) => setState(() => _flatId = value),
          ),
          TextField(
            controller: _name,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Full name'),
          ),
          TextField(
            controller: _phone,
            maxLength: 10,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
                labelText: 'Phone number (10 digits)'),
          ),
          TextField(
            controller: _password,
            decoration: const InputDecoration(
                labelText: 'Temporary password (at least 8 characters)'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Add resident'),
          ),
        ],
      ),
    );
  }
}
