import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/search/phonetic.dart';

void main() {
  test('roman-urdu spellings fold to the same key', () {
    expect(phoneticKey('chini'), phoneticKey('cheeni'));
    expect(phoneticKey('ata'), phoneticKey('atta'));
    expect(phoneticKey('Chini'), phoneticKey('CHEENI'));
  });

  test('phonetic search matches partial and misspelled words', () {
    expect(phoneticMatches('Sugar Chini', 'cheeni'), isTrue);
    expect(phoneticMatches('Flour Atta 10kg', 'ata'), isTrue);
    expect(phoneticMatches('Sugar Chini', 'ch'), isTrue);
    expect(phoneticMatches('Sugar Chini', 'chinii'), isTrue);
  });

  test('phonetic search keeps SKU and barcode matching exact enough', () {
    expect(phoneticMatchesAny(['SKU-1042', 'Sugar'], '1042'), isTrue);
    expect(phoneticMatchesAny(['SKU-1042', 'Sugar'], 'rice'), isFalse);
  });
}
