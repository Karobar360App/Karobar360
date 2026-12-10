import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/database/local_database.dart';
import '../../features/settings/business_profile_repository.dart';

class AppLockService {
  const AppLockService._();

  static bool isEnabled(LocalBusinessProfileData profile) =>
      BusinessProfileRepository.hasLocalPin(profile);

  static Future<bool> verify(
    BusinessProfileRepository repository,
    LocalBusinessProfileData profile,
    String pin,
  ) => repository.verifyPin(profile, pin);

  static Future<bool> authorize(
    BuildContext context, {
    required BusinessProfileRepository repository,
    required LocalBusinessProfileData profile,
    required bool isUrdu,
  }) async {
    if (!isEnabled(profile)) return true;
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
