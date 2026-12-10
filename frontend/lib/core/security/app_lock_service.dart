import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/database/local_database.dart';
import '../../features/settings/business_profile_repository.dart';

/// Device-lock security for a local Karobar360 workspace.
///
/// Workspaces are protected by an owner password / security PIN that is
/// hashed (SHA-256 with a random salt) and persisted per business/device in
/// [BusinessProfileRepository]. On devices that support hardware biometrics
/// (fingerprint or face), owners can additionally unlock with a single tap,
/// gracefully falling back to the PIN/password on Web or unsupported devices.
class AppLockService {
  const AppLockService._();

  static final LocalAuthentication _auth = LocalAuthentication();

  /// A lock is active when a hashed owner PIN/password has been stored.
  static bool isEnabled(LocalBusinessProfileData profile) =>
      BusinessProfileRepository.hasLocalPin(profile);

  /// Fingerprint / Face unlock has been opted into for this workspace.
  static bool biometricEnabled(LocalBusinessProfileData profile) =>
      BusinessProfileRepository.biometricEnabled(profile);

  /// Whether hardware biometrics can be consulted right now.
  ///
  /// Returns `false` on Web and on devices without a supported biometric
  /// hardware, so callers can fall back to the password/PIN.
  static Future<bool> canCheckBiometrics() async {
    if (kIsWeb) return false;
    try {
      return await _auth.canCheckBiometrics && await _auth.isDeviceSupported();
    } on PlatformException {
      return false;
    }
  }

  /// Biometric types currently available on this device.
  static Future<List<BiometricType>> availableBiometrics() async {
    if (kIsWeb) return const <BiometricType>[];
    try {
      return await _auth.getAvailableBiometrics();
    } on PlatformException {
      return const <BiometricType>[];
    }
  }

  /// One-shot hardware biometric authentication (fingerprint or face).
  static Future<bool> authenticateBiometric({
    required BuildContext context,
    required bool isUrdu,
  }) async {
    try {
      return await _auth.authenticate(
        localizedReason: isUrdu
            ? 'اپنا کاروبار کھولنے کے لیے انگوٹھے یا چہرے سے تصدیق کریں'
            : 'Authenticate with fingerprint or face to open your business',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
          useErrorDialogs: true,
        ),
      );
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  /// Verify a raw owner PIN/password against the stored hash.
  static Future<bool> verify(
    BusinessProfileRepository repository,
    LocalBusinessProfileData profile,
    String pin,
  ) => repository.verifyPin(profile, pin);

  /// Unlock a protected workspace.
  ///
  /// When biometric unlock is enabled and hardware is available, biometric is
  /// attempted first. On failure, or when biometrics are unavailable, the
  /// owner PIN/password dialog is shown as a graceful fallback.
  static Future<bool> authorize(
    BuildContext context, {
    required BusinessProfileRepository repository,
    required LocalBusinessProfileData profile,
    required bool isUrdu,
  }) async {
    if (!isEnabled(profile)) return true;

    if (biometricEnabled(profile)) {
      final supported = await canCheckBiometrics();
      if (!context.mounted) return false;
      if (supported) {
        final ok = await authenticateBiometric(
          context: context,
          isUrdu: isUrdu,
        );
        if (ok) return true;
        if (!context.mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isUrdu
                  ? 'بیومیٹرک تصدیق ناکام۔ پاس ورڈ یا پن استعمال کریں۔'
                  : 'Biometric authentication failed. Use your PIN/password.',
            ),
          ),
        );
      }
    }

    if (!context.mounted) return false;
    return _verifyPinDialog(context, repository, profile, isUrdu);
  }

  static Future<bool> _verifyPinDialog(
    BuildContext context,
    BusinessProfileRepository repository,
    LocalBusinessProfileData profile,
    bool isUrdu,
  ) async {
    final controller = TextEditingController();
    try {
      final pin = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(isUrdu ? 'حفاظتی پن درج کریں' : 'Enter security PIN'),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 4,
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
            decoration: InputDecoration(
              labelText: isUrdu ? 'حفاظتی پن' : 'Security PIN',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: Text(isUrdu ? 'تصدیق کریں' : 'Verify'),
            ),
          ],
        ),
      );
      if (pin == null || !context.mounted) return false;
      final valid = await verify(repository, profile, pin);
      if (!valid && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isUrdu ? 'حفاظتی پن درست نہیں۔' : 'Incorrect security PIN.',
            ),
          ),
        );
      }
      return valid;
    } finally {
      controller.dispose();
    }
  }
}
