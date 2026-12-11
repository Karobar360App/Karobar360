import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/sales/sales_repository.dart';

class ReportsPage extends ConsumerWidget {
  const ReportsPage({required this.isUrdu, super.key});
  final bool isUrdu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(salesInvoicesProvider);
    final totalSales = invoices.asData?.value
            .fold<int>(0, (s, i) => s + i.totalPaisa) ??
        0;
    return Scaffold(
      appBar: AppBar(title: Text(isUrdu ? 'رپورٹس اور منافع' : 'Reports & Profit')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(isUrdu ? 'کل فروخت' : 'Total Sales'),
              Text('$totalSales'),
            ],
          ),
        ),
      ),
    );
  }
}
