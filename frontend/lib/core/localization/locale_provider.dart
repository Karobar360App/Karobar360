import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final localeProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);

class LocaleController extends Notifier<Locale> {
  @override
  Locale build() => const Locale('en');

  /// Cycles English -> Urdu -> Hindi -> English. Urdu and Hindi stay
  /// strictly separate: no mixed-language strings are produced.
  void toggle() {
    state = switch (state.languageCode) {
      'en' => const Locale('ur'),
      'ur' => const Locale('hi'),
      _ => const Locale('en'),
    };
  }

  void setLanguage(String code) {
    state = Locale(code == 'ur' || code == 'hi' ? code : 'en');
  }
}
