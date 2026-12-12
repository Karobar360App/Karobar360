import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/database/local_database.dart';
import '../../core/database/database_providers.dart';
import '../purchases/purchase_repository.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/udhaar_contact_actions.dart';
import '../account_codes.dart';
import 'supplier_repository.dart';

class SuppliersPage extends ConsumerStatefulWidget {
  const SuppliersPage({required this.isUrdu, super.key});
  final bool isUrdu;

  @override
  ConsumerState<SuppliersPage> createState() => _SuppliersPageState();
}

class _SuppliersPageState extends ConsumerState<SuppliersPage> {
  final _search = TextEditingController();
  bool _inactive = false;
  Timer? _searchDebounce;
  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider);
    return Scaffold(
      body: suppliers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text(AppStrings.of(context).errorMessage(error))),
        data: (all) {
          final query = _search.text.trim().toLowerCase();
          final accountCodes = accountCodesById(
            all.map((row) => row.id),
            prefix: 'S',
          );
          final visible = all.where((supplier) {
            if (supplier.isActive == _inactive) return false;
            return query.isEmpty ||
                supplier.name.toLowerCase().contains(query) ||
                accountCodes[supplier.id]!.toLowerCase().contains(query) ||
                (supplier.contactName?.toLowerCase().contains(query) ??
                    false) ||
                (supplier.phone?.toLowerCase().contains(query) ?? false) ||
                (supplier.market?.toLowerCase().contains(query) ?? false) ||
                (supplier.address?.toLowerCase().contains(query) ?? false);
          }).toList();
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(
                      title: t('Suppliers', 'سپلائر'),
                      subtitle: t(
                        'Every supplier, its account code and its payable balance.',
                        'ہر سپلائر، اس کا اکاؤنٹ کوڈ اور واجب الادا رقم۔',
                      ),
                      action: FilledButton.icon(
                        onPressed: () => _edit(context),
                        icon: const Icon(Icons.add),
                        label: Text(t('+ Add Supplier', '+ نیا سپلائر')),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (_) {
                        _searchDebounce?.cancel();
                        _searchDebounce = Timer(
                          const Duration(milliseconds: 200),
                          () {
                            if (mounted) setState(() {});
                          },
                        );
                      },
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: t(
                          'Search account ID, name, phone or city',
                          'اکاؤنٹ کوڈ، نام، فون یا شہر تلاش کریں',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(t('Active', 'فعال')),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(t('Inactive', 'غیر فعال')),
                        ),
                      ],
                      selected: {_inactive},
                      onSelectionChanged: (selection) =>
                          setState(() => _inactive = selection.first),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: visible.isEmpty
                          ? EmptyState(
                              icon: Icons.local_shipping_outlined,
                              title: t(
                                'No suppliers found',
                                'کوئی سپلائر نہیں ملا',
                              ),
                              message: t(
                                'Add a real supplier to keep their contact details here.',
                                'سپلائر کی اصل رابطہ تفصیل شامل کریں۔',
                              ),
                            )
                          : ListView.separated(
                              itemCount: visible.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final supplier = visible[index];
                                return Card(
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      child: Icon(
                                        Icons.local_shipping_outlined,
                                      ),
                                    ),
                                    title: Text(
                                      '${accountCodes[supplier.id]} · ${supplier.name}',
                                    ),
                                    subtitle: Text(
                                      [
                                        if ((supplier.contactName ?? '')
                                            .isNotEmpty)
                                          supplier.contactName!,
                                        if ((supplier.phone ?? '').isNotEmpty)
                                          supplier.phone!,
                                        if ((supplier.market ?? '').isNotEmpty)
                                          supplier.market!,
                                      ].join(' · '),
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => SupplierProfilePage(
                                          supplier: supplier,
                                          accountCode:
                                              accountCodes[supplier.id]!,
                                          isUrdu: widget.isUrdu,
                                          onEdit: () async {
                                            if (await _edit(
                                                  context,
                                                  supplier,
                                                ) &&
                                                context.mounted) {
                                              Navigator.of(context).pop();
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<bool> _edit(BuildContext context, [Supplier? supplier]) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SupplierForm(supplier: supplier, isUrdu: widget.isUrdu),
    );
    if (saved == true && mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(t('Supplier saved', 'سپلائر محفوظ ہوگیا'))),
      );
    }
    return saved == true;
  }
}

class SupplierProfilePage extends ConsumerWidget {
  const SupplierProfilePage({
    required this.supplier,
    required this.accountCode,
    required this.isUrdu,
    required this.onEdit,
    super.key,
  });
  final Supplier supplier;
  final String accountCode;
  final bool isUrdu;
  final Future<void> Function() onEdit;

  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(localDatabaseProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Supplier profile', 'سپلائر پروفائل')),
        actions: [
          IconButton(
            tooltip: t('Edit', 'ترمیم'),
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: StreamBuilder<List<SupplierLedgerEntry>>(
        stream: (db.select(
          db.supplierLedgerEntries,
        )..where((entry) => entry.supplierId.equals(supplier.id))).watch(),
        builder: (context, snapshot) {
          final ledger = snapshot.data ?? const <SupplierLedgerEntry>[];
          final payable = ledger.fold<int>(
            0,
            (sum, row) => sum + row.payableDeltaPaisa,
          );
          final advance = ledger.fold<int>(
            0,
            (sum, row) => sum + row.advanceDeltaPaisa,
          );
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '$accountCode · ${supplier.name}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              _Detail(
                label: t('Contact person', 'رابطہ شخص'),
                value: supplier.contactName,
              ),
              _Detail(label: t('Phone', 'فون'), value: supplier.phone),
              _Detail(label: t('Address', 'پتہ'), value: supplier.address),
              _Detail(label: t('Market', 'مارکیٹ'), value: supplier.market),
              _Detail(label: t('Notes', 'نوٹس'), value: supplier.notes),
              _Detail(
                label: t('Status', 'حیثیت'),
                value: t(
                  supplier.isActive ? 'Active' : 'Inactive',
                  supplier.isActive ? 'فعال' : 'غیر فعال',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  Chip(
                    label: Text(
                      '${t('Amount payable', 'ہم نے دینے ہیں')}: ${_paisa(payable)}',
                    ),
                  ),
                  Chip(
                    label: Text('${t('Advance', 'پیشگی')}: ${_paisa(advance)}'),
                  ),
                ],
              ),
              if (payable > 0)
                FutureBuilder<({DateTime? dueDate, String businessName})>(
                  future: _supplierReminderDetails(db),
                  builder: (context, details) {
                    if (!details.hasData) {
                      return const LinearProgressIndicator();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: UdhaarContactActions(
                        name: supplier.name,
                        phone: supplier.phone,
                        balancePaisa: payable,
                        dueDate: details.data!.dueDate,
                        businessName: details.data!.businessName,
                        isUrdu: isUrdu,
                        isPayable: true,
                      ),
                    );
                  },
                ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _recordAmount(context, ref, advance: true),
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(t('Record advance', 'پیشگی درج کریں')),
                  ),
                  OutlinedButton.icon(
                    onPressed: payable <= 0
                        ? null
                        : () => _recordAmount(context, ref, advance: false),
                    icon: const Icon(Icons.receipt_long),
                    label: Text(t('Record payment', 'ادائیگی درج کریں')),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                t('Purchase history', 'خریداری کی تاریخ'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              StreamBuilder<List<PurchaseReceipt>>(
                stream:
                    (db.select(db.purchaseReceipts)..where(
                          (receipt) => receipt.supplierId.equals(supplier.id),
                        ))
                        .watch(),
                builder: (context, purchases) {
                  final rows = purchases.data ?? const <PurchaseReceipt>[];
                  if (rows.isEmpty) {
                    return ListTile(
                      title: Text(
                        t('No purchases recorded', 'کوئی خریداری درج نہیں'),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final receipt in rows)
                        ListTile(
                          leading: const Icon(Icons.receipt),
                          title: Text(receipt.invoiceNumber),
                          subtitle: Text(
                            [
                              t('Saved on this device', 'اس آلے میں محفوظ'),
                              if (receipt.dueDate != null)
                                '${t('Due', 'آخری تاریخ')}: ${receipt.dueDate!.toLocal()}',
                              receipt.receivedAt.toLocal().toString(),
                            ].join(' · '),
                          ),
                          trailing: Text(_paisa(receipt.totalPaisa)),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Text(
                t('Supplier ledger', 'سپلائر کھاتہ'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (ledger.isEmpty)
                ListTile(
                  title: Text(
                    t('No ledger entries yet', 'ابھی کوئی کھاتہ درج نہیں'),
                  ),
                ),
              for (final entry in ledger.reversed)
                ListTile(
                  leading: Icon(
                    entry.advanceDeltaPaisa != 0
                        ? Icons.account_balance_wallet_outlined
                        : Icons.menu_book_outlined,
                  ),
                  title: Text(_ledgerLabel(entry.sourceType)),
                  subtitle: Text(
                    '${entry.occurredAt.toLocal()} · ${t('Saved on this device', 'اس آلے میں محفوظ')}',
                  ),
                  trailing: Text(
                    entry.payableDeltaPaisa != 0
                        ? _paisa(entry.payableDeltaPaisa)
                        : _paisa(entry.advanceDeltaPaisa),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<({DateTime? dueDate, String businessName})> _supplierReminderDetails(
    LocalDatabase database,
  ) async {
    final receipts =
        await (database.select(database.purchaseReceipts)
              ..where((row) => row.supplierId.equals(supplier.id))
              ..where((row) => row.dueDate.isNotNull()))
            .get();
    final profile = await database
        .select(database.localBusinessProfile)
        .getSingleOrNull();
    final dueDates =
        receipts.map((row) => row.dueDate).whereType<DateTime>().toList()
          ..sort();
    return (dueDate: dueDates.firstOrNull, businessName: profile?.name ?? '');
  }

  Future<void> _recordAmount(
    BuildContext context,
    WidgetRef ref, {
    required bool advance,
  }) async {
    final amount = TextEditingController();
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          t(
            advance ? 'Supplier advance (paisa)' : 'Supplier payment (paisa)',
            advance ? 'سپلائر پیشگی (پیسہ)' : 'سپلائر ادائیگی (پیسہ)',
          ),
        ),
        content: TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: t('Amount in paisa', 'رقم پیسہ میں'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('Cancel', 'منسوخ')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, int.tryParse(amount.text)),
            child: Text(t('Save', 'محفوظ کریں')),
          ),
        ],
      ),
    );
    if (value == null || value <= 0) return;
    final repo = ref.read(purchaseRepositoryProvider);
    final key =
        'supplier-${advance ? 'advance' : 'payment'}-${DateTime.now().microsecondsSinceEpoch}';
    try {
      final entryId = advance
          ? await repo.recordSupplierAdvance(
              supplier.id,
              value,
              idempotencyKey: key,
            )
          : await repo.recordSupplierPayment(
              supplier.id,
              value,
              idempotencyKey: key,
            );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                advance
                    ? 'Supplier advance posted.'
                    : 'Supplier payment posted.',
                advance
                    ? 'سپلائر کی پیشگی درج ہو گئی۔'
                    : 'سپلائر کی ادائیگی درج ہو گئی۔',
              ),
            ),
            action: SnackBarAction(
              label: t('Undo', 'واپس کریں'),
              onPressed: () => _undoSupplierPayment(context, ref, entryId),
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }

  Future<void> _undoSupplierPayment(
    BuildContext context,
    WidgetRef ref,
    String entryId,
  ) async {
    try {
      await ref
          .read(purchaseRepositoryProvider)
          .reverseSupplierPayment(
            entryId,
            reason: 'Immediate undo',
            idempotencyKey: 'supplier-payment-undo-$entryId',
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('Supplier payment reversed.', 'سپلائر کی ادائیگی واپس ہو گئی۔'),
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }

  String _ledgerLabel(String source) => switch (source) {
    'purchase_receipt' => t('Purchase payable', 'خریداری واجب الادا'),
    'advance_applied' => t('Advance applied', 'پیشگی استعمال'),
    'supplier_advance' => t('Advance paid', 'پیشگی ادا'),
    'supplier_payment' => t('Payment made', 'ادائیگی کی'),
    'purchase_return' => t('Purchase return', 'خریداری واپسی'),
    _ => isUrdu ? 'دیگر اندراج' : source,
  };

  String _paisa(int value) =>
      '${isUrdu ? 'روپے' : 'PKR'} ${value ~/ 100}.${(value % 100).abs().toString().padLeft(2, '0')}';
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value});
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    if (value == null || value!.trim().isEmpty) return const SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: Theme.of(context).textTheme.labelLarge),
      subtitle: Text(value!),
    );
  }
}

class _SupplierForm extends ConsumerStatefulWidget {
  const _SupplierForm({required this.supplier, required this.isUrdu});
  final Supplier? supplier;
  final bool isUrdu;

  @override
  ConsumerState<_SupplierForm> createState() => _SupplierFormState();
}

class _SupplierFormState extends ConsumerState<_SupplierForm> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  late bool _active;
  bool _saving = false;
  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  void initState() {
    super.initState();
    final supplier = widget.supplier;
    _fields = {
      'name': TextEditingController(text: supplier?.name ?? ''),
      'contact': TextEditingController(text: supplier?.contactName ?? ''),
      'phone': TextEditingController(text: supplier?.phone ?? ''),
      'address': TextEditingController(text: supplier?.address ?? ''),
      'market': TextEditingController(text: supplier?.market ?? ''),
      'notes': TextEditingController(text: supplier?.notes ?? ''),
    };
    _active = supplier?.isActive ?? true;
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      t(
        widget.supplier == null ? 'Add supplier' : 'Edit supplier',
        widget.supplier == null ? 'سپلائر شامل کریں' : 'سپلائر میں ترمیم',
      ),
    ),
    content: SizedBox(
      width: 520,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(
                'name',
                t('Supplier name *', 'سپلائر کا نام *'),
                required: true,
              ),
              _field('contact', t('Contact person', 'رابطہ شخص')),
              _field(
                'phone',
                t('Phone number', 'فون نمبر'),
                keyboard: TextInputType.phone,
              ),
              _field('address', t('Address', 'پتہ'), maxLines: 2),
              _field('market', t('Market', 'مارکیٹ')),
              _field('notes', t('Notes', 'نوٹس'), maxLines: 3),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('Supplier is active', 'سپلائر فعال ہے')),
                value: _active,
                onChanged: (value) => setState(() => _active = value),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: Text(t('Cancel', 'منسوخ')),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(t('Save supplier', 'سپلائر محفوظ کریں')),
      ),
    ],
  );

  Widget _field(
    String key,
    String label, {
    bool required = false,
    TextInputType? keyboard,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: _fields[key],
      keyboardType: keyboard,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label),
      validator: required
          ? (value) => value == null || value.trim().isEmpty
                ? t('Required', 'ضروری ہے')
                : null
          : null,
    ),
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(supplierRepositoryProvider)
          .save(
            SupplierDraft(
              name: _fields['name']!.text,
              contactName: _fields['contact']!.text,
              phone: _fields['phone']!.text,
              address: _fields['address']!.text,
              market: _fields['market']!.text,
              notes: _fields['notes']!.text,
              isActive: _active,
            ),
            id: widget.supplier?.id,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }
}
