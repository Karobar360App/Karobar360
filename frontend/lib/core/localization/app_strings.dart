import 'package:flutter/widgets.dart';

import '../../app/app_destination.dart';

class AppStrings {
  AppStrings(this.locale);

  final Locale locale;

  bool get isUrdu => locale.languageCode == 'ur';

  String get appName => 'Saeed Traders';

  String get languageNames => isUrdu ? 'اردو · English' : 'Urdu · English';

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
        AppDestination.khata => 'Khata',
        AppDestination.stock => 'Products / Stock',
        AppDestination.payments => 'Payments',
        AppDestination.reports => 'Reports',
        AppDestination.settings => 'Settings',
      };
    }

    return switch (destination) {
      AppDestination.suppliers =>
        '\u{0633}\u{067e}\u{0644}\u{0627}\u{0626}\u{0631}\u{0632}',
      AppDestination.dashboard => 'ڈیش بورڈ',
      AppDestination.customers => 'گاہک',
      AppDestination.sales => 'فروخت',
      AppDestination.purchases => 'خریداری',
      AppDestination.khata => 'کھاتہ',
      AppDestination.stock => 'سامان / اسٹاک',
      AppDestination.payments => 'ادائیگیاں',
      AppDestination.reports => 'رپورٹس',
      AppDestination.settings => 'ترتیبات',
    };
  }
}
