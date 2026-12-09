import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/localization/app_strings.dart';
import '../features/customers/customers_page.dart';
import '../features/suppliers/suppliers_page.dart';
import '../features/purchases/purchases_page.dart';
import '../features/sales/sales_page.dart';
import '../features/payments/financial_page.dart';
import '../features/settings/business_profile_page.dart';
import '../shared/widgets/empty_state.dart';
import 'app_destination.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    required this.locale,
    required this.onToggleLanguage,
    required this.title,
    super.key,
  });

  final Locale locale;
  final VoidCallback onToggleLanguage;
  final String title;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  bool get _isUrdu => widget.locale.languageCode == 'ur';

  void _selectDestination(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    final destinations = AppDestination.all;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 760;
        final extendRail = constraints.maxWidth >= 1120;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              _selectedIndex == 0
                  ? widget.title
                  : strings.destinationTitle(destinations[_selectedIndex]),
            ),
            actions: [
              TextButton(
                onPressed: widget.onToggleLanguage,
                child: Text(_isUrdu ? 'English' : 'اردو'),
              ),
              const SizedBox(width: 12),
            ],
          ),
          drawer: useRail
              ? null
              : _MobileDrawer(
                  selectedIndex: _selectedIndex,
                  onSelect: _selectDestination,
                ),
          body: Row(
            children: [
              if (useRail) ...[
                NavigationRail(
                  extended: extendRail,
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _selectDestination,
                  labelType: extendRail
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.selected,
                  destinations: [
                    for (final destination in destinations)
                      NavigationRailDestination(
                        icon: Icon(destination.icon),
                        selectedIcon: Icon(destination.selectedIcon),
                        label: Text(strings.destinationTitle(destination)),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: _selectedIndex == 0
                    ? _DashboardPage(isUrdu: _isUrdu)
                    : switch (destinations[_selectedIndex]) {
                        AppDestination.stock => StockAndProductsPage(
                          isUrdu: _isUrdu,
                        ),
                        AppDestination.purchases => PurchasesPage(
                          isUrdu: _isUrdu,
                        ),
                        AppDestination.sales => SalesPage(isUrdu: _isUrdu),
                        AppDestination.customers => CustomersPage(
                          isUrdu: _isUrdu,
                        ),
                        AppDestination.suppliers => SuppliersPage(
                          isUrdu: _isUrdu,
                        ),
                        AppDestination.payments => FinancialPage(
                          isUrdu: _isUrdu,
                          initialTab: 0,
                        ),
                        AppDestination.khata => FinancialPage(
                          isUrdu: _isUrdu,
                          initialTab: 1,
                        ),
                        AppDestination.settings => BusinessProfilePage(
                          isUrdu: _isUrdu,
                        ),
                        _ => _ModulePlaceholder(
                          destination: destinations[_selectedIndex],
                          isUrdu: _isUrdu,
                        ),
                      },
              ),
            ],
          ),
        );
      },
    );
  }

}

class _MobileDrawer extends StatelessWidget {
  const _MobileDrawer({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final destinations = AppDestination.all;

    return NavigationDrawer(
      selectedIndex: selectedIndex,
      onDestinationSelected: (index) {
        onSelect(index);
        Navigator.of(context).pop();
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 20, 16),
          child: Text(
            strings.appName,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        for (final destination in destinations)
          NavigationDrawerDestination(
            icon: Icon(destination.icon),
            selectedIcon: Icon(destination.selectedIcon),
            label: Text(strings.destinationTitle(destination)),
          ),
      ],
    );
  }
}

class _DashboardPage extends StatelessWidget {
  const _DashboardPage({required this.isUrdu});

  final bool isUrdu;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isUrdu
                          ? 'روزمرہ کاروبار، آسان انداز میں'
                          : 'A clearer view of your business day',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isUrdu
                          ? 'آپ کے کاروبار کی بنیاد تیار کی جا رہی ہے۔'
                          : 'Your workspace is ready. Business features will be added in planned phases.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Colors.white.withValues(alpha: 0.88),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isUrdu ? 'مرحلہ 01 · بنیاد' : 'PHASE 01 · FOUNDATION',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Text(
                isUrdu ? 'کاروباری خلاصہ' : 'Business overview',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              EmptyState(
                icon: Icons.storefront_outlined,
                title: isUrdu
                    ? 'ابھی کوئی کاروباری ریکارڈ موجود نہیں'
                    : 'No business records yet',
                message: isUrdu
                    ? 'یہاں صرف اصل، محفوظ شدہ معلومات دکھائی جائیں گی۔ ابھی کوئی فرضی لین دین یا اعداد و شمار شامل نہیں کیے گئے۔'
                    : 'Only real, saved business information will appear here. No sample transactions or figures have been added.',
              ),
              const SizedBox(height: 20),
              _BusinessDefaultsCard(isUrdu: isUrdu, strings: strings),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusinessDefaultsCard extends StatelessWidget {
  const _BusinessDefaultsCard({required this.isUrdu, required this.strings});

  final bool isUrdu;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          spacing: 32,
          runSpacing: 16,
          children: [
            _DefaultValue(
              label: isUrdu ? 'کرنسی' : 'Currency',
              value: AppConfig.currencyCode,
            ),
            _DefaultValue(
              label: isUrdu ? 'ٹائم زون' : 'Time zone',
              value: AppConfig.timeZone,
            ),
            _DefaultValue(
              label: isUrdu ? 'زبانیں' : 'Languages',
              value: strings.languageNames,
            ),
          ],
        ),
      ),
    );
  }
}

class _DefaultValue extends StatelessWidget {
  const _DefaultValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 5),
          Text(value, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class _ModulePlaceholder extends StatelessWidget {
  const _ModulePlaceholder({required this.destination, required this.isUrdu});

  final AppDestination destination;
  final bool isUrdu;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final title = strings.destinationTitle(destination);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: EmptyState(
            icon: destination.icon,
            title: isUrdu
                ? 'یہ حصہ ابھی تیار نہیں'
                : '$title is not available yet',
            message: isUrdu
                ? 'اس مرحلے میں صرف ایپ کی بنیاد اور نیویگیشن شامل ہیں۔ کاروباری خصوصیات منظور شدہ مراحل میں بنائی جائیں گی۔'
                : 'This foundation phase includes the app shell and navigation only. Business features will be built in their approved phases.',
          ),
        ),
      ),
    );
  }
}
