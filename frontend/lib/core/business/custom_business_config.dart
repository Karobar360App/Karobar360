import 'dart:convert';

import 'package:flutter/material.dart';

class CustomBusinessConfig {
  const CustomBusinessConfig({
    this.businessTitle = '',
    this.industry = '',
    this.brands = const [],
    this.units = const [
      'Piece',
      'Kg',
      'Liter',
      'Meter',
      'Gaz',
      'Than',
      'Bori',
      'Tola',
      'Masha',
      'Sq.Ft',
      'Session',
      'Box',
    ],
    this.tags = const [
      'New',
      'Used',
      'Repairing',
      'Order',
      'Warranty',
      'Service',
    ],
    this.serviceNoStock = false,
    this.extraFieldLabels = const [],
  });

  final String businessTitle;
  final String industry;
  final List<String> brands;
  final List<String> units;
  final List<String> tags;
  final bool serviceNoStock;
  final List<String> extraFieldLabels;

  static const presets = [
    'Wholesale/Retail',
    'Mobile & Repairing',
    'Garments/Tailoring',
    'Iron/Hardware',
    'Gold/Jewellery',
    'Salon/Clinic/Services',
    'Pharmacy',
    'Dairy/Bakery',
    'Auto/Solar/Custom',
  ];

  factory CustomBusinessConfig.fromPreferences(String preferencesJson) {
    try {
      final values = jsonDecode(preferencesJson);
      if (values is! Map<String, dynamic>) return const CustomBusinessConfig();
      final raw = values['customBusinessConfig'];
      if (raw is! Map<String, dynamic>) return const CustomBusinessConfig();
      List<String> strings(Object? value, List<String> fallback) =>
          value is List
          ? value
                .whereType<String>()
                .map((item) => item.trim())
                .where((item) => item.isNotEmpty)
                .toList()
          : fallback;
      return CustomBusinessConfig(
        businessTitle: raw['businessTitle'] is String
            ? raw['businessTitle'] as String
            : '',
        industry: raw['industry'] is String ? raw['industry'] as String : '',
        brands: strings(raw['brands'], const []),
        units: strings(raw['units'], const CustomBusinessConfig().units),
        tags: strings(raw['tags'], const CustomBusinessConfig().tags),
        serviceNoStock: raw['serviceNoStock'] == true,
        extraFieldLabels: strings(raw['extraFieldLabels'], const []),
      );
    } on FormatException {
      return const CustomBusinessConfig();
    }
  }

  Map<String, Object> toJson({String? businessTitle}) => {
    'businessTitle': businessTitle?.trim() ?? this.businessTitle.trim(),
    'industry': industry.trim(),
    'brands': brands,
    'units': units,
    'tags': tags,
    'serviceNoStock': serviceNoStock,
    'extraFieldLabels': extraFieldLabels.take(2).toList(),
  };
}

class CustomBusinessConfigEditor extends StatefulWidget {
  const CustomBusinessConfigEditor({
    required this.initialValue,
    required this.isUrdu,
    required this.onChanged,
    super.key,
  });

  final CustomBusinessConfig initialValue;
  final bool isUrdu;
  final ValueChanged<CustomBusinessConfig> onChanged;

  @override
  State<CustomBusinessConfigEditor> createState() =>
      _CustomBusinessConfigEditorState();
}

