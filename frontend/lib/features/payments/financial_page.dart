import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show OrderingTerm, Variable;

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/localization/app_strings.dart';
import '../../core/security/app_lock_service.dart';
import '../../shared/widgets/pdf_actions.dart';
import '../../shared/widgets/udhaar_contact_actions.dart';
import '../sales/invoice_pdf_service.dart';
import '../settings/business_profile_repository.dart';
import '../../core/config/currency.dart';
import '../../shared/widgets/quick_amount_chips.dart';
import 'financial_repository.dart';

class FinancialPage extends ConsumerWidget {
  const FinancialPage({
    required this.isUrdu,
    this.initialTab = 0,
    this.singleTab = false,
    super.key,
  });
  final bool isUrdu;
  final int initialTab;

  /// Renders one book only, with no TabBar and no TabBarView. Standalone
  /// screens use this so the shell never nests tab sub-screens.
  final bool singleTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (singleTab) {
      return switch (initialTab) {
        1 => _KhataTab(isUrdu: isUrdu),
        2 => _CashbookTab(isUrdu: isUrdu),
        3 => _ExpensesTab(isUrdu: isUrdu),
        _ => _PaymentsTab(isUrdu: isUrdu),
      };
    }
    return DefaultTabController(
      length: 4,
      initialIndex: initialTab,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: isUrdu ? 'وصولی / ادائیگی' : 'Payments'),
              Tab(text: isUrdu ? 'کھاتہ' : 'Ledger'),
              Tab(text: isUrdu ? 'نقد کتاب' : 'Cashbook'),
              Tab(text: isUrdu ? 'خرچ' : 'Expenses'),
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
                      ? () => showPaymentDialog(
                          context,
                          ref,
                          parties.data!,
                          'customer',
                          isUrdu: isUrdu,
                        )
                      : null,
                  icon: const Icon(Icons.call_received),
                  label: Text(
                    isUrdu ? 'وصولی / نقد وصولی' : 'Payment Received',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: parties.hasData
                      ? () => showPaymentDialog(
                          context,
                          ref,
                          parties.data!,
                          'supplier',
                          isUrdu: isUrdu,
                        )
                      : null,
                  icon: const Icon(Icons.call_made),
                  label: Text(isUrdu ? 'سپلائر کو ادائیگی' : 'Pay supplier'),
                ),
                OutlinedButton.icon(
                  onPressed: parties.hasData
                      ? () => showOpeningBalanceDialog(
                          context,
                          ref,
                          parties.data!,
                          isUrdu: isUrdu,
                        )
                      : null,
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: Text(
                    isUrdu
                        ? 'ابتدائی بقایا درج کریں'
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
                            ? 'ابھی کوئی لین دین نہیں'
                            : 'No payment entries yet',
                      )
                    : ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) {
                          final row = rows[index];
                          return paymentEntryTile(context, ref, row, isUrdu);
                        },
                      ),
                error: (e, _) => _error(e, isUrdu),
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
                    child: Text(
                      widget.isUrdu ? 'تاریخیں صاف کریں' : 'Clear dates',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _id == null
                    ? _empty(
                        widget.isUrdu
                            ? 'کھاتہ دیکھنے کے لیے گاہک یا سپلائر منتخب کریں'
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
                title: Text(isUrdu ? 'موجودہ بقایا' : 'Current balance'),
                trailing: Text(
                  _moneyLabel(current, isUrdu),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            if (advanceBalance != 0)
              Card(
                child: ListTile(
                  title: Text(isUrdu ? 'پیشگی رقم' : 'Advance balance'),
                  trailing: Text(_moneyLabel(advanceBalance, isUrdu)),
                ),
              ),
            Expanded(
              child: visible.isEmpty
                  ? _empty(
                      isUrdu
                          ? 'اس مدت میں کوئی لین دین نہیں'
                          : 'No transactions in this date range',
                    )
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
                            title: Text(_sourceLabel(row.title, isUrdu)),
                            subtitle: Text(
                              '${_day(row.at)} · ${_statusLabel(row.status, isUrdu)}',
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(_moneyLabel(row.delta, isUrdu)),
                                Text(
                                  '${isUrdu ? 'بقایا' : 'Bal.'} ${_money(row.running)}',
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
            '${e.advanceDeltaPaisa >= 0 ? '+' : ''}${isUrdu ? 'پیشگی' : 'advance'} ${_money(e.advanceDeltaPaisa)}',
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
            '${e.advanceDeltaPaisa >= 0 ? '+' : ''}${isUrdu ? 'پیشگی' : 'advance'} ${_money(e.advanceDeltaPaisa)}',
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
                onPressed: () => _accountDialog(context, ref, isUrdu: isUrdu),
                icon: const Icon(Icons.add),
                label: Text(isUrdu ? 'اکاؤنٹ شامل کریں' : 'Add account'),
              ),
              OutlinedButton.icon(
                onPressed: () => _transferDialog(context, ref, isUrdu: isUrdu),
                icon: const Icon(Icons.swap_horiz),
                label: Text(isUrdu ? 'رقم منتقل کریں' : 'Transfer'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    _cashOpeningDialog(context, ref, isUrdu: isUrdu),
                icon: const Icon(Icons.account_balance),
                label: Text(
                  isUrdu ? 'ابتدائی رقم درج کریں' : 'Opening balance',
                ),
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
                                subtitle: Text(_kindLabel(a.kind, isUrdu)),
                                trailing: Text(
                                  _moneyLabel(
                                    b.hasData ? b.data! : 0,
                                    isUrdu,
                                    loading: !b.hasData,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
              error: (e, _) => _error(e, isUrdu),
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
              onPressed: () => _expenseDialog(context, ref, isUrdu: isUrdu),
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
                          for (final e in expenses)
                            paymentEntryTile(context, ref, e, isUrdu),
                        ],
                      );
              },
              error: (e, _) => _error(e, isUrdu),
              loading: () => const Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showPaymentDialog(
  BuildContext context,
  WidgetRef ref,
  (List<Customer>, List<Supplier>) parties,
  String type, {
  required bool isUrdu,
}) async {
  final db = ref.read(localDatabaseProvider);
  final repo = ref.read(financialRepositoryProvider);
  final currencyCode = ref
      .read(activeBusinessProfileProvider)
      .value
      ?.currencyCode;
  final list = type == 'customer'
      ? parties.$1.map((p) => (id: p.id, name: p.shopName)).toList()
      : parties.$2.map((p) => (id: p.id, name: p.name)).toList();
  if (list.isEmpty) {
    if (!context.mounted) return;
    _message(
      context,
      isUrdu
          ? 'پہلے گاہک یا سپلائر اور فعال مالی اکاؤنٹ شامل کریں۔'
          : 'Add a party and active financial account first.',
    );
    return;
  }
  if (!context.mounted) return;
  // Accounts load after the dialog opens. The dialog shows them at once
  // when ready and keeps the first account selected by default.
  final accountsFuture = db.select(db.financialAccounts).get();
  var accounts = <FinancialAccount>[];
  accountsFuture.then((rows) => accounts = rows);
  final form = GlobalKey<FormState>();
  final amount = TextEditingController();
  final note = TextEditingController();
  String? party = list.first.id;
  String account = '';
  String method = 'cash';
  Future<int> balanceFor(String partyId) async {
    if (type == 'customer') {
      final rows = await (db.select(
        db.customerLedgerEntries,
      )..where((row) => row.customerId.equals(partyId))).get();
      return rows.fold<int>(0, (sum, row) => sum + row.receivableDeltaPaisa);
    }
    final rows = await (db.select(
      db.supplierLedgerEntries,
    )..where((row) => row.supplierId.equals(partyId))).get();
    return rows.fold<int>(0, (sum, row) => sum + row.payableDeltaPaisa);
  }

  var balanceFuture = balanceFor(list.first.id);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: Text(
          isUrdu
              ? (type == 'customer' ? 'وصولی / نقد وصولی' : 'سپلائر کو ادائیگی')
              : (type == 'customer' ? 'Payment Received' : 'Pay supplier'),
        ),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: party,
                  decoration: InputDecoration(
                    labelText: isUrdu
                        ? (type == 'customer' ? 'گاہک' : 'سپلائر')
                        : (type == 'customer' ? 'Customer' : 'Supplier'),
                  ),
                  items: [
                    for (final p in list)
                      DropdownMenuItem(value: p.id, child: Text(p.name)),
                  ],
                  onChanged: (v) => set(() {
                    party = v;
                    if (v != null) balanceFuture = balanceFor(v);
                  }),
                ),
                const SizedBox(height: 16),
                FutureBuilder<int>(
                  future: balanceFuture,
                  builder: (context, snapshot) {
                    final balance = snapshot.data ?? 0;
                    return Card(
                      margin: EdgeInsets.zero,
                      color: balance > 0 ? const Color(0xffffebee) : null,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              snapshot.connectionState ==
                                      ConnectionState.waiting
                                  ? (isUrdu
                                        ? 'موجودہ بقایا: …'
                                        : 'Current Balance: …')
                                  : '${isUrdu ? 'موجودہ بقایا' : 'Current Balance'}: ${_moneyLabel(balance, isUrdu)}',
                              style: TextStyle(
                                color: balance > 0
                                    ? const Color(0xffb71c1c)
                                    : null,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            if (balance > 0) ...[
                              const SizedBox(height: 16),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: ActionChip(
                                  label: Text(
                                    isUrdu ? 'پوری رقم' : 'Full amount',
                                  ),
                                  onPressed: () =>
                                      set(() => amount.text = _money(balance)),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) {
                    if (form.currentState!.validate()) {
                      Navigator.pop(context, true);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: isUrdu
                        ? 'وصول شدہ رقم (روپے)'
                        : 'Payment Received (${currencySymbol(currencyCode)})',
                  ),
                  validator: (v) => _parseMoney(v) == null
                      ? (isUrdu
                            ? 'درست مثبت رقم درج کریں'
                            : 'Enter a valid positive amount')
                      : null,
                ),
                const SizedBox(height: 8),
                FutureBuilder<int>(
                  future: balanceFuture,
                  builder: (context, snapshot) => QuickAmountChips(
                    controller: amount,
                    language: isUrdu ? 'ur' : 'en',
                    currencyCode: currencyCode,
                    exactPaisa: (snapshot.data ?? 0) > 0 ? snapshot.data : null,
                  ),
                ),
                const SizedBox(height: 16),
                FutureBuilder<List<FinancialAccount>>(
                  future: accountsFuture,
                  builder: (context, snapshot) {
                    final rows = snapshot.data ?? accounts;
                    if (account.isEmpty && rows.isNotEmpty) {
                      account = rows.first.id;
                    }
                    return DropdownButtonFormField<String>(
                      initialValue: account.isEmpty ? null : account,
                      decoration: InputDecoration(
                        labelText: isUrdu ? 'اکاؤنٹ' : 'Account',
                      ),
                      items: [
                        for (final a in rows)
                          DropdownMenuItem(value: a.id, child: Text(a.name)),
                      ],
                      onChanged: (v) => set(() => account = v!),
                    );
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: InputDecoration(
                    labelText: isUrdu ? 'طریقہ' : 'Method',
                  ),
                  items: [
                    for (final m in [
                      'cash',
                      'bank',
                      'cheque',
                      'jazzcash',
                      'easypaisa',
                    ])
                      DropdownMenuItem(
                        value: m,
                        child: Text(_methodLabel(m, isUrdu)),
                      ),
                  ],
                  onChanged: (v) => set(() => method = v!),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: note,
                  decoration: InputDecoration(
                    labelText: isUrdu ? 'حوالہ / تفصیل' : 'Reference / notes',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => form.currentState!.validate()
                ? Navigator.pop(context, true)
                : null,
            child: Text(
              isUrdu
                  ? 'وصولی محفوظ کریں'
                  : (type == 'customer' ? 'Save Payment' : 'Post'),
            ),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return;
  // Accounts may have finished loading while the dialog was open.
  if (account.isEmpty) {
    final rows = await accountsFuture;
    if (rows.isEmpty) {
      if (context.mounted) {
        _message(
          context,
          isUrdu
              ? 'پہلے فعال مالی اکاؤنٹ شامل کریں۔'
              : 'Add an active financial account first.',
        );
      }
      return;
    }
    account = rows.first.id;
  }
  try {
    final paisa = _parseMoney(amount.text)!;
    late final String entryId;
    if (type == 'customer') {
      entryId = await repo.recordCustomerPayment(
        customerId: party!,
        accountId: account,
        method: method,
        amountPaisa: paisa,
        idempotencyKey: _key(),
        notes: note.text,
      );
    } else {
      entryId = await repo.recordSupplierPayment(
        supplierId: party!,
        accountId: account,
        method: method,
        amountPaisa: paisa,
        idempotencyKey: _key(),
        notes: note.text,
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isUrdu ? 'ادائیگی محفوظ ہو گئی۔' : 'Payment posted.'),
          action: SnackBarAction(
            label: isUrdu ? 'واپس کریں' : 'Undo',
            onPressed: () => _undoPayment(context, ref, entryId, isUrdu),
          ),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) _message(context, _operationFailure(e, isUrdu));
  }
}

Future<void> showOpeningBalanceDialog(
  BuildContext context,
  WidgetRef ref,
  (List<Customer>, List<Supplier>) parties, {
  required bool isUrdu,
}) async {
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
        title: Text(isUrdu ? 'ابتدائی بقایا درج کریں' : 'Opening balance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: id,
              items: [
                for (final p in list)
                  DropdownMenuItem(
                    value: p.id,
                    child: Text(
                      '${p.name} (${isUrdu ? (p.type == 'customer' ? 'گاہک' : 'سپلائر') : p.type})',
                    ),
                  ),
              ],
              onChanged: (v) => set(() => id = v!),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isUrdu ? 'رقم (روپے)' : 'Amount (Rs)',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reason,
              decoration: InputDecoration(
                labelText: isUrdu ? 'وجہ' : 'Reason (required)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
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
                if (context.mounted) {
                  _message(context, _operationFailure(e, isUrdu));
                }
              }
            },
            child: Text(isUrdu ? 'محفوظ کریں' : 'Post'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _accountDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool isUrdu,
}) async {
  final name = TextEditingController();
  String kind = 'cash';
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: Text(isUrdu ? 'مالی اکاؤنٹ' : 'Financial account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(labelText: isUrdu ? 'نام' : 'Name'),
            ),
            const SizedBox(height: 16),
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
                  DropdownMenuItem(
                    value: k,
                    child: Text(_kindLabel(k, isUrdu)),
                  ),
              ],
              onChanged: (v) => set(() => kind = v!),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ref
                    .read(financialRepositoryProvider)
                    .createAccount(name: name.text, kind: kind);
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) {
                  _message(context, _operationFailure(e, isUrdu));
                }
              }
            },
            child: Text(isUrdu ? 'محفوظ کریں' : 'Save'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _cashOpeningDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool isUrdu,
}) async {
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
        title: Text(
          isUrdu
              ? 'اکاؤنٹ میں ابتدائی رقم درج کریں'
              : 'Opening account balance',
        ),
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
            const SizedBox(height: 16),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isUrdu ? 'رقم (روپے)' : 'Amount (Rs)',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reason,
              decoration: InputDecoration(labelText: isUrdu ? 'وجہ' : 'Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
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
                if (context.mounted) {
                  _message(context, _operationFailure(e, isUrdu));
                }
              }
            },
            child: Text(isUrdu ? 'محفوظ کریں' : 'Post'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _transferDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool isUrdu,
}) async {
  final db = ref.read(localDatabaseProvider);
  final accounts = await db.select(db.financialAccounts).get();
  if (accounts.length < 2) {
    if (!context.mounted) return;
    _message(
      context,
      isUrdu
          ? 'رقم منتقل کرنے کے لیے پہلے دو اکاؤنٹ شامل کریں۔'
          : 'Add two accounts before transferring.',
    );
    return;
  }
  if (!context.mounted) return;
  final amount = TextEditingController();
  String from = accounts.first.id, to = accounts[1].id;
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: Text(
          isUrdu
              ? 'اکاؤنٹس کے درمیان رقم منتقل کریں'
              : 'Account transfer · no income/expense',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: from,
              items: [
                for (final a in accounts)
                  DropdownMenuItem(
                    value: a.id,
                    child: Text('${isUrdu ? 'منجانب' : 'From'} · ${a.name}'),
                  ),
              ],
              onChanged: (v) => set(() => from = v!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: to,
              items: [
                for (final a in accounts)
                  DropdownMenuItem(
                    value: a.id,
                    child: Text('${isUrdu ? 'بنام' : 'To'} · ${a.name}'),
                  ),
              ],
              onChanged: (v) => set(() => to = v!),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isUrdu ? 'رقم (روپے)' : 'Amount (Rs)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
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
                if (context.mounted) {
                  _message(context, _operationFailure(e, isUrdu));
                }
              }
            },
            child: Text(isUrdu ? 'منتقل کریں' : 'Transfer'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _expenseDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool isUrdu,
}) async {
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
        title: Text(isUrdu ? 'خرچ درج کریں' : 'Record expense'),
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
            const SizedBox(height: 16),
            TextField(
              controller: category,
              decoration: InputDecoration(
                labelText: isUrdu ? 'مد' : 'Category',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isUrdu ? 'رقم (روپے)' : 'Amount (Rs)',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: notes,
              decoration: InputDecoration(
                labelText: isUrdu ? 'وجہ / تفصیل' : 'Reason / notes',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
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
                if (context.mounted) {
                  _message(context, _operationFailure(e, isUrdu));
                }
              }
            },
            child: Text(isUrdu ? 'محفوظ کریں' : 'Post'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _undoPayment(
  BuildContext context,
  WidgetRef ref,
  String entryId,
  bool isUrdu,
) async {
  try {
    final profile = await ref.read(activeBusinessProfileProvider.future);
    if (!context.mounted) return;
    if (profile == null) {
      throw StateError('No active business profile found.');
    }
    final authorized = await AppLockService.authorize(
      context,
      repository: ref.read(businessProfileRepositoryProvider),
      profile: profile,
      isUrdu: isUrdu,
    );
    if (!authorized || !context.mounted) return;
    await ref
        .read(financialRepositoryProvider)
        .reverse(
          entryId,
          reason: 'Immediate undo',
          idempotencyKey: 'financial-undo-$entryId',
        );
    if (context.mounted) {
      _message(
        context,
        isUrdu ? 'ادائیگی واپس کر دی گئی۔' : 'Payment reversed.',
      );
    }
  } catch (error) {
    if (context.mounted) {
      _message(context, _operationFailure(error, isUrdu));
    }
  }
}

Future<void> _quickEditPayment(
  BuildContext context,
  WidgetRef ref,
  FinancialEntry entry,
  bool urdu,
) async {
  final amount = TextEditingController(text: _money(entry.amountPaisa));
  final reason = TextEditingController(
    text: urdu ? 'فوری درستگی' : 'Quick edit',
  );
  final value = await showDialog<({int amountPaisa, String reason})>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(urdu ? 'ادا کی فوری درستگی' : 'Quick Edit Payment'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: urdu ? 'نئی رقم (روپے)' : 'Amount (Rs.)',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reason,
              decoration: InputDecoration(labelText: urdu ? 'وجہ' : 'Reason'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(urdu ? 'منسوخ' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = _parseMoney(amount.text);
            if (parsed == null || parsed <= 0) return;
            Navigator.pop(c, (amountPaisa: parsed, reason: reason.text));
          },
          child: Text(urdu ? 'محفوظ کریں' : 'Save'),
        ),
      ],
    ),
  );
  amount.dispose();
  reason.dispose();
  if (value == null || !context.mounted) return;
  try {
    final profile = await ref.read(activeBusinessProfileProvider.future);
    if (!context.mounted) return;
    if (profile == null) {
      throw StateError('No active business profile found.');
    }
    final secret = await ref
        .read(businessProfileRepositoryProvider)
        .ensureDeviceSigningSecret(profile.id);
    await ref
        .read(financialRepositoryProvider)
        .correctFinancialEntry(
          entryId: entry.id,
          amountPaisa: value.amountPaisa,
          reason: value.reason,
          deviceSigningSecret: secret,
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            urdu
                ? 'ادا میں درستگی محفوظ ہو گئی اور خفیہ مہر لگا دی گئی۔'
                : 'Payment edit saved and silently re-sealed.',
          ),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).errorMessage(e))),
      );
    }
  }
}

/// Builds the official stamped Wasooli receipt for one payment entry and
/// opens the 1-tap Print / Share sheet.
Future<void> printWasooliReceipt(
  BuildContext context,
  WidgetRef ref,
  FinancialEntry entry,
  bool urdu,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final strings = AppStrings.of(context);
  try {
    final profile = await ref.read(activeBusinessProfileProvider.future);
    if (profile == null) throw StateError('No active business profile found.');
    final db = ref.read(localDatabaseProvider);
    final customerId = entry.partyId;
    Customer? customer;
    if (customerId != null) {
      customer = await (db.select(
        db.customers,
      )..where((row) => row.id.equals(customerId))).getSingleOrNull();
    }
    final allocations = await (db.select(
      db.paymentAllocations,
    )..where((row) => row.entryId.equals(entry.id))).get();
    final invoiceIds = allocations
        .map((row) => row.invoiceId)
        .whereType<String>()
        .toList();
    final numbers = <String, String>{};
    if (invoiceIds.isNotEmpty) {
      final invoices = await (db.select(
        db.salesInvoices,
      )..where((row) => row.id.isIn(invoiceIds))).get();
      for (final invoice in invoices) {
        numbers[invoice.id] = invoice.number;
      }
    }
    var previous = 0;
    if (customerId != null) {
      final row = await db
          .customSelect(
            'SELECT COALESCE(SUM(receivable_delta_paisa), 0) AS balance '
            'FROM customer_ledger_entries '
            'WHERE customer_id = ? AND occurred_at < ?',
            variables: [
              Variable<String>(customerId),
              Variable<DateTime>(entry.occurredAt),
            ],
          )
          .getSingle();
      previous = row.read<int>('balance');
    }
    final bytes = await const InvoicePdfService().generateReceipt(
      profile,
      PaymentReceiptDocument(
        number:
            'WR-${entry.id.length > 8 ? entry.id.substring(0, 8) : entry.id}',
        receivedAt: entry.occurredAt,
        customerName: customer?.shopName ?? (urdu ? 'گاہک' : 'Customer'),
        customerPhone: customer?.phone,
        amountPaisa: entry.amountPaisa,
        method: entry.method,
        reference: entry.reference,
        allocations: [
          for (final allocation in allocations)
            if (allocation.invoiceId != null)
              ReceiptAllocationLine(
                invoiceNumber:
                    numbers[allocation.invoiceId] ?? allocation.invoiceId!,
                amountPaisa: allocation.amountPaisa,
              ),
        ],
        previousBalancePaisa: previous,
        remainingBalancePaisa: previous - entry.amountPaisa,
        isUrdu: urdu,
      ),
    );
    if (!context.mounted) return;
    await printOrSharePdf(
      context,
      bytes: bytes,
      filename: 'wasooli-${entry.id}.pdf',
      isUrdu: urdu,
    );
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(strings.errorMessage(error))),
      );
    }
  }
}

Widget paymentEntryTile(
  BuildContext context,
  WidgetRef ref,
  FinancialEntry row,
  bool urdu, {
  String? partyName,
  String? partyPhone,
  int balancePaisa = 0,
}) {
  final hasPhone = (partyPhone ?? '').trim().isNotEmpty;
  final settlement =
      row.kind == 'customer_payment' || row.kind == 'supplier_payment'
      ? urdu
            ? ' · مختص ${_moneyLabel(row.appliedPaisa, true)} · پیشگی ${_moneyLabel(row.amountPaisa - row.appliedPaisa, true)}'
            : ' · Applied ${_moneyLabel(row.appliedPaisa, false)} · Advance ${_moneyLabel(row.amountPaisa - row.appliedPaisa, false)}'
      : '';
  return ListTile(
    leading: Icon(
      row.kind.contains('payment')
          ? Icons.payments_outlined
          : row.kind == 'expense'
          ? Icons.receipt_long
          : Icons.account_balance_wallet_outlined,
    ),
    title: Text(
      partyName == null
          ? _title(row, urdu)
          : '${_title(row, urdu)} · $partyName',
    ),
    subtitle: Text(
      '${_day(row.occurredAt)} · ${urdu ? _methodLabel(row.method, true) : row.method ?? row.category ?? ''}$settlement · ${urdu ? 'اس آلے میں محفوظ' : 'Saved on this device'}',
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_moneyLabel(row.amountPaisa, urdu)),
        if (row.kind == 'customer_payment' && hasPhone)
          IconButton(
            tooltip: urdu
                ? 'کال، ایس ایم ایس یا واٹس ایپ'
                : 'Call, SMS or WhatsApp',
            icon: const Icon(Icons.chat_bubble_outline, size: 20),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (sheetContext) => Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      partyName ?? _title(row, urdu),
                      style: Theme.of(sheetContext).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    UdhaarContactActions(
                      name: partyName ?? _title(row, urdu),
                      phone: partyPhone,
                      balancePaisa: balancePaisa,
                      dueDate: null,
                      businessName: '',
                      isUrdu: urdu,
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (row.kind == 'customer_payment')
          IconButton(
            tooltip: urdu ? 'مہر والی وصولی رسید' : 'Stamped Payment receipt',
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
            onPressed: () => printWasooliReceipt(context, ref, row, urdu),
          ),
        if (row.kind.contains('payment'))
          IconButton(
            tooltip: urdu ? 'فوری درستگی' : 'Quick Edit',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => _quickEditPayment(context, ref, row, urdu),
          ),
      ],
    ),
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
  _ => u ? 'دیگر اندراج' : e.kind,
};
Widget _empty(String text) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, textAlign: TextAlign.center),
  ),
);
Widget _error(Object e, bool urdu) => Center(
  child: Text(
    urdu
        ? 'معلومات لوڈ نہیں ہو سکیں۔ دوبارہ کوشش کریں۔'
        : 'Information could not be loaded. Please try again.',
    textAlign: TextAlign.center,
  ),
);
String _operationFailure(Object error, bool urdu) => urdu
    ? 'عمل مکمل نہیں ہو سکا۔ معلومات دیکھ کر دوبارہ کوشش کریں۔'
    : 'The action could not be completed. Check the information and try again.';
