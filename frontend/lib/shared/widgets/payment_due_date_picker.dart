import 'package:flutter/material.dart';

class PaymentDueDatePicker extends StatefulWidget {
  const PaymentDueDatePicker({
    required this.isUrdu,
    required this.onChanged,
    super.key,
  });

  final bool isUrdu;
  final ValueChanged<DateTime?> onChanged;

  @override
  State<PaymentDueDatePicker> createState() => _PaymentDueDatePickerState();
}

class _PaymentDueDatePickerState extends State<PaymentDueDatePicker> {
  DateTime? _date;

  String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  void _select(DateTime date) {
    final selected = DateTime(date.year, date.month, date.day);
    setState(() => _date = selected);
    widget.onChanged(selected);
  }

  Future<void> _customDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime(now.year, now.month, now.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: widget.isUrdu
          ? 'ادائیگی کی تاریخ منتخب کریں'
          : 'Choose due date',
    );
    if (selected != null) _select(selected);
  }

  @override
  Widget build(BuildContext context) {
    final isUrdu = widget.isUrdu;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final choices = <(String, int)>[
      (isUrdu ? 'آج' : 'Today', 0),
      (isUrdu ? '۷ دن' : '+7 days', 7),
      (isUrdu ? '۱۵ دن' : '+15 days', 15),
      (isUrdu ? '۳۰ دن' : '+30 days', 30),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: InputDecoration(
            labelText: isUrdu
                ? 'ادائیگی کی آخری تاریخ / واپسی کی تاریخ'
                : 'Payment Due Date',
            suffixIcon: const Icon(Icons.event_outlined),
          ),
          child: Text(
            _date == null
                ? (isUrdu ? 'تاریخ منتخب کریں' : 'Choose a date')
                : _dateLabel(_date!),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (label, days) in choices)
              ChoiceChip(
                label: Text(label),
                selected: _date == today.add(Duration(days: days)),
                onSelected: (_) => _select(today.add(Duration(days: days))),
              ),
            ActionChip(
              avatar: const Icon(Icons.calendar_month_outlined, size: 18),
              label: Text(isUrdu ? 'کیلنڈر' : 'Custom date'),
              onPressed: _customDate,
            ),
          ],
        ),
      ],
    );
  }
}
