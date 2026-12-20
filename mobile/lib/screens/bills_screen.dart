import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';

/// A resident's maintenance bills for their flat.
class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key, required this.api});

  final Api api;

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  List<dynamic> _bills = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bills = await widget.api.myBills();
      if (!mounted) return;
      setState(() {
        _bills = bills;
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

  @override
  Widget build(BuildContext context) {
    num outstanding = 0;
    for (final b in _bills) {
      if (b['status'] != 'Paid') outstanding += b['total'] as num;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Maintenance bills')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(_error!)),
            if (!_loading && _error == null)
              Card(
                margin: const EdgeInsets.all(12),
                child: ListTile(
                  title: const Text('Total to pay'),
                  subtitle: const Text(
                      'Bills unpaid for more than 2 months after the due date '
                      'get a one-time 12% fine.'),
                  trailing: Text(
                    money(outstanding),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: outstanding > 0 ? Colors.red : Colors.green),
                  ),
                ),
              ),
            if (!_loading && _error == null && _bills.isEmpty)
              const ListTile(title: Text('No bills yet')),
            for (final b in _bills)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: ListTile(
                  title: Text(
                      '${monthNames[b['month'] - 1]} ${b['year']}  •  ${money(b['total'])}'),
                  subtitle: Text([
                    'Amount ${money(b['amount'])}',
                    if ((b['fine'] as num) > 0) 'Late fine ${money(b['fine'])}',
                    if (b['status'] == 'Paid')
                      'Paid on ${formatDay(b['paidOn'])} (${b['method']})'
                    else
                      'Due ${formatDay(b['dueDate'])}',
                  ].join('\n')),
                  isThreeLine: true,
                  trailing: Text(
                    b['status'],
                    style: TextStyle(
                        color: billColor(b['status']),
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