class _CustomBusinessConfigEditorState
    extends State<CustomBusinessConfigEditor> {
  late final _industry = TextEditingController(
    text: widget.initialValue.industry,
  );
  late final _brandInput = TextEditingController();
  late final _unitInput = TextEditingController();
  late final _tagInput = TextEditingController();
  late final _extraInput = TextEditingController();
  late List<String> _brands = List.of(widget.initialValue.brands);
  late List<String> _units = List.of(widget.initialValue.units);
  late List<String> _tags = List.of(widget.initialValue.tags);
  late List<String> _extraFields = List.of(
    widget.initialValue.extraFieldLabels,
  );
  late bool _serviceNoStock = widget.initialValue.serviceNoStock;

  @override
  void dispose() {
    _industry.dispose();
    _brandInput.dispose();
    _unitInput.dispose();
    _tagInput.dispose();
    _extraInput.dispose();
    super.dispose();
  }

  CustomBusinessConfig get _value => CustomBusinessConfig(
    businessTitle: widget.initialValue.businessTitle,
    industry: _industry.text,
    brands: _brands,
    units: _units,
    tags: _tags,
    serviceNoStock: _serviceNoStock,
    extraFieldLabels: _extraFields,
  );

  void _emit() => widget.onChanged(_value);

  @override
  Widget build(BuildContext context) {
    final ur = widget.isUrdu;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ur ? 'کاروبار کی اپنی ترتیب' : 'Customize your business',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _industry,
          onChanged: (_) => _emit(),
          decoration: InputDecoration(
            labelText: ur ? 'کاروبار / صنعت' : 'Business / industry',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final preset in CustomBusinessConfig.presets)
              ActionChip(
                label: Text(preset),
                onPressed: () {
                  _industry.text = preset;
                  _emit();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        _listEditor(
          title: ur ? 'برانڈز / کمپنیاں' : 'Brands / companies',
          hint: ur ? 'برانڈ شامل کریں' : 'Add a brand',
          controller: _brandInput,
          values: _brands,
          onAdd: (value) => _brands = [..._brands, value],
        ),
        _listEditor(
          title: ur ? 'پیمائش کی اکائیاں' : 'Measurement units',
          hint: ur ? 'اکائی شامل کریں' : 'Add a unit',
          controller: _unitInput,
          values: _units,
          onAdd: (value) => _units = [..._units, value],
        ),
        _listEditor(
          title: ur ? 'آئٹم / بل ٹیگ' : 'Item / bill tags',
          hint: ur ? 'ٹیگ شامل کریں' : 'Add a tag',
          controller: _tagInput,
          values: _tags,
          onAdd: (value) => _tags = [..._tags, value],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _serviceNoStock,
          onChanged: (value) {
            setState(() => _serviceNoStock = value);
            _emit();
          },
          title: Text(
            ur
                ? 'نئی سروس آئٹمز میں اسٹاک نہ رکھیں'
                : 'Default new products to service / no stock',
          ),
        ),
        _listEditor(
          title: ur
              ? 'اضافی فیلڈ لیبل (زیادہ سے زیادہ ۲)'
              : 'Extra field labels (up to 2)',
          hint: ur ? 'فیلڈ کا نام شامل کریں' : 'Add a field label',
          controller: _extraInput,
          values: _extraFields,
          maximum: 2,
          onAdd: (value) => _extraFields = [..._extraFields, value],
        ),
      ],
    );
  }

  Widget _listEditor({
    required String title,
    required String hint,
    required TextEditingController controller,
    required List<String> values,
    required ValueChanged<String> onAdd,
    int maximum = 100,
  }) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                decoration: InputDecoration(hintText: hint),
                onSubmitted: (_) => _add(controller, values, maximum, onAdd),
              ),
            ),
            IconButton(
              tooltip: hint,
              onPressed: () => _add(controller, values, maximum, onAdd),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final value in values)
              InputChip(
                label: Text(value),
                onDeleted: () {
                  setState(() => values.remove(value));
                  _emit();
                },
              ),
          ],
        ),
      ],
    ),
  );

  void _add(
    TextEditingController controller,
    List<String> values,
    int maximum,
    ValueChanged<String> add,
  ) {
    final value = controller.text.trim();
    if (value.isEmpty ||
        values.length >= maximum ||
        values.any((item) => item.toLowerCase() == value.toLowerCase())) {
      return;
    }
    setState(() {
      add(value);
      controller.clear();
    });
    _emit();
  }
}
