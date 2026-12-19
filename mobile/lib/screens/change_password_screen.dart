import 'package:flutter/material.dart';

import '../api.dart';

/// Shown after the first login with a temporary password. Pops true when done.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.api});

  final Api api;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_new.text.length < 8) {
      _show('New password must be at least 8 characters');
      return;
    }
    if (_new.text != _repeat.text) {
      _show('The two new passwords do not match');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.api.changePassword(_current.text, _new.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      _show(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Choose a new password')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('You logged in with a temporary password. '
              'Please choose your own before continuing.'),
          TextField(
            controller: _current,
            obscureText: true,
            decoration:
                const InputDecoration(labelText: 'Temporary password'),
          ),
          TextField(
            controller: _new,
            obscureText: true,
            decoration: const InputDecoration(
                labelText: 'New password (at least 8 characters)'),
          ),
          TextField(
            controller: _repeat,
            obscureText: true,
            decoration:
                const InputDecoration(labelText: 'Repeat new password'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Save password'),
          ),
        ],
      ),
    );
  }
}
