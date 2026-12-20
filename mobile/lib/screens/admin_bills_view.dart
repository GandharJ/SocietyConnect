import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';

/// Admin: choose a month, create its bills, see who has paid, mark payments.
class AdminBillsView extends StatefulWidget {
  const AdminBillsView({super.key, required this.api});

  final Api api;

  @override
  State<AdminBillsView> createState() => _AdminBillsViewState();
}

class _AdminBillsViewState extends State<AdminBillsView> {
  late int _year;
  late int _month;
  bool _unpaidOnly = false;
  num _amount = 0;
  List<dynamic> _bills = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _load();
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    try {
      final settings = await widget.api.billingSettings();
      final bills = await widget.api.adminBills(_year, _month, _unpaidOnly);
      if (!mounted) return;
      setState(() {
        _amount = settings['amount'];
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

  void _moveMonth(int delta) {
    final index = _year * 12 + (_month - 1) + delta;
    setState(() {
      _year = index ~/ 12;
      _month = index % 12 + 1;
      _loading = true;
    });
    _load();
  }

  Future<num?> _askAmount(String title, num initial) {
    return showDialog<num>(
      context: context,
      builder: (_) => _AmountDialog(title: title, initial: initial),
    );
  }

  Future<void> _changeMonthlyAmount() async {
    final amount = await _askAmount('Monthly amount per flat', _amount);
    if (amount == null) return;
    try {
      await widget.api.setMonthlyAmount(amount);
      _show('New bills will use ${money(amount)}. Existing bills are unchanged.');
    } on ApiException catch (e) {
      _show(e.message);
    }
    await _load();
  }

  Future<void> _generate() async {
    try {
      final result = await widget.api.generateBills(_year, _month);
      _show('Created ${result['created']} bill(s), '
          '${result['skipped']} already existed.');
    } on ApiException catch (e) {
      _show(e.message);
    }
    await _load();
  }

  Future<void> _pay(Map<String, dynamic> bill) async {
    final result = await showDialog<Map<String, String?>>(
      context: context,
      builder: (_) => _PayDialog(bill: bill),
    );
    if (result == null) return;
    try {
      await widget.api.payBill(bill['id'], result['method']!, result['date']);
    } on ApiException catch (e) {
      _show(e.message);
    }
    await _load();
  }

  Future<void> _changeBillAmount(Map<String, dynamic> bill) async {
    final amount =
        await _askAmount('Amount for flat ${bill['flat']}', bill['amount']);
    if (amount == null) return;
    try {
      await widget.api.setBillAmount(bill['id'], amount);
    } on ApiException catch (e) {
      _show(e.message);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    num toCollect = 0;
    for (final b in _bills) {
      if (b['status'] != 'Paid') toCollect += b['total'] as num;
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (_loading) const LinearProgressIndicator(),
            ListTile(
              title: Text('Monthly amount per flat: ${money(_amount)}'),
              trailing: TextButton(
                  onPressed: _changeMonthlyAmount, child: const Text('Change')),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _moveMonth(-1)),
                Text('${monthNames[_month - 1]} $_year',
                    style: Theme.of(context).textTheme.titleMedium),
                IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _moveMonth(1)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.tonal(
                      onPressed: _generate,
                      child: const Text('Create bills for this month')),
                  FilterChip(
                    label: const Text('Unpaid only'),
                    selected: _unpaidOnly,
                    onSelected: (value) {
                      setState(() {
                        _unpaidOnly = value;
                        _loading = true;
                      });
                      _load();
                    },
                  ),
                ],
              ),
            ),
            if (_error != null)
              ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(_error!)),
            if (!_loading && _error == null && _bills.isEmpty)
              const ListTile(title: Text('No bills for this month')),
            if (_bills.isNotEmpty)
              ListTile(
                  title: Text('Still to collect: ${money(toCollect)}',
                      style: const TextStyle(fontWeight: FontWeight.bold))),
            for (final b in _bills)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: ListTile(
                  title: Text('Flat ${b['flat']}  •  ${money(b['total'])}'),
                  subtitle: Text([
                    if ((b['fine'] as num) > 0)
                      '${money(b['amount'])} + ${money(b['fine'])} late fine'
                    else
                      'Amount ${money(b['amount'])}',
                    if (b['status'] == 'Paid')
                      'Paid on ${formatDay(b['paidOn'])} (${b['method']})'
                    else
                      'Due ${formatDay(b['dueDate'])}',
                  ].join('\n')),
                  isThreeLine: true,
                  leading: Icon(
                      b['status'] == 'Paid'
                          ? Icons.check_circle
                          : Icons.pending_outlined,
                      color: billColor(b['status'])),
                  trailing: b['status'] == 'Paid'
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (value) => value == 'pay'
                              ? _pay(b)
                              : _changeBillAmount(b),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'pay', child: Text('Mark as paid')),
                            PopupMenuItem(
                                value: 'amount', child: Text('Change amount')),
                          ],
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AmountDialog extends StatefulWidget {
  const _AmountDialog({required this.title, required this.initial});

  final String title;
  final num initial;

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final TextEditingController _controller = TextEditingController(
      text: widget.initial % 1 == 0
          ? widget.initial.toStringAsFixed(0)
          : widget.initial.toString());

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Amount in rupees'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () {
              final value = num.tryParse(_controller.text.trim());
              if (value != null && value > 0) Navigator.pop(context, value);
            },
            child: const Text('Save')),
      ],
    );
  }
}

class _PayDialog extends StatefulWidget {
  const _PayDialog({required this.bill});

  final Map<String, dynamic> bill;

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  static const _methods = ['Cash', 'Upi', 'Cheque', 'Other'];

  String _method = 'Cash';
  DateTime? _date; // null means today

  String _two(int n) => n.toString().padLeft(2, '0');

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bill;
    return AlertDialog(
      title: Text('Mark flat ${b['flat']} as paid'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bill ${money(b['amount'])}'
              '${(b['fine'] as num) > 0 ? ' + ${money(b['fine'])} late fine' : ''}'),
          const SizedBox(height: 4),
          const Text('The fine depends on the payment date.'),
          const SizedBox(height: 12),
          DropdownButton<String>(
            isExpanded: true,
            value: _method,
            items: [
              for (final m in _methods)
                DropdownMenuItem<String>(value: m, child: Text(m)),
            ],
            onChanged: (value) => setState(() => _method = value ?? 'Cash'),
          ),
          TextButton.icon(
            icon: const Icon(Icons.event),
            label: Text(_date == null
                ? 'Paid today (tap to change)'
                : 'Paid on ${_two(_date!.day)}/${_two(_date!.month)}/${_date!.year}'),
            onPressed: _pickDate,
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, <String, String?>{
                  'method': _method,
                  'date': _date == null
                      ? null
                      : '${_date!.year}-${_two(_date!.month)}-${_two(_date!.day)}',
                }),
            child: const Text('Mark paid')),
      ],
    );
  }
}
