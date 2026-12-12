import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/custom_business_config.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';

final businessProfileRepositoryProvider = Provider<BusinessProfileRepository>(
  (ref) =>
      BusinessProfileRepository(ref.watch(profileRegistryDatabaseProvider)),
);

final businessProfilesProvider = StreamProvider<List<LocalBusinessProfileData>>(
  (ref) {
    ref.keepAlive();
    return ref.watch(businessProfileRepositoryProvider).watchProfiles();
  },
);

final activeBusinessProfileProvider = StreamProvider<LocalBusinessProfileData?>(
  (ref) {
    ref.keepAlive();
    return ref.watch(businessProfileRepositoryProvider).watchActive();
  },
);

final businessProfileProvider = activeBusinessProfileProvider;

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
    this.nameUrdu,
    this.ownerName,
    this.phone,
    this.city,
    this.tagline,
    this.brandTheme = 'emerald',
    this.pin,
    this.clearPin = false,
    this.biometricEnabled,
  });

  final String name;
  final String? nameUrdu;
  final String? ownerName;
  final String? phone;
  final String? city;
  final String? address;
  final String? tagline;
  final String currencyCode;
  final String timezone;
  final String language;
  final String preferencesJson;
  final Uint8List? logoData;
  final Uint8List? stampData;
  final int? brandColorArgb;
  final String brandTheme;
  final String? pin;
  final bool clearPin;

  /// When provided, opts the workspace in or out of device biometric unlock
  /// (fingerprint / face). A PIN/password must exist for biometric to work.
  final bool? biometricEnabled;
}

class BusinessProfileRepository {
  BusinessProfileRepository(this._database);

  final LocalDatabase _database;

  Stream<List<LocalBusinessProfileData>> watchProfiles() =>
      (_database.select(_database.localBusinessProfile)
            ..where((row) => row.onboardingComplete.equals(true))
            ..orderBy([(row) => OrderingTerm.asc(row.createdAt)]))
          .watch();

  Stream<LocalBusinessProfileData?> watchActive() =>
      watchProfiles().map((profiles) {
        for (final profile in profiles) {
          if (_preferences(profile)['active'] == true) return profile;
        }
        return profiles.isEmpty ? null : profiles.first;
      });

