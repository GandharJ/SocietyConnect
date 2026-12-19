import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';

/// One complaint with its comments. The admin can also change the status.
class ComplaintDetailScreen extends StatefulWidget {
  const ComplaintDetailScreen(
      {super.key, required this.api, required this.id, required this.isAdmin});

  final Api api;
  final int id;
  final bool isAdmin;

  @override
  State<ComplaintDetailScreen> createState() => _ComplaintDetailScreenState();
}

class _ComplaintDetailScreenState extends State<ComplaintDetailScreen> {
  static const _statuses = ['Open', 'InProgress', 'Resolved'];

  final _comment = TextEditingController();
  Map<String, dynamic>? _complaint;
  List<dynamic> _comments = [];
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    try {
      final detail = await widget.api.complaint(widget.id);
      if (!mounted) return;
      setState(() {
        _complaint = detail['complaint'];
        _comments = detail['comments'];
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  Future<void> _setStatus(String status) async {
    try {
      await widget.api.setComplaintStatus(widget.id, status);
    } on ApiException catch (e) {
      _show(e.message);
    }
    await _load();
  }

  Future<void> _send() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await widget.api.addComment(widget.id, text);
      _comment.clear();
    } on ApiException catch (e) {
      _show(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = _complaint;
    return Scaffold(
      appBar: AppBar(title: const Text('Complaint')),
      body: c == null
          ? Center(child: _error == null
              ? const CircularProgressIndicator()
              : Text(_error!))
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(c['title'],
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text('${c['category']}  •  Flat ${c['flat']}  •  ${c['resident']}\n'
                          '${formatDate(c['createdAt'])}'),
                      const SizedBox(height: 12),
                      Text(c['description']),
                      const SizedBox(height: 16),
                      if (widget.isAdmin)
                        Row(
                          children: [
                            const Text('Status:  '),
                            DropdownButton<String>(
                              value: c['status'],
                              items: [
                                for (final s in _statuses)
                                  DropdownMenuItem<String>(
                                      value: s, child: Text(statusLabel(s))),
                              ],
                              onChanged: (value) {
                                if (value != null) _setStatus(value);
                              },
                            ),
                          ],
                        )
                      else
                        Text(
                          'Status: ${statusLabel(c['status'])}',
                          style: TextStyle(
                              color: statusColor(c['status']),
                              fontWeight: FontWeight.bold),
                        ),
                      const Divider(height: 32),
                      Text('Comments',
                          style: Theme.of(context).textTheme.titleMedium),
                      if (_comments.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text('No comments yet'),
                        ),
                      for (final m in _comments)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(m['text']),
                          subtitle: Text(
                              '${m['author']} (${m['role']})  •  ${formatDate(m['createdAt'])}'),
                        ),
                    ],
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _comment,
                            maxLength: 500,
                            decoration: const InputDecoration(
                                hintText: 'Write a comment',
                                counterText: ''),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Send',
                          icon: const Icon(Icons.send),
                          onPressed: _sending ? null : _send,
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
