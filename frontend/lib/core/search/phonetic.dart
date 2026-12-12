/// Roman-Urdu friendly search helpers.
///
/// Shopkeepers type `chini`, `cheeni`, `ata` or `atta` and expect the same
/// product. The helpers below fold those spellings into one key and add a
/// small edit-distance fallback for typos.
library;

const Map<String, String> _digraphs = {
  'ch': 'c',
  'kh': 'k',
  'gh': 'g',
  'ph': 'f',
  'th': 't',
  'dh': 'd',
  'sh': 's',
  'zh': 'z',
  'aa': 'a',
  'ee': 'i',
  'ii': 'i',
  'oo': 'u',
  'uu': 'u',
  'ai': 'e',
  'au': 'o',
  'y': 'i',
  'w': 'v',
  'z': 'j',
  'q': 'k',
};

/// Folds a name into a compact phonetic key.
///
/// `cheeni`, `chini` and `CHINI` all become `cini`; `atta` and `ata` become
/// `ata`. Non-letters and vowels that carry no sound in Roman-Urdu are
/// removed so partial words still line up.
String phoneticKey(String input) {
  var value = input.toLowerCase().trim();
  if (value.isEmpty) return '';
  // Normalise digits and symbols (SKUs keep their digits).
  value = value.replaceAll(RegExp(r'[^a-z0-9]'), '');
  for (final entry in _digraphs.entries) {
    value = value.replaceAll(entry.key, entry.value);
  }
  // Collapse repeated letters: "atta" -> "ata", "pakk" -> "pak".
  value = value.replaceAllMapped(RegExp(r'(.)\1+'), (match) => match.group(1)!);
  // Drop silent vowels at the end only, so "chini" -> "cin" and "chai" -> "ce".
  value = value.replaceAll(RegExp(r'[aeiou]+$'), '');
  return value;
}

/// True when [text] matches [query] by exact text, phonetic key, or a word
/// start. Cheap enough to run on every keystroke for a few thousand items.
bool phoneticMatches(String text, String query) {
  final rawText = text.toLowerCase();
  final rawQuery = query.toLowerCase().trim();
  if (rawQuery.isEmpty) return true;
  if (rawText.contains(rawQuery)) return true;
  final textKey = phoneticKey(text);
  final queryKey = phoneticKey(rawQuery);
  if (queryKey.isEmpty) return false;
  if (textKey.contains(queryKey)) return true;
  // Also try each word so "general store" matches "Naeem General Store".
  for (final word in rawText.split(RegExp(r'\s+'))) {
    if (phoneticKey(word).contains(queryKey)) return true;
  }
  // Allow one typo on short queries ("chinii" -> "chini").
  if (queryKey.length >= 3) {
    for (final word in rawText.split(RegExp(r'\s+'))) {
      if (_withinOneEdit(phoneticKey(word), queryKey)) return true;
    }
  }
  return false;
}

/// True when any of [values] matches the query.
bool phoneticMatchesAny(Iterable<String> values, String query) {
  if (query.trim().isEmpty) return true;
  return values.any((value) => phoneticMatches(value, query));
}

bool _withinOneEdit(String a, String b) {
  if (a == b) return true;
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0;
  var j = 0;
  var edits = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    edits++;
    if (edits > 1) return false;
    if (a.length > b.length) {
      i++;
    } else if (b.length > a.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  if (i < a.length || j < b.length) edits++;
  return edits <= 1;
}
