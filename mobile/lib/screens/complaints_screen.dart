import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import 'complaint_detail_screen.dart';
import 'new_complaint_screen.dart';

/// Full screen for a resident's own complaints.
class ComplaintsScreen extends StatelessWidget {
  const ComplaintsScreen({super.key, required this.api});

  final Api api;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My complaints')),
      body: ComplaintsView(api: api, isAdmin: false),
    );
  }
}

/// The list of complaints. Residents see their own and can raise new ones.
/// The admin sees every complaint in the society.
class ComplaintsView extends StatefulWidget {
  const ComplaintsView({super.key, required this.api, required this.isAdmin});

  final Api api;
  final bool isAdmin;

  @override
  State<ComplaintsView> createState() => _ComplaintsViewState();
}

class _ComplaintsViewState extends State<ComplaintsView> {
  List<dynamic> _complaints = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final complaints = await widget.api.complaints();
      if (!mounted) return;
      setState(() {
        _complaints = complaints;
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
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NewComplaintScreen(api: widget.api)),
    );
    await _load();
  }

  Future<void> _open(Map<String, dynamic> c) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ComplaintDetailScreen(
            api: widget.api, id: c['id'], isAdmin: widget.isAdmin),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: widget.isAdmin
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('New complaint'),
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
            if (!_loading && _error == null && _complaints.isEmpty)
              const ListTile(title: Text('No complaints')),
            for (final c in _complaints)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: ListTile(
                  onTap: () => _open(c),
                  title: Text(c['title']),
                  subtitle: Text(widget.isAdmin
                      ? '${c['category']}  •  Flat ${c['flat']}  •  ${c['resident']}\n${formatDate(c['createdAt'])}'
                      : '${c['category']}  •  ${formatDate(c['createdAt'])}'),
                  isThreeLine: widget.isAdmin,
                  trailing: Text(
                    statusLabel(c['status']),
                    style: TextStyle(
                        color: statusColor(c['status']),
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
