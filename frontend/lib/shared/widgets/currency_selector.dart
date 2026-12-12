import 'package:flutter/material.dart';

import '../../core/config/currency.dart';

/// Currency dropdown used in Shop Setup and Settings. Shows the eight
/// supported currencies as `PKR (Rs)`, `INR (₹)`, and so on.
class CurrencySelector extends StatelessWidget {
  const CurrencySelector({
    required this.value,
    required this.onChanged,
    required this.label,
    this.fieldKey,
    super.key,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final selected = isSupportedCurrencyCode(value)
        ? shopCurrencyForCode(value).code
        : shopCurrencies.first.code;
    return DropdownButtonFormField<String>(
      key: fieldKey,
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final currency in shopCurrencies)
          DropdownMenuItem(value: currency.code, child: Text(currency.label)),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}
