import 'package:flutter/widgets.dart';

import '../../app/app_destination.dart';

class AppStrings {
  AppStrings(this.locale);

  final Locale locale;

  bool get isUrdu => locale.languageCode == 'ur';

  String get appName => 'Karobar360';

  String get languageNames => isUrdu ? 'اردو · انگریزی' : 'Urdu · English';

  String errorMessage(Object _) => isUrdu
      ? 'عمل مکمل نہیں ہو سکا۔ معلومات دیکھ کر دوبارہ کوشش کریں۔'
      : 'Something went wrong. Please check the information and try again.';

  static AppStrings of(BuildContext context) =>
      AppStrings(Localizations.localeOf(context));

  String destinationTitle(AppDestination destination) {
    if (!isUrdu) {
      return switch (destination) {
        AppDestination.dashboard => 'Dashboard',
        AppDestination.customers => 'Customers & Udhaar',
        AppDestination.suppliers => 'Suppliers',
        AppDestination.sales => 'Sales & Cash Counter',
        AppDestination.purchases => 'Purchases',
        AppDestination.khata => 'Cashbook & Ledger',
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
      AppDestination.khata => 'کھاتہ',
      AppDestination.stock => 'سامان و خریداری',
      AppDestination.payments => 'نقد کتاب و ادائیگیاں',
      AppDestination.reports => 'رپورٹیں',
      AppDestination.settings => 'ترتیبات',
    };
  }
}
