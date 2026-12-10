import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/features/account_codes.dart';

void main() {
  test(
    'account codes are stable, unique, and based on sorted database IDs',
    () {
      final codes = accountCodesById([
        'customer-z',
        'customer-a',
        'customer-m',
      ], prefix: 'C');

      expect(codes, {
        'customer-a': 'C-1001',
        'customer-m': 'C-1002',
        'customer-z': 'C-1003',
      });
      expect(codes.values.toSet(), hasLength(3));
      expect(accountCodeForId(codes.keys, 'customer-z', prefix: 'C'), 'C-1003');
    },
  );

  test('account code lookup rejects IDs absent from the database results', () {
    expect(
      () => accountCodeForId(['customer-a'], 'missing', prefix: 'C'),
      throwsStateError,
    );
  });
}
