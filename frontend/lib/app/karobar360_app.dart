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

class Karobar360App extends ConsumerWidget {
  const Karobar360App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final strings = AppStrings(locale);
    final activeProfile = ref.watch(activeBusinessProfileProvider).value;
    final brandColor = activeProfile == null
        ? AppTheme.emerald
        : businessBrandColor(activeProfile);

    return MaterialApp(
      title: strings.appName,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ur'), Locale('hi')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.dark.copyWith(
        colorScheme: AppTheme.scheme.copyWith(
          primary: brandColor,
          surface: AppTheme.slate,
          surfaceContainerHighest: AppTheme.slateSunken,
        ),
      ),
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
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
