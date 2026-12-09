import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show OrderingTerm;

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import 'financial_repository.dart';

class FinancialPage extends ConsumerWidget {
  const FinancialPage({required this.isUrdu, this.initialTab = 0, super.key});
  final bool isUrdu;
  final int initialTab;
  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
    length: 4,
    initialIndex: initialTab,
    child: Column(
      children: [
        TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: isUrdu ? 'وصولی / ادائیگی' : 'Payments'),
            Tab(text: isUrdu ? 'کھاتہ' : 'Ledger'),
            Tab(text: isUrdu ? 'کیش بک' : 'Cashbook'),
            Tab(text: isUrdu ? 'اخراجات' : 'Expenses'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              _PaymentsTab(isUrdu: isUrdu),
              _KhataTab(isUrdu: isUrdu),
              _CashbookTab(isUrdu: isUrdu),
              _ExpensesTab(isUrdu: isUrdu),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PaymentsTab extends ConsumerWidget {
  const _PaymentsTab({required this.isUrdu});
  final bool isUrdu;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(localDatabaseProvider);
    final entries = ref.watch(financialEntriesProvider);
    return FutureBuilder<(List<Customer>, List<Supplier>)>(
      future: Future.wait([
        db.select(db.customers).get(),
        db.select(db.suppliers).get(),
      ]).then((v) => (v[0] as List<Customer>, v[1] as List<Supplier>)),
      builder: (context, parties) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: parties.hasData
                      ? () => _paymentDialog(
                          context,
                          ref,
                          parties.data!,
                          'customer',
                        )
                      : null,
                  icon: const Icon(Icons.call_received),
                  label: Text(
                    isUrdu ? 'گاہک سے وصولی' : 'Receive from customer',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: parties.hasData
                      ? () => _paymentDialog(
                          context,
                          ref,
                          parties.data!,
                          'supplier',
                        )
                      : null,
                  icon: const Icon(Icons.call_made),
                  label: Text(isUrdu ? 'سپلائر کو ادائیگی' : 'Pay supplier'),
                ),
                OutlinedButton.icon(
                  onPressed: parties.hasData
                      ? () => _openingDialog(context, ref, parties.data!)
                      : null,
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: Text(
                    isUrdu
                        ? 'ابتدائی کھاتہ درج کریں'
                        : 'Record opening balance',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: entries.when(
                data: (rows) => rows.isEmpty
                    ? _empty(
                        isUrdu
                            ? 'ابھی کوئی ادائیگی نہیں'
                            : 'No payment entries yet',
                      )
                    : ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) {
                          final row = rows[index];
                          return _entryTile(row, isUrdu);
                        },
                      ),
                error: (e, _) => _error(e),
                loading: () => const Center(child: CircularProgressIndicator()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KhataTab extends ConsumerStatefulWidget {
  const _KhataTab({required this.isUrdu});
  final bool isUrdu;
  @override
  ConsumerState<_KhataTab> createState() => _KhataTabState();
}

class _KhataTabState extends ConsumerState<_KhataTab> {
  String _type = 'customer';
  String? _id;
  DateTime? _from;
  DateTime? _through;
  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    return FutureBuilder<(List<Customer>, List<Supplier>)>(
      future: Future.wait([
        db.select(db.customers).get(),
        db.select(db.suppliers).get(),
      ]).then((v) => (v[0] as List<Customer>, v[1] as List<Supplier>)),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final parties = snapshot.data!;
        final customers = parties.$1;
        final suppliers = parties.$2;
        final ids = _type == 'customer'
            ? customers.map((e) => e.id).toList()
            : suppliers.map((e) => e.id).toList();
        final partyItems = _type == 'customer'
            ? customers.map((p) => (id: p.id, name: p.shopName)).toList()
            : suppliers.map((p) => (id: p.id, name: p.name)).toList();
        if (_id != null && !ids.contains(_id)) _id = null;
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'customer',
                        label: Text(widget.isUrdu ? 'گاہک' : 'Customer'),
                      ),
                      ButtonSegment(
                        value: 'supplier',
                        label: Text(widget.isUrdu ? 'سپلائر' : 'Supplier'),
                      ),
                    ],
                    selected: {_type},
                    onSelectionChanged: (s) => setState(() {
                      _type = s.first;
                      _id = null;
                    }),
                  ),
                  SizedBox(
                    width: 260,
                    child: DropdownButtonFormField<String>(
                      initialValue: _id,
                      decoration: InputDecoration(
                        labelText: widget.isUrdu
                            ? 'پارٹی منتخب کریں'
                            : 'Select party',
                      ),
                      items: [
                        for (final p in partyItems)
                          DropdownMenuItem(value: p.id, child: Text(p.name)),
                      ],
                      onChanged: (v) => setState(() => _id = v),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickDate(true),
                    icon: const Icon(Icons.date_range),
                    label: Text(
                      _from == null
                          ? (widget.isUrdu ? 'شروع' : 'From')
                          : _day(_from!),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickDate(false),
                    icon: const Icon(Icons.event),
                    label: Text(
                      _through == null
                          ? (widget.isUrdu ? 'اختتام' : 'Through')
                          : _day(_through!),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _from = null;
                      _through = null;
                    }),
                    child: Text(widget.isUrdu ? 'صاف' : 'Clear dates'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _id == null
                    ? _empty(
                        widget.isUrdu
                            ? 'کھاتہ دیکھنے کے لیے پارٹی منتخب کریں'
                            : 'Choose a party to view its ledger',
                      )
                    : _LedgerList(
                        type: _type,
                        id: _id!,
                        from: _from,
                        through: _through,
                        isUrdu: widget.isUrdu,
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickDate(bool start) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? _from : _through) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => start
            ? _from = DateTime(picked.year, picked.month, picked.day)
            : _through = DateTime(
                picked.year,
                picked.month,
                picked.day,
                23,
                59,
                59,
              ),
      );
    }
  }
}

class _LedgerList extends ConsumerWidget {
  const _LedgerList({
    required this.type,
    required this.id,
    required this.from,
    required this.through,
    required this.isUrdu,
  });
  final String type, id;
  final DateTime? from, through;
  final bool isUrdu;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(localDatabaseProvider);
    return FutureBuilder<List<_LedgerRow>>(
      future: _load(db),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snapshot.data!;
        var balance = 0;
        for (final r in all) {
          balance += r.delta;
          r.running = balance;
        }
        final visible = all
            .where(
              (r) =>
                  (from == null || !r.at.isBefore(from!)) &&
                  (through == null || !r.at.isAfter(through!)),
            )
            .toList()
            .reversed
            .toList();
        final current = all.isEmpty ? 0 : all.last.running;
        final advanceBalance = all.fold<int>(
          0,
          (sum, row) => sum + row.advanceDelta,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: ListTile(
                title: Text(isUrdu ? 'موجودہ بیلنس' : 'Current balance'),
                trailing: Text(
                  'Rs ${_money(current)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            if (advanceBalance != 0)
              Card(
                child: ListTile(
                  title: Text(isUrdu ? 'ایڈوانس بیلنس' : 'Advance balance'),
                  trailing: Text('Rs ${_money(advanceBalance)}'),
                ),
              ),
            Expanded(
              child: visible.isEmpty
                  ? _empty('No transactions in this date range')
                  : ListView(
                      children: [
                        for (final row in visible)
                          ListTile(
                            dense: true,
                            leading: Icon(
                              row.delta >= 0
                                  ? Icons.add_circle_outline
                                  : Icons.remove_circle_outline,
                            ),
                            title: Text(row.title),
                            subtitle: Text('${_day(row.at)} · ${row.status}'),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('Rs ${_money(row.delta)}'),
                                Text(
                                  'Bal. ${_money(row.running)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<List<_LedgerRow>> _load(LocalDatabase db) async {
    final result = <_LedgerRow>[];
    if (type == 'customer') {
      final rows =
          await (db.select(db.customerLedgerEntries)
                ..where((e) => e.customerId.equals(id))
                ..orderBy([
                  (e) => OrderingTerm.asc(e.occurredAt),
                  (e) => OrderingTerm.asc(e.sequence),
                ]))
              .get();
      for (final e in rows) {
        result.add(
          _LedgerRow(
            e.occurredAt,
            e.sourceType,
            e.receivableDeltaPaisa,
            '${e.advanceDeltaPaisa >= 0 ? '+' : ''}advance ${_money(e.advanceDeltaPaisa)}',
            e.advanceDeltaPaisa,
          ),
        );
      }
    } else {
      final rows =
          await (db.select(db.supplierLedgerEntries)
                ..where((e) => e.supplierId.equals(id))
                ..orderBy([
                  (e) => OrderingTerm.asc(e.occurredAt),
                  (e) => OrderingTerm.asc(e.sequence),
                ]))
              .get();
      for (final e in rows) {
        result.add(
          _LedgerRow(
            e.occurredAt,
            e.sourceType,
            e.payableDeltaPaisa,
            '${e.advanceDeltaPaisa >= 0 ? '+' : ''}advance ${_money(e.advanceDeltaPaisa)}',
            e.advanceDeltaPaisa,
          ),
        );
      }
    }
    return result;
  }
}

class _LedgerRow {
  _LedgerRow(this.at, this.title, this.delta, this.status, this.advanceDelta);
  final DateTime at;
  final String title;
  final int delta;
  final String status;
  final int advanceDelta;
  int running = 0;
}

class _CashbookTab extends ConsumerWidget {
  const _CashbookTab({required this.isUrdu});
  final bool isUrdu;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(financialAccountsProvider);
    final repo = ref.watch(financialRepositoryProvider);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _accountDialog(context, ref),
                icon: const Icon(Icons.add),
                label: Text(isUrdu ? 'اکاؤنٹ' : 'Add account'),
              ),
              OutlinedButton.icon(
                onPressed: () => _transferDialog(context, ref),
                icon: const Icon(Icons.swap_horiz),
                label: Text(isUrdu ? 'رقم منتقل کریں' : 'Transfer'),
              ),
              OutlinedButton.icon(
                onPressed: () => _cashOpeningDialog(context, ref),
                icon: const Icon(Icons.account_balance),
                label: Text(isUrdu ? 'ابتدائی رقم' : 'Opening balance'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: accounts.when(
              data: (rows) => rows.isEmpty
                  ? _empty(isUrdu ? 'کوئی اکاؤنٹ نہیں' : 'No accounts')
                  : ListView(
                      children: [
                        for (final a in rows)
                          FutureBuilder<int>(
                            future: repo.accountBalance(a.id),
                            builder: (context, b) => Card(
                              child: ListTile(
                                leading: Icon(_accountIcon(a.kind)),
                                title: Text(a.name),
                                subtitle: Text(a.kind),
                                trailing: Text(
                                  'Rs ${b.hasData ? _money(b.data!) : '…'}',
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
              error: (e, _) => _error(e),
              loading: () => const Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpensesTab extends ConsumerWidget {
  const _ExpensesTab({required this.isUrdu});
  final bool isUrdu;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(financialEntriesProvider);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => _expenseDialog(context, ref),
              icon: const Icon(Icons.add),
              label: Text(isUrdu ? 'اخراج درج کریں' : 'Record expense'),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: entries.when(
              data: (rows) {
                final expenseIds = rows
                    .where((e) => e.kind == 'expense')
                    .map((e) => e.id)
                    .toSet();
                final expenses = rows
                    .where(
                      (e) =>
                          e.kind == 'expense' ||
                          e.kind == 'reversal' &&
                              expenseIds.contains(e.reversalOfId),
                    )
                    .toList();
                return expenses.isEmpty
                    ? _empty(
                        isUrdu
                            ? 'ابھی کوئی اخراج نہیں'
                            : 'No expense records yet',
                      )
                    : ListView(
                        children: [
                          for (final e in expenses) _entryTile(e, isUrdu),
                        ],
                      );
              },
              error: (e, _) => _error(e),
              loading: () => const Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _paymentDialog(
  BuildContext context,
  WidgetRef ref,
  (List<Customer>, List<Supplier>) parties,
  String type,
) async {
  final db = ref.read(localDatabaseProvider);
  final repo = ref.read(financialRepositoryProvider);
  final accounts = await db.select(db.financialAccounts).get();
  final list = type == 'customer'
      ? parties.$1.map((p) => (id: p.id, name: p.shopName)).toList()
      : parties.$2.map((p) => (id: p.id, name: p.name)).toList();
  if (list.isEmpty || accounts.isEmpty) {
    if (!context.mounted) return;
    _message(context, 'Add a party and active financial account first.');
    return;
  }
  if (!context.mounted) return;
  final form = GlobalKey<FormState>();
  final amount = TextEditingController();
  final note = TextEditingController();
  String? party = list.first.id;
  String account = accounts.first.id;
  String method = 'cash';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: Text(type == 'customer' ? 'Receive payment' : 'Pay supplier'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: party,
                  items: [
                    for (final p in list)
                      DropdownMenuItem(value: p.id, child: Text(p.name)),
                  ],
                  onChanged: (v) => set(() => party = v),
                ),
                DropdownButtonFormField<String>(
                  initialValue: account,
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => set(() => account = v!),
                ),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  items: [
                    for (final m in [
                      'cash',
                      'bank',
                      'cheque',
                      'jazzcash',
                      'easypaisa',
                    ])
                      DropdownMenuItem(value: m, child: Text(m)),
                  ],
                  onChanged: (v) => set(() => method = v!),
                ),
                TextFormField(
                  controller: amount,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount (Rs)'),
                  validator: (v) => _parseMoney(v) == null
                      ? 'Enter a valid positive amount'
                      : null,
                ),
                TextFormField(
                  controller: note,
                  decoration: const InputDecoration(
                    labelText: 'Reference / notes',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => form.currentState!.validate()
                ? Navigator.pop(context, true)
                : null,
            child: const Text('Post'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return;
  try {
    final paisa = _parseMoney(amount.text)!;
    if (type == 'customer') {
      await repo.recordCustomerPayment(
        customerId: party!,
        accountId: account,
        method: method,
        amountPaisa: paisa,
        idempotencyKey: _key(),
        notes: note.text,
      );
    } else {
      await repo.recordSupplierPayment(
        supplierId: party!,
        accountId: account,
        method: method,
        amountPaisa: paisa,
        idempotencyKey: _key(),
        notes: note.text,
      );
    }
    if (context.mounted) {
      _message(context, 'Saved on this device');
    }
  } catch (e) {
    if (context.mounted) _message(context, e.toString());
  }
}

Future<void> _openingDialog(
  BuildContext context,
  WidgetRef ref,
  (List<Customer>, List<Supplier>) parties,
) async {
  final list = <({String id, String name, String type})>[
    for (final c in parties.$1) (id: c.id, name: c.shopName, type: 'customer'),
    for (final s in parties.$2) (id: s.id, name: s.name, type: 'supplier'),
  ];
  if (list.isEmpty) return;
  final amount = TextEditingController();
  final reason = TextEditingController();
  String id = list.first.id;
  String type = list.first.type;
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: const Text('Auditable opening balance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: id,
              items: [
                for (final p in list)
                  DropdownMenuItem(
                    value: p.id,
                    child: Text('${p.name} (${p.type})'),
                  ),
              ],
              onChanged: (v) => set(() => id = v!),
            ),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (Rs)'),
            ),
            TextField(
              controller: reason,
              decoration: const InputDecoration(labelText: 'Reason (required)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                type = list.firstWhere((p) => p.id == id).type;
                await ref
                    .read(financialRepositoryProvider)
                    .postOpeningBalance(
                      partyType: type,
                      partyId: id,
                      amountPaisa: _parseMoney(amount.text) ?? 0,
                      reason: reason.text,
                      idempotencyKey: _key(),
                    );
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) _message(context, e.toString());
              }
            },
            child: const Text('Post'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _accountDialog(BuildContext context, WidgetRef ref) async {
  final name = TextEditingController();
  String kind = 'cash';
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: const Text('Financial account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            DropdownButtonFormField<String>(
              initialValue: kind,
              items: [
                for (final k in [
                  'cash',
                  'bank',
                  'cheque',
                  'jazzcash',
                  'easypaisa',
                ])
                  DropdownMenuItem(value: k, child: Text(k)),
              ],
              onChanged: (v) => set(() => kind = v!),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ref
                    .read(financialRepositoryProvider)
                    .createAccount(name: name.text, kind: kind);
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) _message(context, e.toString());
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _cashOpeningDialog(BuildContext context, WidgetRef ref) async {
  final accounts = await ref
      .read(localDatabaseProvider)
      .select(ref.read(localDatabaseProvider).financialAccounts)
      .get();
  if (accounts.isEmpty) return;
  final amount = TextEditingController();
  final reason = TextEditingController();
  String account = accounts.first.id;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: const Text('Auditable account opening balance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: account,
              items: [
                for (final a in accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => set(() => account = v!),
            ),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (Rs)'),
            ),
            TextField(
              controller: reason,
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ref
                    .read(financialRepositoryProvider)
                    .openAccountBalance(
                      accountId: account,
                      amountPaisa: _parseMoney(amount.text) ?? 0,
                      reason: reason.text,
                      idempotencyKey: _key(),
                    );
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) _message(context, e.toString());
              }
            },
            child: const Text('Post'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _transferDialog(BuildContext context, WidgetRef ref) async {
  final db = ref.read(localDatabaseProvider);
  final accounts = await db.select(db.financialAccounts).get();
  if (accounts.length < 2) {
    if (!context.mounted) return;
    _message(context, 'Add two accounts before transferring.');
    return;
  }
  if (!context.mounted) return;
  final amount = TextEditingController();
  String from = accounts.first.id, to = accounts[1].id;
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: const Text('Account transfer · no income/expense'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: from,
              items: [
                for (final a in accounts)
                  DropdownMenuItem(
                    value: a.id,
                    child: Text('From · ${a.name}'),
                  ),
              ],
              onChanged: (v) => set(() => from = v!),
            ),
            DropdownButtonFormField<String>(
              initialValue: to,
              items: [
                for (final a in accounts)
                  DropdownMenuItem(value: a.id, child: Text('To · ${a.name}')),
              ],
              onChanged: (v) => set(() => to = v!),
            ),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (Rs)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ref
                    .read(financialRepositoryProvider)
                    .transfer(
                      fromAccountId: from,
                      toAccountId: to,
                      amountPaisa: _parseMoney(amount.text) ?? 0,
                      idempotencyKey: _key(),
                    );
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) _message(context, e.toString());
              }
            },
            child: const Text('Transfer'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _expenseDialog(BuildContext context, WidgetRef ref) async {
  final db = ref.read(localDatabaseProvider);
  final accounts = await db.select(db.financialAccounts).get();
  if (accounts.isEmpty) return;
  final amount = TextEditingController(),
      category = TextEditingController(),
      notes = TextEditingController();
  String account = accounts.first.id;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: const Text('Record expense'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: account,
              items: [
                for (final a in accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => set(() => account = v!),
            ),
            TextField(
              controller: category,
              decoration: const InputDecoration(labelText: 'Category'),
            ),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (Rs)'),
            ),
            TextField(
              controller: notes,
              decoration: const InputDecoration(labelText: 'Reason / notes'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ref
                    .read(financialRepositoryProvider)
                    .recordExpense(
                      accountId: account,
                      category: category.text,
                      amountPaisa: _parseMoney(amount.text) ?? 0,
                      idempotencyKey: _key(),
                      notes: notes.text,
                    );
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) _message(context, e.toString());
              }
            },
            child: const Text('Post'),
          ),
        ],
      ),
    ),
  );
}

Widget _entryTile(FinancialEntry row, bool urdu) {
  final settlement =
      row.kind == 'customer_payment' || row.kind == 'supplier_payment'
      ? ' · Applied Rs ${_money(row.appliedPaisa)} · Advance Rs ${_money(row.amountPaisa - row.appliedPaisa)}'
      : '';
  return ListTile(
    leading: Icon(
      row.kind.contains('payment')
          ? Icons.payments_outlined
          : row.kind == 'expense'
          ? Icons.receipt_long
          : Icons.account_balance_wallet_outlined,
    ),
    title: Text(_title(row, urdu)),
    subtitle: Text(
      '${_day(row.occurredAt)} · ${row.method ?? row.category ?? ''}$settlement · ${urdu ? 'اس آلے میں محفوظ' : 'Saved on this device'}',
    ),
    trailing: Text('Rs ${_money(row.amountPaisa)}'),
  );
}

String _title(FinancialEntry e, bool u) => switch (e.kind) {
  'customer_payment' => u ? 'گاہک سے وصولی' : 'Customer receipt',
  'supplier_payment' => u ? 'سپلائر ادائیگی' : 'Supplier payment',
  'expense' => u ? 'اخراج' : 'Expense',
  'account_transfer' => u ? 'اکاؤنٹ منتقلی' : 'Account transfer',
  'customer_opening' => u ? 'گاہک ابتدائی کھاتہ' : 'Customer opening balance',
  'supplier_opening' => u ? 'سپلائر ابتدائی کھاتہ' : 'Supplier opening balance',
  'account_opening' => u ? 'اکاؤنٹ ابتدائی رقم' : 'Account opening balance',
  'reversal' => u ? 'درستی / واپسی' : 'Reversal',
  _ => e.kind,
};
Widget _empty(String text) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, textAlign: TextAlign.center),
  ),
);
Widget _error(Object e) => Center(child: Text('Error: $e'));
void _message(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
String _money(int paisa) =>
    '${paisa ~/ 100}.${(paisa % 100).abs().toString().padLeft(2, '0')}';
int? _parseMoney(String? input) {
  final value = input?.trim() ?? '';
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  return int.tryParse(parts.first)! * 100 +
      (parts.length > 1 ? int.tryParse(parts[1].padRight(2, '0')) ?? 0 : 0);
}

String _day(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String _key() => 'ui-${DateTime.now().microsecondsSinceEpoch}';
IconData _accountIcon(String k) => switch (k) {
  'bank' => Icons.account_balance,
  'cheque' => Icons.description,
  'jazzcash' || 'easypaisa' => Icons.phone_android,
  _ => Icons.payments,
};
