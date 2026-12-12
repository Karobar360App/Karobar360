import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'business_identity_widgets.dart';

class BusinessSetupCard extends StatelessWidget {
  const BusinessSetupCard({
    required this.title,
    required this.icon,
    required this.child,
    super.key,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}

class BusinessAccentPicker extends StatelessWidget {
  const BusinessAccentPicker({
    required this.selectedTheme,
    required this.isUrdu,
    required this.onSelected,
    super.key,
  });

  final String selectedTheme;
  final bool isUrdu;
  final ValueChanged<(String, int)> onSelected;

  static const _options = <(String, String, String, int)>[
    ('emerald', 'Royal Green', 'زمردی', 0xff047857),
    ('navy', 'Classic Blue', 'گہرا نیلا', 0xff172554),
    ('gold', 'Warm Gold', 'سنہری', 0xff9a6700),
    ('crimson', 'Ruby Red', 'عنابی', 0xff9f1239),
  ];

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final option in _options)
        ChoiceChip(
          avatar: CircleAvatar(radius: 9, backgroundColor: Color(option.$4)),
          label: Text(isUrdu ? option.$3 : option.$2),
          selected: selectedTheme == option.$1,
          onSelected: (_) => onSelected((option.$1, option.$4)),
        ),
    ],
  );
}

class BusinessBrandingPreview extends StatelessWidget {
  const BusinessBrandingPreview({
    required this.name,
    required this.city,
    required this.phone,
    required this.color,
    required this.isUrdu,
    this.logoData,
    this.stampData,
    super.key,
  });

  final String name;
  final String city;
  final String phone;
  final Color color;
  final bool isUrdu;
  final Uint8List? logoData;
  final Uint8List? stampData;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 24,
    runSpacing: 16,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 130,
        child: Column(
          children: [
            AutoBusinessLogo(
              name: name,
              color: color,
              isUrdu: isUrdu,
              imageData: logoData,
              size: 72,
            ),
            const SizedBox(height: 8),
            Text(isUrdu ? 'لوگو' : 'Shop logo'),
          ],
        ),
      ),
      SizedBox(
        width: 190,
        child: Column(
          children: [
            Container(
              width: 180,
              height: 100,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                border: Border.all(
                  color: color.withValues(alpha: 0.6),
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: stampData == null
                  ? Transform.rotate(
                      angle: -0.035,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name.trim().isEmpty
                                ? (isUrdu ? 'آپ کی دکان' : 'Your shop')
                                : name.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            [
                              city.trim(),
                              phone.trim(),
                            ].where((value) => value.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: color, fontSize: 10),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isUrdu ? 'سرکاری مہر' : 'OFFICIAL STAMP',
                            style: TextStyle(
                              color: color,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Image.memory(stampData!, fit: BoxFit.contain),
            ),
            const SizedBox(height: 8),
            Text(isUrdu ? 'سرکاری مہر' : 'Official stamp'),
          ],
        ),
      ),
    ],
  );
}
