import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/localization/app_strings.dart';
import '../core/localization/locale_provider.dart';
import '../core/theme/app_theme.dart';
import '../features/settings/business_profile_repository.dart';
import '../shared/widgets/business_identity_widgets.dart';
import 'business_startup_gate.dart';
import 'app_shell.dart';

class SaeedTradersApp extends ConsumerWidget {
  const SaeedTradersApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final strings = AppStrings(locale);
    final activeProfile = ref.watch(activeBusinessProfileProvider).value;
    final brandColor = activeProfile == null
        ? AppTheme.light.colorScheme.primary
        : businessBrandColor(activeProfile);

    return MaterialApp(
      title: strings.appName,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ur')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light.copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: brandColor,
          brightness: Brightness.light,
          surface: AppTheme.light.scaffoldBackgroundColor,
        ),
      ),
      home: BusinessStartupGate(
        isUrdu: locale.languageCode == 'ur',
        onToggleLanguage: () => ref.read(localeProvider.notifier).toggle(),
        workspaceBuilder: (profile) => AppShell(
          locale: locale,
          onToggleLanguage: () => ref.read(localeProvider.notifier).toggle(),
          businessProfile: profile,
        ),
      ),
    );
  }
}
