import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One-shot request to add a product to the live POS cart, used by the
/// Ctrl+K command spotlight. The POS reads it once and clears it.
final posQuickAddProvider = NotifierProvider<PosQuickAdd, String?>(
  PosQuickAdd.new,
);

class PosQuickAdd extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String productId) => state = productId;

  void clear() => state = null;
}
