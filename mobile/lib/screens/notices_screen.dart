import 'package:flutter/material.dart';

import '../api.dart';

/// Full screen with the society's notices (for residents and guards).
class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key, required this.api});

  final Api api;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notices')),
      body: NoticesView(api: api, canEdit: false),
    );
  }
}

/// The list of notices. The admin (canEdit) can also post and delete.
class NoticesView extends StatefulWidget {
  const NoticesView({super.key, required this.api, required this.canEdit});

  final Api api;
  final bool canEdit;

  @override
  State<NoticesView> createState() => _NoticesViewState();
}

class _NoticesViewState extends State<NoticesView> {
  List<dynamic> _notices = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    try {
      final notices = await widget.api.notices();
      if (!mounted) return;
      setState(() {
        _notices = notices;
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

  String _date(String iso) {
    final d = DateTime.parse(iso).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}  ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _add() async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => const _NoticeDialog(),
    );
    if (result == null) return;

    try {
      await widget.api.addNotice(result[0].trim(), result[1].trim());
    } on ApiException catch (e) {
      _show(e.message);
    }
    await _load();
  }

  Future<void> _delete(Map<String, dynamic> notice) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete notice?'),
        content: Text(notice['title']),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteNotice(notice['id']);
    } on ApiException catch (e) {
      _show(e.message);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: widget.canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.campaign),
              label: const Text('New notice'),
              onPressed: _add,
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
            if (!_loading && _error == null && _notices.isEmpty)
              const ListTile(title: Text('No notices yet')),
            for (final n in _notices)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: ListTile(
                  title: Text(n['title'],
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(n['body']),
                      const SizedBox(height: 8),
                      Text(_date(n['createdAt']),
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                  trailing: widget.canEdit
                      ? IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(n),
                        )
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The "New notice" pop-up. It owns its text boxes and disposes them only
/// after the pop-up has fully closed.
class _NoticeDialog extends StatefulWidget {
  const _NoticeDialog();

  @override
  State<_NoticeDialog> createState() => _NoticeDialogState();
}

class _NoticeDialogState extends State<_NoticeDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New notice'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            TextField(
              controller: _body,
              maxLength: 1000,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, [_title.text, _body.text]),
            child: const Text('Post')),
      ],
    );
  }
}
