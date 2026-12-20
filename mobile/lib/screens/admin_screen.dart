import 'package:flutter/material.dart';

import '../api.dart';
import 'add_resident_screen.dart';
import 'admin_bills_view.dart';
import 'complaints_screen.dart';
import 'home_screen.dart';
import 'notices_screen.dart';

/// Admin home: a Flats tab and a Residents tab.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key, required this.api, required this.name});

  final Api api;
  final String name;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(name),
          actions: [
            IconButton(
              tooltip: 'Visitor history',
              icon: const Icon(Icons.history),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      HomeScreen(api: api, name: 'Visitor history', role: 'Admin'),
                ),
              ),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [Tab(text: 'Flats'), Tab(text: 'Residents'), Tab(text: 'Notices'),
              Tab(text: 'Complaints'),
              Tab(text: 'Bills')],
          ),
        ),
        body: TabBarView(
          children: [
            _FlatsTab(api: api),
            _ResidentsTab(api: api),
            NoticesView(api: api, canEdit: true),
            ComplaintsView(api: api, isAdmin: true),
            AdminBillsView(api: api),
          ],
        ),
      ),
    );
  }
}

void _show(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class _FlatsTab extends StatefulWidget {
  const _FlatsTab({required this.api});

  final Api api;

  @override
  State<_FlatsTab> createState() => _FlatsTabState();
}

class _FlatsTabState extends State<_FlatsTab> {
  List<dynamic> _flats = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final flats = await widget.api.adminFlats();
      if (!mounted) return;
      setState(() {
        _flats = flats;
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

  Future<void> _add() async {
    final number = await showDialog<String>(
      context: context,
      builder: (_) => const _FlatDialog(),
    );
    if (number == null || number.trim().isEmpty) return;

    try {
      await widget.api.addFlat(number.trim());
    } on ApiException catch (e) {
      if (mounted) _show(context, e.message);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add flat'),
        onPressed: _add,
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
            if (!_loading && _error == null && _flats.isEmpty)
              const ListTile(title: Text('No flats yet')),
            for (final f in _flats)
              ListTile(
                leading: const Icon(Icons.home_outlined),
                title: Text(f['number']),
                subtitle: Text('${f['residents']} active resident(s)'),
              ),
          ],
        ),
      ),
    );
  }
}

class _ResidentsTab extends StatefulWidget {
  const _ResidentsTab({required this.api});

  final Api api;

  @override
  State<_ResidentsTab> createState() => _ResidentsTabState();
}

class _ResidentsTabState extends State<_ResidentsTab> {
  List<dynamic> _residents = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final residents = await widget.api.residents();
      if (!mounted) return;
      setState(() {
        _residents = residents;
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

  Future<void> _add() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddResidentScreen(api: widget.api)),
    );
    await _load();
  }

  Future<void> _toggle(Map<String, dynamic> r, bool active) async {
    if (!active) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Deactivate resident?'),
          content: Text(
              '${r['name']} will be logged out and will not be able to log in.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Deactivate')),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await widget.api.setResidentActive(r['id'], active);
    } on ApiException catch (e) {
      if (mounted) _show(context, e.message);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.person_add),
        label: const Text('Add resident'),
        onPressed: _add,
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
            if (!_loading && _error == null && _residents.isEmpty)
              const ListTile(title: Text('No residents yet')),
            for (final r in _residents)
              ListTile(
                enabled: r['isActive'] == true,
                title: Text(r['name']),
                subtitle: Text('Flat ${r['flat']}  •  ${r['phone']}'),
                trailing: Switch(
                  value: r['isActive'] == true,
                  onChanged: (value) => _toggle(r, value),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The "Add flat" pop-up. It owns its text box and disposes it only after
/// the pop-up has fully closed.
class _FlatDialog extends StatefulWidget {
  const _FlatDialog();

  @override
  State<_FlatDialog> createState() => _FlatDialogState();
}

class _FlatDialogState extends State<_FlatDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add flat'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 20,
        decoration: const InputDecoration(labelText: 'Flat number, e.g. A-103'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text),
            child: const Text('Add')),
      ],
    );
  }
}
