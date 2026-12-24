import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import 'bills_screen.dart';
import 'complaints_screen.dart';
import 'gate_pass_screen.dart';
import 'passes_screen.dart';
import 'new_visitor_screen.dart';
import 'notices_screen.dart';

/// The visitor list. The buttons shown depend on the user's role.
class HomeScreen extends StatefulWidget {
  const HomeScreen(
      {super.key, required this.api, required this.name, required this.role});

  final Api api;
  final String name;
  final String role;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<dynamic> _visitors = [];
  String? _error;
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    // Check for changes every 5 seconds. Live updates (SignalR) can come later.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final visitors = await widget.api.visitors();
      if (!mounted) return;
      setState(() {
        _visitors = visitors;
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

  Future<void> _act(int id, String action) async {
    try {
      await widget.api.act(id, action);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
    await _load();
  }

  List<Widget> _buttons(Map<String, dynamic> v) {
    Widget button(String label, String action) => TextButton(
        onPressed: () => _act(v['id'], action), child: Text(label));

    return switch ((widget.role, v['status'])) {
      ('Resident', 'Pending') => [
          button('Reject', 'reject'),
          button('Approve', 'approve'),
        ],
      ('Guard', 'Approved') => [button('Check in', 'checkin')],
      ('Guard', 'CheckedIn') => [button('Check out', 'checkout')],
      _ => [],
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name),
        actions: [
          if (widget.role == 'Resident')
            IconButton(
              tooltip: 'Visitor passes',
              icon: const Icon(Icons.qr_code_2),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => PassesScreen(api: widget.api)),
              ),
            ),
          if (widget.role == 'Guard')
            IconButton(
              tooltip: 'Check a pass',
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => GatePassScreen(api: widget.api)),
                );
                await _load();
              },
            ),
          if (widget.role == 'Resident')
            IconButton(
              tooltip: 'Maintenance bills',
              icon: const Icon(Icons.receipt_long_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => BillsScreen(api: widget.api)),
              ),
            ),
          if (widget.role == 'Resident')
            IconButton(
              tooltip: 'Complaints',
              icon: const Icon(Icons.report_problem_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ComplaintsScreen(api: widget.api)),
              ),
            ),
          // The admin reaches notices from the admin screen instead.
          if (widget.role != 'Admin')
            IconButton(
              tooltip: 'Notices',
              icon: const Icon(Icons.campaign_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => NoticesScreen(api: widget.api)),
              ),
            ),
        ],
      ),
      floatingActionButton: widget.role == 'Guard'
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.person_add),
              label: const Text('New visitor'),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => NewVisitorScreen(api: widget.api)),
                );
                await _load();
              },
            )
          : null,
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
            if (!_loading && _error == null && _visitors.isEmpty)
              const ListTile(title: Text('No visitors yet')),
            for (final v in _visitors)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  children: [
                    ListTile(
                      title: Text('${v['name']}  •  Flat ${v['flat']}'),
                      subtitle: Text('${v['purpose']}  •  ${v['phone']}'),
                      trailing: Text(v['status']),
                    ),
                    if (_buttons(v).isNotEmpty)
                      Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: _buttons(v)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
