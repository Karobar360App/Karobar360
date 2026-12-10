import 'package:flutter/widgets.dart';

import '../../app/app_destination.dart';

class AppStrings {
  AppStrings(this.locale);

  final Locale locale;

  bool get isUrdu => locale.languageCode == 'ur';

  String get appName => 'Karobar360';

  String get languageNames => isUrdu ? 'اردو · انگریزی' : 'Urdu · English';

  String errorMessage(Object error) => isUrdu
      ? 'عمل مکمل نہیں ہو سکا۔ معلومات دیکھ کر دوبارہ کوشش کریں۔'
      : '$error';

  static AppStrings of(BuildContext context) =>
      AppStrings(Localizations.localeOf(context));

  String destinationTitle(AppDestination destination) {
    if (!isUrdu) {
      return switch (destination) {
        AppDestination.dashboard => 'Dashboard',
        AppDestination.customers => 'Customers',
        AppDestination.suppliers => 'Suppliers',
        AppDestination.sales => 'Sales',
        AppDestination.purchases => 'Purchases',
        AppDestination.khata => 'Ledger',
        AppDestination.stock => 'Products / Stock',
        AppDestination.payments => 'Payments',
        AppDestination.reports => 'Reports',
        AppDestination.settings => 'Settings',
      };
    }

    return switch (destination) {
      AppDestination.suppliers => 'سپلائر',
      AppDestination.dashboard => 'کاروباری خلاصہ',
      AppDestination.customers => 'گاہک',
      AppDestination.sales => 'فروخت',
      AppDestination.purchases => 'خریداری',
      AppDestination.khata => 'کھاتہ',
      AppDestination.stock => 'سامان / ذخیرہ',
      AppDestination.payments => 'ادائیگیاں',
      AppDestination.reports => 'رپورٹیں',
      AppDestination.settings => 'ترتیبات',
    };
  }
}
