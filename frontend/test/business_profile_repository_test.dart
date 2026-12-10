import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/business/custom_business_config.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/settings/business_profile_repository.dart';

void main() {
  test(
    'profile branding and preferences persist after closing the file database',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'karobar-profile-',
      );
      final file = File(
        '${directory.path}${Platform.pathSeparator}profile.sqlite',
      );
      final database = LocalDatabase(NativeDatabase(file));
      final repository = BusinessProfileRepository(database);
      final png = Uint8List.fromList([
        0x89,
        0x50,
        0x4e,
        0x47,
        0x0d,
        0x0a,
        0x1a,
        0x0a,
        0,
        0,
        0,
        13,
        0x49,
        0x48,
        0x44,
        0x52,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        1,
      ]);
      await repository.save(
        BusinessProfileDraft(
          name: 'Example Wholesale',
          address: 'Bolton Market, Karachi',
          currencyCode: 'PKR',
          timezone: 'Asia/Karachi',
          language: 'ur',
          preferencesJson: '{"invoice_prefix":"ST"}',
          logoData: png,
          stampData: png,
          brandColorArgb: 0xff14532d,
        ),
      );
      await database.close();

      final reopened = LocalDatabase(NativeDatabase(file));
      try {
        final profile = await reopened
            .select(reopened.localBusinessProfile)
            .getSingle();
        expect(profile.name, 'Example Wholesale');
        expect(profile.currencyCode, 'PKR');
        expect(profile.logoData, png);
        expect(profile.stampData, png);
        expect(profile.brandColorArgb, 0xff14532d);
        expect(jsonDecode(profile.preferencesJson)['invoice_prefix'], 'ST');
      } finally {
        await reopened.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'invalid currency, empty name, preferences and image bytes are rejected',
    () async {
      final database = LocalDatabase(NativeDatabase.memory());
      final repository = BusinessProfileRepository(database);
      BusinessProfileDraft draft({
        String name = 'Valid Business',
        String currency = 'PKR',
        String preferences = '{}',
        Uint8List? logo,
      }) => BusinessProfileDraft(
        name: name,
        address: null,
        currencyCode: currency,
        timezone: 'Asia/Karachi',
        language: 'en',
        preferencesJson: preferences,
        logoData: logo,
        stampData: null,
        brandColorArgb: null,
      );

      await expectLater(
        repository.save(draft(name: '  ')),
        throwsA(isA<BusinessProfileValidationException>()),
      );
      await expectLater(
        repository.save(draft(currency: 'Rupees')),
        throwsA(isA<BusinessProfileValidationException>()),
      );
      await expectLater(
        repository.save(draft(preferences: '[]')),
        throwsA(isA<BusinessProfileValidationException>()),
      );
      await expectLater(
        repository.save(draft(logo: Uint8List.fromList([1, 2, 3]))),
        throwsA(isA<BusinessProfileValidationException>()),
      );
      await database.close();
    },
  );

  test('local profiles can be added, activated, and PIN-verified', () async {
    final database = LocalDatabase(NativeDatabase.memory());
    final repository = BusinessProfileRepository(database);
    final firstId = await repository.save(
      BusinessProfileDraft(
        name: 'First Shop',
        address: null,
        currencyCode: 'PKR',
        timezone: 'Asia/Karachi',
        language: 'en',
        preferencesJson: '{}',
        logoData: null,
        stampData: null,
        brandColorArgb: null,
        pin: '1234',
      ),
    );
    final secondId = await repository.save(
      BusinessProfileDraft(
        name: 'Second Shop',
        city: 'Lahore',
        address: null,
        currencyCode: 'PKR',
        timezone: 'Asia/Karachi',
        language: 'en',
        preferencesJson: '{}',
        logoData: null,
        stampData: null,
        brandColorArgb: null,
      ),
    );

    final profiles = await repository.watchProfiles().first;
    expect(
      profiles.map((profile) => profile.id),
      containsAll([firstId, secondId]),
    );
    final firstProfile = profiles.firstWhere(
      (profile) => profile.id == firstId,
    );
    expect(await repository.verifyPin(firstProfile, '1234'), isTrue);
    expect(await repository.verifyPin(firstProfile, '9999'), isFalse);
    expect((await repository.activeProfile())?.id, secondId);

    await repository.activate(firstId);
    expect((await repository.activeProfile())?.id, firstId);
    await database.close();
  });

  test(
    'dashboard banner preference saves without replacing other preferences',
    () async {
      final database = LocalDatabase(NativeDatabase.memory());
      final repository = BusinessProfileRepository(database);
      final profileId = await repository.save(
        BusinessProfileDraft(
          name: 'Preference Shop',
          address: null,
          currencyCode: 'PKR',
          timezone: 'Asia/Karachi',
          language: 'en',
          preferencesJson: jsonEncode({
            'invoice_prefix': 'SHOP',
            'customBusinessConfig': const CustomBusinessConfig().toJson(),
          }),
          logoData: null,
          stampData: null,
          brandColorArgb: null,
        ),
      );

      await repository.saveCustomBusinessConfig(
        profileId,
        const CustomBusinessConfig(showIslamicContent: false),
      );
      final profile = await (database.select(
        database.localBusinessProfile,
      )..where((row) => row.id.equals(profileId))).getSingle();
      final preferences = jsonDecode(profile.preferencesJson) as Map;

      expect(preferences['invoice_prefix'], 'SHOP');
      expect(
        CustomBusinessConfig.fromPreferences(
          profile.preferencesJson,
        ).showIslamicContent,
        isFalse,
      );
      await database.close();
    },
  );
}
