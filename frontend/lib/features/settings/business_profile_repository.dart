import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

final businessProfileRepositoryProvider = Provider<BusinessProfileRepository>(
  (ref) => BusinessProfileRepository(ref.watch(localDatabaseProvider)),
);

final businessProfileProvider = StreamProvider<LocalBusinessProfileData?>(
  (ref) => ref.watch(businessProfileRepositoryProvider).watch(),
);

class BusinessProfileDraft {
  const BusinessProfileDraft({
    required this.name,
    required this.address,
    required this.currencyCode,
    required this.timezone,
    required this.language,
    required this.preferencesJson,
    required this.logoData,
    required this.stampData,
    required this.brandColorArgb,
  });

  final String name;
  final String? address;
  final String currencyCode;
  final String timezone;
  final String language;
  final String preferencesJson;
  final Uint8List? logoData;
  final Uint8List? stampData;
  final int? brandColorArgb;
}

class BusinessProfileRepository {
  BusinessProfileRepository(this._database);

  final LocalDatabase _database;

  Stream<LocalBusinessProfileData?> watch() => (_database.select(
    _database.localBusinessProfile,
  )..where((row) => row.id.equals('current'))).watchSingleOrNull();

  Future<void> save(BusinessProfileDraft draft) async {
    final name = draft.name.trim();
    final currency = draft.currencyCode.trim().toUpperCase();
    final timezone = draft.timezone.trim();
    if (name.isEmpty || name.length > 160) {
      throw const BusinessProfileValidationException(
        'Enter a business name (maximum 160 characters).',
      );
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw const BusinessProfileValidationException(
        'Currency must be a three-letter code, such as PKR.',
      );
    }
    if (timezone.isEmpty || timezone.length > 80) {
      throw const BusinessProfileValidationException(
        'Enter a valid time zone.',
      );
    }
    if (!{'en', 'ur', 'roman_ur'}.contains(draft.language)) {
      throw const BusinessProfileValidationException(
        'Choose English, Urdu or Roman Urdu.',
      );
    }
    Map<String, dynamic> preferences;
    try {
      final decoded = jsonDecode(draft.preferencesJson);
      if (decoded is! Map<String, dynamic> ||
          utf8.encode(draft.preferencesJson).length > 8192) {
        throw const FormatException();
      }
      preferences = decoded;
    } on FormatException {
      throw const BusinessProfileValidationException(
        'Preferences must be a JSON object no larger than 8 KB.',
      );
    }
    _validateImage(draft.logoData);
    _validateImage(draft.stampData);

    final existing = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals('current'))).getSingleOrNull();
    final now = DateTime.now().toUtc();
    await _database
        .into(_database.localBusinessProfile)
        .insertOnConflictUpdate(
          LocalBusinessProfileCompanion.insert(
            id: 'current',
            businessId: existing?.businessId ?? 'local-unregistered-business',
            name: Value(name),
            address: Value(_trimOrNull(draft.address)),
            logoData: Value(draft.logoData),
            stampData: Value(draft.stampData),
            brandColorArgb: Value(draft.brandColorArgb),
            currencyCode: Value(currency),
            timezone: Value(timezone),
            language: Value(draft.language),
            preferencesJson: Value(jsonEncode(preferences)),
            onboardingComplete: const Value(true),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
          ),
        );
  }

  static void _validateImage(Uint8List? image) {
    if (image == null) return;
    if (image.length > 1000000) {
      throw const BusinessProfileValidationException(
        'Logo and stamp images must be 1 MB or smaller.',
      );
    }
    final png =
        image.length >= 24 &&
        image[0] == 0x89 &&
        image[1] == 0x50 &&
        image[2] == 0x4e &&
        image[3] == 0x47 &&
        image[4] == 0x0d &&
        image[5] == 0x0a &&
        image[6] == 0x1a &&
        image[7] == 0x0a &&
        image[12] == 0x49 &&
        image[13] == 0x48 &&
        image[14] == 0x44 &&
        image[15] == 0x52;
    final jpeg =
        image.length >= 4 &&
        image[0] == 0xff &&
        image[1] == 0xd8 &&
        image[2] == 0xff &&
        image[image.length - 2] == 0xff &&
        image.last == 0xd9;
    if (!png && !jpeg) {
      throw const BusinessProfileValidationException(
        'Choose a valid PNG or JPEG image.',
      );
    }
  }

  static String? _trimOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

class BusinessProfileValidationException implements Exception {
  const BusinessProfileValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}
