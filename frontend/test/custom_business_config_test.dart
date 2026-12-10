import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/business/custom_business_config.dart';

void main() {
  test(
    'custom business preferences round-trip and preserve editable lists',
    () {
      const config = CustomBusinessConfig(
        industry: 'Mobile & Repairing',
        brands: ['Samsung', 'Mughal Steel'],
        units: ['Piece', 'Tola'],
        tags: ['Repairing', 'Warranty'],
        serviceNoStock: true,
        extraFieldLabels: ['IMEI / Serial', 'Batch'],
      );
      final preferences = jsonEncode({
        'invoice_prefix': 'ST',
        'customBusinessConfig': config.toJson(businessTitle: 'Example Shop'),
      });

      final restored = CustomBusinessConfig.fromPreferences(preferences);

      expect(restored.businessTitle, 'Example Shop');
      expect(restored.industry, 'Mobile & Repairing');
      expect(restored.brands, ['Samsung', 'Mughal Steel']);
      expect(restored.units, ['Piece', 'Tola']);
      expect(restored.tags, ['Repairing', 'Warranty']);
      expect(restored.serviceNoStock, isTrue);
      expect(restored.extraFieldLabels, ['IMEI / Serial', 'Batch']);
    },
  );

  test('custom config tolerates legacy preferences and caps extra labels', () {
    final config = const CustomBusinessConfig(
      extraFieldLabels: ['IMEI', 'Batch', 'Unused'],
    );

    final restored = CustomBusinessConfig.fromPreferences(
      jsonEncode({'customBusinessConfig': config.toJson()}),
    );

    expect(restored.extraFieldLabels, ['IMEI', 'Batch']);
    expect(
      CustomBusinessConfig.fromPreferences('{"existing":true}').industry,
      isEmpty,
    );
  });
}
