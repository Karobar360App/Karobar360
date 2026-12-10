import 'package:flutter/material.dart';

enum AppDestination {
  dashboard(Icons.space_dashboard_outlined, Icons.space_dashboard),
  customers(Icons.people_outline, Icons.people),
  suppliers(Icons.local_shipping_outlined, Icons.local_shipping),
  sales(Icons.point_of_sale_outlined, Icons.point_of_sale),
  purchases(Icons.shopping_bag_outlined, Icons.shopping_bag),
  khata(Icons.menu_book_outlined, Icons.menu_book),
  stock(Icons.inventory_2_outlined, Icons.inventory_2),
  payments(Icons.payments_outlined, Icons.payments),
  reports(Icons.bar_chart_outlined, Icons.bar_chart),
  settings(Icons.settings_outlined, Icons.settings);

  const AppDestination(this.icon, this.selectedIcon);

  final IconData icon;
  final IconData selectedIcon;

  static List<AppDestination> get all => values;
  static const primary = [dashboard, sales, customers, stock, settings];
  static const secondary = [suppliers, purchases, khata, payments, reports];
}