  Future<LocalBusinessProfileData?> activeProfile() async {
    final profiles = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.onboardingComplete.equals(true))).get();
    for (final profile in profiles) {
      if (_preferences(profile)['active'] == true) return profile;
    }
    return profiles.isEmpty ? null : profiles.first;
  }

  Future<void> saveCustomBusinessConfig(
    String profileId,
    CustomBusinessConfig config,
  ) async {
    final profile = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).getSingleOrNull();
    if (profile == null || !profile.onboardingComplete) {
      throw const BusinessProfileValidationException(
        'The selected local business profile is unavailable.',
      );
    }
    final preferences = _preferences(profile)
      ..['customBusinessConfig'] = config.toJson(businessTitle: profile.name);
    await (_database.update(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).write(
      LocalBusinessProfileCompanion(
        preferencesJson: Value(jsonEncode(preferences)),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<String> save(
    BusinessProfileDraft draft, {
    String? profileId,
    bool activate = true,
  }) async {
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
    if (!{'en', 'ur', 'hi'}.contains(draft.language)) {
      throw const BusinessProfileValidationException(
        'Choose English, Urdu or Hindi.',
      );
    }
    if (draft.pin != null &&
        draft.pin!.isNotEmpty &&
        !RegExp(r'^\d{4}$').hasMatch(draft.pin!)) {
      throw const BusinessProfileValidationException(
        'Security PIN must contain exactly four digits.',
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

    final current = profileId == null
        ? await (_database.select(
            _database.localBusinessProfile,
          )..where((row) => row.id.equals('current'))).getSingleOrNull()
        : await (_database.select(
            _database.localBusinessProfile,
          )..where((row) => row.id.equals(profileId))).getSingleOrNull();
    final id =
        profileId ??
        (current?.onboardingComplete == true ? _newProfileId() : 'current');
    final existing = current?.id == id
        ? current
        : await (_database.select(
            _database.localBusinessProfile,
          )..where((row) => row.id.equals(id))).getSingleOrNull();
    final active =
        activate || existing == null && await activeProfile() == null;
    final now = DateTime.now().toUtc();
    preferences.addAll({
      'nameUrdu': _trimOrNull(draft.nameUrdu),
      'ownerName': _trimOrNull(draft.ownerName),
      'phone': _trimOrNull(draft.phone),
      'city': _trimOrNull(draft.city),
      'tagline': _trimOrNull(draft.tagline),
      'brandTheme': draft.brandTheme,
      'active': active,
    });
    if (draft.biometricEnabled != null) {
      preferences['biometricEnabled'] = draft.biometricEnabled;
    }
    if (draft.pin != null && draft.pin!.isNotEmpty) {
      final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
      preferences['pinSalt'] = base64Encode(salt);
      preferences['pinIterations'] = pinIterations;
      preferences['pinHash'] = base64Encode(await _derivePin(draft.pin!, salt));
      preferences.putIfAbsent(
        _deviceSigningSecretKey,
        () => base64UrlEncode(
          List<int>.generate(32, (_) => Random.secure().nextInt(256)),
        ),
      );
    } else if (draft.clearPin) {
      preferences.remove('pinSalt');
      preferences.remove('pinHash');
    } else if (existing != null) {
      final oldPreferences = _preferences(existing);
      if (oldPreferences['pinSalt'] != null) {
        preferences['pinSalt'] = oldPreferences['pinSalt'];
        preferences['pinHash'] = oldPreferences['pinHash'];
        if (oldPreferences['pinIterations'] != null) {
          preferences['pinIterations'] = oldPreferences['pinIterations'];
        }
      }
    }
    // A brand new shop opens unlocked. The owner can still tap Lock later.
    if (existing == null) preferences[_manualLockedKey] = false;

    // Flattened on purpose: deactivation runs before the single insert
    // transaction. Nested transaction() calls deadlock on Wasm/IndexedDB.
    if (active) await _deactivateAll();
    await _database.transaction(() async {
      await _database
          .into(_database.localBusinessProfile)
          .insertOnConflictUpdate(
            LocalBusinessProfileCompanion.insert(
              id: id,
              businessId: existing?.businessId ?? 'local-business-$id',
              name: Value(name),
              address: Value(_trimOrNull(draft.address)),
              logoData: Value(draft.logoData),
              stampData: Value(draft.stampData),
              brandColorArgb: Value(
                draft.brandColorArgb ?? _themeColor(draft.brandTheme),
              ),
              currencyCode: Value(currency),
              timezone: Value(timezone),
              language: Value(draft.language),
              preferencesJson: Value(jsonEncode(preferences)),
              onboardingComplete: const Value(true),
              createdAt: existing?.createdAt ?? now,
              updatedAt: now,
            ),
          );
    });
    return id;
  }

  Future<void> activate(String profileId) async {
    final profile = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).getSingleOrNull();
    if (profile == null || !profile.onboardingComplete) {
      throw const BusinessProfileValidationException(
        'The selected local business profile is unavailable.',
      );
    }
    await _database.transaction(() async {
      await _deactivateAll();
      final preferences = _preferences(profile)..['active'] = true;
      await (_database.update(
        _database.localBusinessProfile,
      )..where((row) => row.id.equals(profileId))).write(
        LocalBusinessProfileCompanion(
          preferencesJson: Value(jsonEncode(preferences)),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  Future<bool> verifyPin(LocalBusinessProfileData profile, String pin) async {
    final values = _preferences(profile);
    final saltValue = values['pinSalt'];
    final hashValue = values['pinHash'];
    if (saltValue is! String || hashValue is! String) return true;
    final iterations = values['pinIterations'] is int
        ? values['pinIterations'] as int
        : legacyPinIterations;
    final actual = await compute(derivePinForCompute, {
      'pin': pin,
      'salt': base64Decode(saltValue),
      'iterations': iterations,
    });
    final expected = base64Decode(hashValue);
    if (actual.length != expected.length) return false;
    var difference = 0;
    for (var index = 0; index < actual.length; index++) {
      difference |= actual[index] ^ expected[index];
    }
    return difference == 0;
  }

  static bool hasLocalPin(LocalBusinessProfileData profile) {
    final values = _preferences(profile);
    return values['pinSalt'] is String && values['pinHash'] is String;
  }

  static bool biometricEnabled(LocalBusinessProfileData profile) {
    final values = _preferences(profile);
    return values['biometricEnabled'] == true;
  }

  static const _cashierModeKey = 'cashierMode';

  /// True when the counter is in Cashier Counter Mode.
  static bool cashierMode(LocalBusinessProfileData profile) =>
      _preferences(profile)[_cashierModeKey] == true;

  Future<void> setCashierMode(String profileId, bool cashier) async {
    final profile = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).getSingleOrNull();
    if (profile == null) return;
    final preferences = _preferences(profile)..[_cashierModeKey] = cashier;
    await (_database.update(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).write(
      LocalBusinessProfileCompanion(
        preferencesJson: Value(jsonEncode(preferences)),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  static const _proToolsKey = 'showProTools';

  /// True when the shopkeeper enabled Pro Mode (all screens). Simple Mode
  /// is the default for a new shop.
  static bool showProTools(LocalBusinessProfileData profile) =>
      _preferences(profile)[_proToolsKey] == true;

  Future<void> setShowProTools(String profileId, bool show) async {
    final profile = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).getSingleOrNull();
    if (profile == null) return;
    final preferences = _preferences(profile)..[_proToolsKey] = show;
    await (_database.update(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).write(
      LocalBusinessProfileCompanion(
        preferencesJson: Value(jsonEncode(preferences)),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  static const _manualLockedKey = 'manualLocked';

  /// True only when the owner tapped the Lock icon and has not unlocked since.
  /// The workspace never locks on its own, so this defaults to `false`.
  static bool manualLocked(LocalBusinessProfileData profile) =>
      _preferences(profile)[_manualLockedKey] == true;

  Future<void> setManualLocked(String profileId, bool locked) async {
    final profile = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).getSingleOrNull();
    if (profile == null) return;
    final preferences = _preferences(profile)..[_manualLockedKey] = locked;
    await (_database.update(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).write(
      LocalBusinessProfileCompanion(
        preferencesJson: Value(jsonEncode(preferences)),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// Workspace-local device signing secret used for SHA-256 tamper seals on
  /// every saved financial record. Generated once per workspace and persisted
  /// in the profile preferences; never leaves the device.
  static const _deviceSigningSecretKey = 'deviceSigningSecret';

  static String? deviceSigningSecret(LocalBusinessProfileData profile) {
    final values = _preferences(profile);
    final secret = values[_deviceSigningSecretKey];
    return secret is String && secret.isNotEmpty ? secret : null;
  }

  /// Ensures a device signing secret exists for the workspace, creating one
  /// on first use, and returns it.
  Future<String> ensureDeviceSigningSecret(String profileId) async {
    final profile = await (_database.select(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).getSingleOrNull();
    if (profile == null || !profile.onboardingComplete) {
      throw const BusinessProfileValidationException(
        'The selected local business profile is unavailable.',
      );
    }
    final existing = deviceSigningSecret(profile);
    if (existing != null) return existing;
    final secret = base64UrlEncode(
      List<int>.generate(32, (_) => Random.secure().nextInt(256)),
    );
    final preferences = _preferences(profile)
      ..[_deviceSigningSecretKey] = secret;
    await (_database.update(
      _database.localBusinessProfile,
    )..where((row) => row.id.equals(profileId))).write(
      LocalBusinessProfileCompanion(
        preferencesJson: Value(jsonEncode(preferences)),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    return secret;
  }

  static Map<String, dynamic> _preferences(LocalBusinessProfileData profile) {
    final decoded = jsonDecode(profile.preferencesJson);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  Future<void> _deactivateAll() async {
    final profiles = await _database
        .select(_database.localBusinessProfile)
        .get();
    for (final profile in profiles) {
      final preferences = _preferences(profile);
      if (preferences['active'] == true) {
        preferences['active'] = false;
        await (_database.update(
          _database.localBusinessProfile,
        )..where((row) => row.id.equals(profile.id))).write(
          LocalBusinessProfileCompanion(
            preferencesJson: Value(jsonEncode(preferences)),
          ),
        );
      }
    }
  }

  /// Fast web-safe key derivation rounds for new PINs. Older profiles keep
  /// their stored 60,000-round count, so existing PINs still unlock.
  static const pinIterations = 10000;
  static const legacyPinIterations = 60000;

  static Future<List<int>> derivePinForCompute(
    Map<String, dynamic> args,
  ) async {
    return _derivePin(
      args['pin'] as String,
      args['salt'] as List<int>,
      iterations: args['iterations'] is int
          ? args['iterations'] as int
          : legacyPinIterations,
    );
  }

  static Future<List<int>> _derivePin(
    String pin,
    List<int> salt, {
    int iterations = pinIterations,
  }) async {
    // Let the button and spinner paint before hashing starts, and yield again
    // after it ends, so the main thread is never blocked on Web.
    await Future<void>.delayed(Duration.zero);
    final hmac = Hmac(sha256, utf8.encode(pin));
    var block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = List<int>.from(block);
    for (var round = 1; round < iterations; round++) {
      block = hmac.convert(block).bytes;
      for (var index = 0; index < result.length; index++) {
        result[index] ^= block[index];
      }
      if (round % 1000 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    await Future<void>.delayed(Duration.zero);
    return result;
  }

  /// Workspace ids unlocked during this app session. Keeping them in memory
  /// avoids a second PIN prompt right after registration or unlock.
  static final Set<String> _unlockedSessions = <String>{};

  static void markSessionUnlocked(String profileId) =>
      _unlockedSessions.add(profileId);

  static bool isSessionUnlocked(String profileId) =>
      _unlockedSessions.contains(profileId);

  static String _newProfileId() {
    final random = Random.secure();
    return 'business-${DateTime.now().microsecondsSinceEpoch}-${random.nextInt(1 << 32)}';
  }

  static int _themeColor(String key) => switch (key) {
    'navy' => 0xff172554,
    'gold' => 0xff9a6700,
    'crimson' => 0xff9f1239,
    _ => 0xff047857,
  };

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
