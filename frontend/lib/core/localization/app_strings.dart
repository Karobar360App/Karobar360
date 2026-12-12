import 'package:flutter/widgets.dart';

import '../../app/app_destination.dart';

class AppStrings {
  AppStrings(this.locale);

  final Locale locale;

  bool get isUrdu => locale.languageCode == 'ur';

  bool get isHindi => locale.languageCode == 'hi';

  /// Active app language code: `en`, `ur`, or `hi`.
  String get languageCode =>
      isUrdu ? 'ur' : isHindi ? 'hi' : 'en';

  /// Picks the right string for the active language. Urdu and Hindi
  /// strings stay pure; English mode never shows region-locked slang.
  String t(String en, String ur, [String? hi]) =>
      isUrdu ? ur : isHindi ? (hi ?? en) : en;

  String get appName => 'Karobar360';

  String get languageNames => switch (languageCode) {
    'ur' => 'اردو · انگریزی · हिन्दी',
    'hi' => 'हिन्दी · English · اردو',
    _ => 'Urdu · English · हिन्दी',
  };

  String errorMessage(Object _) => isUrdu
      ? 'عمل مکمل نہیں ہو سکا۔ معلومات دیکھ کر دوبارہ کوشش کریں۔'
      : 'Something went wrong. Please check the information and try again.';

  static AppStrings of(BuildContext context) =>
      AppStrings(Localizations.localeOf(context));

  String destinationTitle(AppDestination destination) {
    if (isHindi) {
      return switch (destination) {
        AppDestination.dashboard => 'डैशबोर्ड',
        AppDestination.customers => 'ग्राहक और खाता',
        AppDestination.suppliers => 'आपूर्तिकर्ता',
        AppDestination.sales => 'बिक्री और नकद काउंटर',
        AppDestination.purchases => 'खरीद',
        AppDestination.stock => 'स्टॉक और खरीद',
        AppDestination.payments => 'नकद खाता और भुगतान',
        AppDestination.reports => 'रिपोर्ट',
        AppDestination.settings => 'सेटिंग्स',
      };
    }
    if (!isUrdu) {
      return switch (destination) {
        AppDestination.dashboard => 'Dashboard',
        AppDestination.customers => 'Customers & Udhaar',
        AppDestination.suppliers => 'Suppliers',
        AppDestination.sales => 'Sales & Cash Counter',
        AppDestination.purchases => 'Purchases',
        AppDestination.stock => 'Stock & Purchases',
        AppDestination.payments => 'Cashbook & Payments',
        AppDestination.reports => 'Reports',
        AppDestination.settings => 'Settings',
      };
    }

    return switch (destination) {
      AppDestination.suppliers => 'سپلائر',
      AppDestination.dashboard => 'ہوم',
      AppDestination.customers => 'گاہک و کھاتہ',
      AppDestination.sales => 'فروخت و نقد کاؤنٹر',
      AppDestination.purchases => 'خریداری',
      AppDestination.stock => 'سامان و خریداری',
      AppDestination.payments => 'نقد کتاب و ادائیگیاں',
      AppDestination.reports => 'رپورٹیں',
      AppDestination.settings => 'ترتیبات',
    };
  }
}
