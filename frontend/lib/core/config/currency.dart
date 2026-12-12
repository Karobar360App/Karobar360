/// Universal shop currencies. The active currency comes from the saved
/// business profile selection, never from a single hardcoded country.
class ShopCurrency {
  const ShopCurrency(this.code, this.symbol);

  /// Three-letter code stored on the profile, e.g. `PKR`.
  final String code;

  /// Short symbol shown before amounts in English mode, e.g. `Rs`, `₹`.
  final String symbol;

  /// Selector label, e.g. `PKR (Rs)`.
  String get label => '$code ($symbol)';
}

const shopCurrencies = <ShopCurrency>[
  ShopCurrency('PKR', 'Rs'),
  ShopCurrency('INR', '₹'),
  ShopCurrency('BDT', '৳'),
  ShopCurrency('AED', 'AED'),
  ShopCurrency('SAR', 'SAR'),
  ShopCurrency('USD', r'$'),
  ShopCurrency('GBP', '£'),
  ShopCurrency('EUR', '€'),
];

ShopCurrency shopCurrencyForCode(String? code) {
  final upper = (code ?? '').trim().toUpperCase();
  for (final currency in shopCurrencies) {
    if (currency.code == upper) return currency;
  }
  return shopCurrencies.first;
}

bool isSupportedCurrencyCode(String? code) {
  final upper = (code ?? '').trim().toUpperCase();
  return shopCurrencies.any((currency) => currency.code == upper);
}

/// Money prefix for a language: pure Urdu words in Urdu mode, pure Hindi
/// words in Hindi mode, and the currency symbol in English mode.
String currencyPrefix(String? code, String language) {
  final currency = shopCurrencyForCode(code);
  if (language == 'ur') {
    return switch (currency.code) {
      'PKR' || 'INR' => 'روپے',
      'BDT' => 'ٹکا',
      'AED' || 'SAR' => 'درہم',
      'USD' => 'ڈالر',
      'GBP' => 'پاؤنڈ',
      'EUR' => 'یورو',
      _ => currency.symbol,
    };
  }
  if (language == 'hi') {
    return switch (currency.code) {
      'PKR' || 'INR' => 'रुपये',
      'BDT' => 'टका',
      'AED' => 'दिरहम',
      'SAR' => 'रियाल',
      'USD' => 'डॉलर',
      'GBP' => 'पाउंड',
      'EUR' => 'यूरो',
      _ => currency.symbol,
    };
  }
  return currency.symbol;
}

/// Short symbol only (Rs, ₹, ৳, AED, SAR, $, £, €) for labels and chips.
String currencySymbol(String? code) => shopCurrencyForCode(code).symbol;

/// Formats minor units (paisa) as grouped text with up to two decimals,
/// matching the app's existing scaled-amount display.
String formatMoneyValue(int paisa) {
  final negative = paisa < 0;
  final absolute = paisa.abs();
  final whole = absolute ~/ 100;
  final fraction = (absolute % 100).toString().padLeft(2, '0');
  final grouped = whole.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
  final trimmedFraction = fraction.replaceFirst(RegExp(r'0+$'), '');
  final sign = negative ? '-' : '';
  return trimmedFraction.isEmpty
      ? '$sign$grouped'
      : '$sign$grouped.$trimmedFraction';
}

/// Full money label, e.g. `Rs 1,250.50`, `روپے 1,250.50`, `₹ 500`.
String formatShopMoney(int paisa, String? code, String language) =>
    '${currencyPrefix(code, language)} ${formatMoneyValue(paisa)}';
