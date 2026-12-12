import 'dart:convert';

import 'package:flutter/material.dart';

/// A starter product seeded for a business type so a new shopkeeper sees rich
/// visual tiles and realistic prices on the very first screen.
class StarterProduct {
  const StarterProduct({
    required this.name,
    required this.category,
    required this.unit,
    required this.pricePaisa,
    required this.costPaisa,
    this.stock = 24,
  });

  final String name;
  final String category;
  final String unit;
  final int pricePaisa;
  final int costPaisa;
  final int stock;
}

/// One of the seven supported business types. Each type carries its own
/// measurement units, category icon badges and starter sample items.
class BusinessTypePreset {
  const BusinessTypePreset({
    required this.key,
    required this.en,
    required this.ur,
    required this.icon,
    required this.units,
    required this.categories,
    required this.starters,
  });

  final String key;
  final String en;
  final String ur;
  final IconData icon;
  final List<String> units;
  final Map<String, IconData> categories;
  final List<StarterProduct> starters;

  String label(bool isUrdu) => isUrdu ? ur : en;
}

const businessTypePresets = <BusinessTypePreset>[
  BusinessTypePreset(
    key: 'kiryana',
    en: 'Kiryana & General Store',
    ur: 'کریانہ اور جنرل اسٹور',
    icon: Icons.storefront_outlined,
    units: ['pcs', 'kg', 'pack', 'box', 'liter'],
    categories: {
      'Grocery': Icons.rice_bowl,
      'Beverages': Icons.local_drink,
      'Snacks': Icons.cookie_outlined,
      'Dairy': Icons.egg_outlined,
      'Cleaning': Icons.cleaning_services_outlined,
    },
    starters: [
      StarterProduct(
        name: 'Basmati Rice 5 kg',
        category: 'Grocery',
        unit: 'pcs',
        pricePaisa: 210000,
        costPaisa: 190000,
      ),
      StarterProduct(
        name: 'Cooking Oil 1 L',
        category: 'Grocery',
        unit: 'pcs',
        pricePaisa: 65000,
        costPaisa: 59000,
      ),
      StarterProduct(
        name: 'Sugar',
        category: 'Grocery',
        unit: 'kg',
        pricePaisa: 14500,
        costPaisa: 13500,
        stock: 60,
      ),
      StarterProduct(
        name: 'Green Tea 190 g',
        category: 'Beverages',
        unit: 'pcs',
        pricePaisa: 45000,
        costPaisa: 40500,
      ),
      StarterProduct(
        name: 'Milk Pack 1 L',
        category: 'Dairy',
        unit: 'pcs',
        pricePaisa: 32000,
        costPaisa: 29500,
      ),
      StarterProduct(
        name: 'Biscuit Family Pack',
        category: 'Snacks',
        unit: 'pcs',
        pricePaisa: 12000,
        costPaisa: 10500,
      ),
    ],
  ),
  BusinessTypePreset(
    key: 'mobile',
    en: 'Mobile & Electronics',
    ur: 'موبائل اور الیکٹرانکس',
    icon: Icons.smartphone_outlined,
    units: ['pcs', 'box', 'pack'],
    categories: {
      'Mobiles': Icons.smartphone,
      'Chargers': Icons.power_outlined,
      'Cables': Icons.cable_outlined,
      'Earphones': Icons.headphones_outlined,
      'Accessories': Icons.devices_other_outlined,
    },
    starters: [
      StarterProduct(
        name: 'Smartphone 128 GB',
        category: 'Mobiles',
        unit: 'pcs',
        pricePaisa: 4250000,
        costPaisa: 4050000,
        stock: 6,
      ),
      StarterProduct(
        name: 'Fast Charger 25 W',
        category: 'Chargers',
        unit: 'pcs',
        pricePaisa: 185000,
        costPaisa: 150000,
      ),
      StarterProduct(
        name: 'USB-C Cable 1 m',
        category: 'Cables',
        unit: 'pcs',
        pricePaisa: 45000,
        costPaisa: 30000,
      ),
      StarterProduct(
        name: 'Hands-free Earphones',
        category: 'Earphones',
        unit: 'pcs',
        pricePaisa: 65000,
        costPaisa: 48000,
      ),
      StarterProduct(
        name: 'Tempered Glass',
        category: 'Accessories',
        unit: 'pcs',
        pricePaisa: 20000,
        costPaisa: 9000,
      ),
    ],
  ),
  BusinessTypePreset(
    key: 'pharmacy',
    en: 'Pharmacy & Medical',
    ur: 'فارمیسی اور میڈیکل',
    icon: Icons.medical_services_outlined,
    units: ['pcs', 'pack', 'box', 'bottle'],
    categories: {
      'Tablets': Icons.medication_outlined,
      'Syrups': Icons.local_pharmacy_outlined,
      'Injection': Icons.vaccines_outlined,
      'First Aid': Icons.healing_outlined,
      'Baby Care': Icons.child_care_outlined,
    },
    starters: [
      StarterProduct(
        name: 'Panadol 500 mg (10)',
        category: 'Tablets',
        unit: 'pack',
        pricePaisa: 4500,
        costPaisa: 3700,
        stock: 120,
      ),
      StarterProduct(
        name: 'Cough Syrup 120 ml',
        category: 'Syrups',
        unit: 'bottle',
        pricePaisa: 22000,
        costPaisa: 18500,
      ),
      StarterProduct(
        name: 'Antiseptic Cream',
        category: 'First Aid',
        unit: 'pcs',
        pricePaisa: 16000,
        costPaisa: 12500,
      ),
      StarterProduct(
        name: 'Vitamin D3 Drops',
        category: 'Baby Care',
        unit: 'bottle',
        pricePaisa: 38000,
        costPaisa: 32000,
      ),
    ],
  ),
  BusinessTypePreset(
    key: 'garments',
    en: 'Garments & Footwear',
    ur: 'کپڑے اور جوتے',
    icon: Icons.checkroom_outlined,
    units: ['pcs', 'meter', 'pack', 'dozen'],
    categories: {
      'Shirts': Icons.checkroom,
      'Trousers': Icons.dry_cleaning_outlined,
      'Kurta': Icons.style_outlined,
      'Shoes': Icons.ice_skating_outlined,
      'Fabric': Icons.texture_outlined,
    },
    starters: [
      StarterProduct(
        name: 'Cotton Shirt',
        category: 'Shirts',
        unit: 'pcs',
        pricePaisa: 250000,
        costPaisa: 195000,
        stock: 18,
      ),
      StarterProduct(
        name: 'Denim Trousers',
        category: 'Trousers',
        unit: 'pcs',
        pricePaisa: 320000,
        costPaisa: 260000,
      ),
      StarterProduct(
        name: 'Wash & Wear Kurta',
        category: 'Kurta',
        unit: 'pcs',
        pricePaisa: 380000,
        costPaisa: 300000,
      ),
      StarterProduct(
        name: 'Casual Shoes',
        category: 'Shoes',
        unit: 'pcs',
        pricePaisa: 295000,
        costPaisa: 240000,
      ),
      StarterProduct(
        name: 'Cotton Fabric',
        category: 'Fabric',
        unit: 'meter',
        pricePaisa: 45000,
        costPaisa: 36000,
        stock: 90,
      ),
    ],
  ),
  BusinessTypePreset(
    key: 'hardware',
    en: 'Hardware & Building',
    ur: 'ہارڈ ویئر اور تعمیراتی سامان',
    icon: Icons.handyman_outlined,
    units: ['pcs', 'kg', 'bag', 'meter', 'box'],
    categories: {
      'Cement': Icons.foundation_outlined,
      'Paint': Icons.format_paint_outlined,
      'Tools': Icons.handyman_outlined,
      'Pipes': Icons.plumbing_outlined,
      'Electrical': Icons.electrical_services_outlined,
    },
    starters: [
      StarterProduct(
        name: 'Cement Bag 50 kg',
        category: 'Cement',
        unit: 'bag',
        pricePaisa: 135000,
        costPaisa: 128000,
        stock: 80,
      ),
      StarterProduct(
        name: 'Wall Paint 4 L',
        category: 'Paint',
        unit: 'pcs',
        pricePaisa: 320000,
        costPaisa: 285000,
      ),
      StarterProduct(
        name: 'PVC Pipe 1 inch',
        category: 'Pipes',
        unit: 'meter',
        pricePaisa: 18000,
        costPaisa: 14500,
        stock: 60,
      ),
      StarterProduct(
        name: 'Steel Hammer',
        category: 'Tools',
        unit: 'pcs',
        pricePaisa: 65000,
        costPaisa: 52000,
      ),
      StarterProduct(
        name: 'Wire Bundle 3/29',
        category: 'Electrical',
        unit: 'box',
        pricePaisa: 415000,
        costPaisa: 375000,
      ),
    ],
  ),
  BusinessTypePreset(
    key: 'wholesale',
    en: 'Wholesale & Distribution',
    ur: 'تھوک اور ڈسٹری بیوشن',
    icon: Icons.local_shipping_outlined,
    units: ['carton', 'box', 'pack', 'kg', 'dozen'],
    categories: {
      'Cartons': Icons.inventory_2_outlined,
      'Bulk Grain': Icons.grain,
      'Beverages': Icons.local_drink_outlined,
      'Personal Care': Icons.soap_outlined,
      'Household': Icons.home_outlined,
    },
    starters: [
      StarterProduct(
        name: 'Rice Carton 20 kg',
        category: 'Cartons',
        unit: 'carton',
        pricePaisa: 820000,
        costPaisa: 760000,
        stock: 40,
      ),
      StarterProduct(
        name: 'Wheat Flour Bag 10 kg',
        category: 'Bulk Grain',
        unit: 'kg',
        pricePaisa: 98000,
        costPaisa: 92000,
        stock: 50,
      ),
      StarterProduct(
        name: 'Soft Drink Carton',
        category: 'Beverages',
        unit: 'carton',
        pricePaisa: 145000,
        costPaisa: 132000,
      ),
      StarterProduct(
        name: 'Soap Dozen',
        category: 'Personal Care',
        unit: 'dozen',
        pricePaisa: 118000,
        costPaisa: 104000,
      ),
    ],
  ),
  BusinessTypePreset(
    key: 'custom',
    en: 'Custom Business',
    ur: 'اپنی مرضی کا کاروبار',
    icon: Icons.category_outlined,
    units: ['pcs', 'kg', 'box', 'pack', 'meter', 'liter'],
    categories: {
      'General': Icons.category_outlined,
      'Service': Icons.build_circle_outlined,
      'Retail': Icons.shopping_bag_outlined,
      'Repair': Icons.construction_outlined,
      'Other': Icons.inventory_2_outlined,
    },
    starters: [
      StarterProduct(
        name: 'Sample Item 1',
        category: 'General',
        unit: 'pcs',
        pricePaisa: 50000,
        costPaisa: 40000,
        stock: 12,
      ),
      StarterProduct(
        name: 'Sample Item 2',
        category: 'Retail',
        unit: 'pcs',
        pricePaisa: 75000,
        costPaisa: 60000,
        stock: 12,
      ),
      StarterProduct(
        name: 'Sample Service',
        category: 'Service',
        unit: 'pcs',
        pricePaisa: 100000,
        costPaisa: 0,
        stock: 0,
      ),
    ],
  ),
];

const defaultBusinessTypeKey = 'kiryana';

BusinessTypePreset businessTypeFor(String? key) {
  for (final preset in businessTypePresets) {
    if (preset.key == key) return preset;
  }
  return businessTypePresets.first;
}

/// Reads the saved business type from a profile's preferences JSON.
BusinessTypePreset businessTypeFromPreferences(String preferencesJson) {
  try {
    final decoded = jsonDecode(preferencesJson);
    if (decoded is Map<String, dynamic>) {
      final key = decoded['businessType'];
      if (key is String) return businessTypeFor(key);
    }
  } on FormatException {
    // Fall back to the default type below.
  }
  return businessTypeFor(defaultBusinessTypeKey);
}

/// Custom icon badge for a product category. Unknown categories fall back to
/// the type's default and then to a neutral inventory icon.
IconData categoryIconFor(BusinessTypePreset type, String? category) {
  final key = category?.trim();
  if (key != null && key.isNotEmpty) {
    for (final entry in type.categories.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
    }
  }
  return type.categories.values.isEmpty
      ? Icons.inventory_2_outlined
      : type.categories.values.first;
}
