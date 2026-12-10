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
    this.extraFieldsEnabled,
    this.showIslamicContent = true,
  });

  final String businessTitle;
  final String industry;
  final List<String> brands;
  final List<String> units;
  final List<String> tags;
  final bool serviceNoStock;
  final List<String> extraFieldLabels;
  final bool? extraFieldsEnabled;
  final bool showIslamicContent;

  bool get hasExtraFields => extraFieldsEnabled ?? extraFieldLabels.isNotEmpty;

  CustomBusinessConfig copyWith({bool? showIslamicContent}) =>
      CustomBusinessConfig(
        businessTitle: businessTitle,
        industry: industry,
        brands: brands,
        units: units,
        tags: tags,
        serviceNoStock: serviceNoStock,
        extraFieldLabels: extraFieldLabels,
        extraFieldsEnabled: extraFieldsEnabled,
        showIslamicContent: showIslamicContent ?? this.showIslamicContent,
      );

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
      final extraFieldLabels = strings(raw['extraFieldLabels'], const []);
      return CustomBusinessConfig(
        businessTitle: raw['businessTitle'] is String
            ? raw['businessTitle'] as String
            : '',
        industry: raw['industry'] is String ? raw['industry'] as String : '',
        brands: strings(raw['brands'], const []),
        units: strings(raw['units'], const CustomBusinessConfig().units),
        tags: strings(raw['tags'], const CustomBusinessConfig().tags),
        serviceNoStock: raw['serviceNoStock'] == true,
        extraFieldLabels: extraFieldLabels,
        extraFieldsEnabled: raw['extraFieldsEnabled'] is bool
            ? raw['extraFieldsEnabled'] as bool
            : extraFieldLabels.isNotEmpty,
        showIslamicContent: raw['showIslamicContent'] != false,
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
    'extraFieldsEnabled': hasExtraFields,
    'showIslamicContent': showIslamicContent,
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
  late bool _extraFieldsEnabled = widget.initialValue.hasExtraFields;
  late bool _showIslamicContent = widget.initialValue.showIslamicContent;

  @override
  void dispose() {
    _brandInput.dispose();
    _unitInput.dispose();
    _tagInput.dispose();
    _extraInput.dispose();
    super.dispose();
  }

  CustomBusinessConfig get _value => CustomBusinessConfig(
    businessTitle: widget.initialValue.businessTitle,
    industry: widget.initialValue.industry,
    brands: _brands,
    units: _units,
    tags: _tags,
    serviceNoStock: _serviceNoStock,
    extraFieldLabels: _extraFields,
    extraFieldsEnabled: _extraFieldsEnabled,
    showIslamicContent: _showIslamicContent,
  );

  void _emit() => widget.onChanged(_value);

  @override
  Widget build(BuildContext context) {
    final ur = widget.isUrdu;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ur ? 'اپنے کاروبار کے مطابق ڈھالیں' : 'Tailor to Your Business',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              key: const Key('show-islamic-content-toggle'),
              contentPadding: EdgeInsets.zero,
              value: _showIslamicContent,
              onChanged: (value) {
                setState(() => _showIslamicContent = value);
                _emit();
              },
              title: Text(
                ur
                    ? 'اسلامی تاریخ اور برکت کی دعا دکھائیں'
                    : 'Show Daily Islamic Barkat & Hijri Date',
              ),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _serviceNoStock,
              onChanged: (value) {
                setState(() => _serviceNoStock = value);
                _emit();
              },
              title: Text(
                ur
                    ? 'سروس بلنگ (بغیر اسٹاک کے بل بنائیں)'
                    : 'Service Billing Mode (No Stock Required)',
              ),
            ),
            _listEditor(
              title: ur ? 'اپنی کمپنیاں شامل کریں' : 'Add Your Brands',
              hint: ur ? 'کمپنی کا نام' : 'Brand name',
              controller: _brandInput,
              values: _brands,
              onAdd: (value) => _brands = [..._brands, value],
            ),
            _listEditor(
              title: ur ? 'اپنے پیمانے' : 'Custom Units',
              hint: ur ? 'اکائی شامل کریں' : 'Add a unit',
              controller: _unitInput,
              values: _units,
              onAdd: (value) => _units = [..._units, value],
            ),
            _listEditor(
              title: ur ? 'بل ٹیگ' : 'Bill tags',
              hint: ur ? 'ٹیگ شامل کریں' : 'Add a tag',
              controller: _tagInput,
              values: _tags,
              onAdd: (value) => _tags = [..._tags, value],
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _extraFieldsEnabled,
              onChanged: (value) {
                setState(() => _extraFieldsEnabled = value);
                _emit();
              },
              title: Text(ur ? 'بل پر اضافی خانہ' : 'Extra Bill Field'),
            ),
            if (_extraFieldsEnabled)
              _listEditor(
                title: ur
                    ? 'خانے کا نام (زیادہ سے زیادہ ۲)'
                    : 'Field label (up to 2)',
                hint: ur
                    ? 'مثلاً IMEI، سائز یا کیرٹ'
                    : 'e.g. IMEI, Size or Carat',
                controller: _extraInput,
                values: _extraFields,
                maximum: 2,
                onAdd: (value) => _extraFields = [..._extraFields, value],
              ),
          ],
        ),
      ),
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
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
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