void _message(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
String _moneyLabel(int paisa, bool urdu, {bool loading = false}) =>
    loading ? '…' : '${urdu ? 'روپے' : 'Rs'} ${_money(paisa)}';
String _kindLabel(String kind, bool urdu) {
  if (!urdu) {
    return switch (kind) {
      'jazzcash' || 'easypaisa' => 'Digital / UPI / QR Pay',
      _ => kind,
    };
  }
  return switch (kind) {
    'cash' => 'نقد',
    'bank' => 'بینک',
    'cheque' => 'چیک',
    'jazzcash' => 'جاز کیش',
    'easypaisa' => 'ایزی پیسہ',
    _ => 'اکاؤنٹ',
  };
}

String _methodLabel(String? method, bool urdu) {
  if (!urdu || method == null || method.isEmpty) return method ?? '';
  return _kindLabel(method, true);
}

String _statusLabel(String status, bool urdu) {
  if (!urdu) return status;
  return switch (status.toLowerCase()) {
    'posted' => 'درج',
    'confirmed' => 'تصدیق شدہ',
    'draft' => 'مسودہ',
    'cancelled' => 'منسوخ',
    'reversed' => 'واپس کیا گیا',
    'received' => 'موصول',
    'partially_received' => 'جزوی موصول',
    _ => 'دیگر',
  };
}

String _sourceLabel(String source, bool urdu) {
  if (!urdu) return source.replaceAll('_', ' ');
  return switch (source) {
    'customer_payment' => 'گاہک سے وصولی',
    'supplier_payment' => 'سپلائر کو ادائیگی',
    'sales_invoice' => 'فروخت',
    'purchase_receipt' => 'خریداری',
    'advance_applied' => 'پیشگی رقم مختص',
    'supplier_advance' => 'سپلائر کی پیشگی',
    'sales_return' => 'فروخت کی واپسی',
    'purchase_return' => 'خریداری کی واپسی',
    'opening_stock' => 'ابتدائی ذخیرہ',
    'sales_delivery' => 'سامان کی ترسیل',
    'financial_reversal' => 'مالی اندراج کی واپسی',
    _ => 'دیگر لین دین',
  };
}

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
