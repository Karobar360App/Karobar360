import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/localization/app_strings.dart';
import '../core/localization/locale_provider.dart';
import '../core/theme/app_theme.dart';
import 'app_shell.dart';

class SaeedTradersApp extends ConsumerWidget {
  const SaeedTradersApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final strings = AppStrings(locale);

    return MaterialApp(
      title: 'Saeed Traders',
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ur')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      home: AppShell(
        locale: locale,
        onToggleLanguage: () => ref.read(localeProvider.notifier).toggle(),
        title: strings.appName,
      ),
    );
  }
}
