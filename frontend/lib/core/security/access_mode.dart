import 'package:flutter_riverpod/flutter_riverpod.dart';

/// `true` = Cashier Counter Mode. Owner Mode is `false`.
///
/// Cashier mode hides net profit, cost prices and owner-only screens. Every
/// discount, void and return is still written to the owner audit log.
final cashierModeProvider = NotifierProvider<CashierModeNotifier, bool>(
  CashierModeNotifier.new,
);

class CashierModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state == value) return;
    state = value;
  }

  void toggle() => state = !state;
}

/// `true` = Pro Mode (all 10 screens). `false` = Simple Mode (default),
/// which shows only the 6 core everyday screens.
final proModeProvider = NotifierProvider<ProModeNotifier, bool>(
  ProModeNotifier.new,
);

class ProModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state == value) return;
    state = value;
  }

  void toggle() => state = !state;
}
