import 'package:flutter/material.dart';

import '../api.dart';

class NewComplaintScreen extends StatefulWidget {
  const NewComplaintScreen({super.key, required this.api});

  final Api api;

  @override
  State<NewComplaintScreen> createState() => _NewComplaintScreenState();
}

class _NewComplaintScreenState extends State<NewComplaintScreen> {
  static const _categories = [
    'Water',
    'Electricity',
    'Lift',
    'Cleaning',
    'Security',
    'Other',
  ];

  final _title = TextEditingController();
  final _description = TextEditingController();
  String? _category;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_category == null ||
        _title.text.trim().isEmpty ||
        _description.text.trim().isEmpty) {
      _show('Choose a category and fill in the title and description');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.api.addComplaint(
          _category!, _title.text.trim(), _description.text.trim());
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
      appBar: AppBar(title: const Text('New complaint')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          DropdownButton<String>(
            isExpanded: true,
            hint: const Text('Category'),
            value: _category,
            items: [
              for (final c in _categories)
                DropdownMenuItem<String>(value: c, child: Text(c)),
            ],
            onChanged: (value) => setState(() => _category = value),
          ),
          TextField(
            controller: _title,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          TextField(
            controller: _description,
            maxLength: 1000,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Describe the problem'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Submit complaint'),
          ),
        ],
      ),
    );
  }
}
