import 'package:file_selector/file_selector.dart';
import 'dart:convert';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart'
    show SharePlus, ShareParams, ShareResultStatus;
import 'package:url_launcher/url_launcher.dart';

import '../../core/backup/local_backup_service.dart';
import '../../core/business/business_type.dart';
import '../../core/business/custom_business_config.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/localization/app_strings.dart';
import '../../core/config/currency.dart';
import '../../core/security/access_mode.dart';
import '../../shared/widgets/currency_selector.dart';
import '../../shared/widgets/payment_qr.dart';
import '../../core/security/app_lock_service.dart';
import '../../shared/widgets/business_identity_widgets.dart';
import '../../shared/widgets/business_setup_cards.dart';
import '../audit/owner_audit.dart';
import 'business_onboarding_screen.dart';
import 'business_profile_repository.dart';

class BusinessProfilePage extends ConsumerWidget {
  const BusinessProfilePage({required this.isUrdu, super.key});
  final bool isUrdu;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(businessProfileProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text(AppStrings.of(context).errorMessage(error))),
        data: (profile) => profile == null
            ? Center(
                child: Text(
                  isUrdu
                      ? 'کاروباری معلومات دستیاب نہیں۔'
                      : 'Business profile is unavailable.',
                ),
              )
            : Column(
                children: [
                  _LocalBusinessAccounts(isUrdu: isUrdu),
                  Expanded(
                    child: _BusinessProfileForm(
                      key: ValueKey(profile.updatedAt),
                      profile: profile,
                      isUrdu: isUrdu,
                    ),
                  ),
                ],
              ),
      );
}

class _BusinessProfileForm extends ConsumerStatefulWidget {
  const _BusinessProfileForm({
    required this.profile,
    required this.isUrdu,
    super.key,
  });
  final LocalBusinessProfileData profile;
  final bool isUrdu;

  @override
  ConsumerState<_BusinessProfileForm> createState() =>
      _BusinessProfileFormState();
}

class _BusinessProfileFormState extends ConsumerState<_BusinessProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.name);
  late final _nameUrdu = TextEditingController(
    text: businessProfileDetails(widget.profile)['nameUrdu'] as String? ?? '',
  );
  late final _owner = TextEditingController(
    text: businessProfileDetails(widget.profile)['ownerName'] as String? ?? '',
  );
  late final _phone = TextEditingController(
    text: businessProfileDetails(widget.profile)['phone'] as String? ?? '',
  );
  late final _city = TextEditingController(
    text: businessProfileDetails(widget.profile)['city'] as String? ?? '',
  );
  late final _tagline = TextEditingController(
    text: businessProfileDetails(widget.profile)['tagline'] as String? ?? '',
  );
  late final _address = TextEditingController(
    text: widget.profile.address ?? '',
  );
  late String _currencyCode = shopCurrencyForCode(
    widget.profile.currencyCode,
  ).code;
  late final _timezone = TextEditingController(text: widget.profile.timezone);
  late final _paymentQr = TextEditingController(
    text: paymentQrValueFromPreferences(widget.profile.preferencesJson),
  );
  final _pin = TextEditingController();
  late final _brandColor = TextEditingController(
    text: widget.profile.brandColorArgb == null
        ? ''
        : '#${widget.profile.brandColorArgb!.toRadixString(16).padLeft(8, '0').substring(2)}',
  );
  late String _language = widget.profile.language == 'hi'
      ? 'hi'
      : widget.profile.language == 'ur'
      ? 'ur'
      : 'en';
  late String _brandTheme =
      businessProfileDetails(widget.profile)['brandTheme'] as String? ??
      'emerald';
  Uint8List? _logo;
  Uint8List? _stamp;
  bool _saving = false;
  bool _removePin = false;
  bool _biometricChecking = false;
  late CustomBusinessConfig _businessConfig =
      CustomBusinessConfig.fromPreferences(widget.profile.preferencesJson);
  late String _businessType = businessTypeFromPreferences(
    widget.profile.preferencesJson,
  ).key;

  bool get _ur => widget.isUrdu;

  @override
  void initState() {
    super.initState();
    _logo = widget.profile.logoData;
    _stamp = widget.profile.stampData;
  }

  @override
  void dispose() {
    _name.dispose();
    _nameUrdu.dispose();
    _owner.dispose();
    _phone.dispose();
    _city.dispose();
    _tagline.dispose();
    _address.dispose();
    _timezone.dispose();
    _paymentQr.dispose();
    _pin.dispose();
    _brandColor.dispose();
    super.dispose();
  }

  Future<void> _pickImage(bool logo) async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'PNG/JPEG', extensions: ['png', 'jpg', 'jpeg']),
        ],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 1000000) {
        _message(
          _ur
              ? 'زیادہ سے زیادہ ۱ ایم بی کی تصویر منتخب کریں۔'
              : 'Choose an image up to 1 MB.',
        );
        return;
      }
      setState(() => logo ? _logo = bytes : _stamp = bytes);
    } catch (_) {
      if (mounted) {
        _message(
          _ur
              ? 'تصویر نہیں کھل سکی۔ دوبارہ کوشش کریں۔'
              : 'Could not open the image. Choose a PNG or JPEG and try again.',
        );
      }
    }
  }

  Future<void> _openFeedback() async {
    final uri = Uri.https('wa.me', '/923188686688');
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        _message(
          _ur
              ? 'واٹس ایپ نہیں کھل سکا۔ دوبارہ کوشش کریں۔'
              : 'WhatsApp could not be opened. Please try again.',
        );
      }
    } on PlatformException {
      if (mounted) {
        _message(
          _ur
              ? 'واٹس ایپ نہیں کھل سکا۔ دوبارہ کوشش کریں۔'
              : 'WhatsApp could not be opened. Please try again.',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        _message(
          _ur
              ? 'واٹس ایپ نہیں کھل سکا۔ دوبارہ کوشش کریں۔'
              : 'WhatsApp could not be opened. Please try again.',
        );
      }
    }
  }

  /// Persists the current draft, optionally flipping the biometric unlock flag.
  Future<bool> _saveProfile({
    bool? biometricEnabled,
    String? pin,
    bool clearPin = false,
  }) async {
    if (!_form.currentState!.validate()) return false;
    setState(() => _saving = true);
    try {
      final colorText = _brandColor.text.trim();
      await ref
          .read(businessProfileRepositoryProvider)
          .save(
            BusinessProfileDraft(
              name: _name.text,
              nameUrdu: _nameUrdu.text,
              ownerName: _owner.text,
              phone: _phone.text,
              city: _city.text,
              tagline: _tagline.text,
              address: _address.text,
              currencyCode: _currencyCode,
              timezone: _timezone.text,
              language: _language,
              preferencesJson: _preferencesWithBusinessConfig(),
              pin: pin,
              clearPin: clearPin,
              logoData: _logo,
              stampData: _stamp,
              brandColorArgb: colorText.isEmpty
                  ? null
                  : 0xff000000 | int.parse(colorText.substring(1), radix: 16),
              brandTheme: _brandTheme,
              biometricEnabled: biometricEnabled,
            ),
            profileId: widget.profile.id,
          );
      if (mounted) {
        _message(
          _ur
              ? 'کاروبار کی معلومات محفوظ ہو گئی ہیں۔'
              : 'Business profile saved on this device.',
        );
      }
      return true;
    } on BusinessProfileValidationException catch (error) {
      if (mounted) {
        _message(_ur ? 'کاروباری معلومات محفوظ نہیں ہو سکیں۔' : error.message);
      }
    } on FormatException {
      if (mounted) {
        _message(
          _ur
              ? 'رنگ #RRGGBB کی صورت میں لکھیں۔'
              : 'Enter the color as #RRGGBB.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    return false;
  }

  /// Enables or disables device biometric unlock (fingerprint / face).
  /// Enabling requires one-time hardware biometric verification and an
  /// existing owner PIN/password as the fallback.
  Future<void> _toggleBiometric(bool value) async {
    if (!value) {
      await _saveProfile(biometricEnabled: false);
      return;
    }
    if (!BusinessProfileRepository.hasLocalPin(widget.profile)) {
      if (mounted) {
        _message(
          _ur ? 'پہلے ایپ لاک پِن ترتیب دیں۔' : 'Set an app lock PIN first.',
        );
      }
      return;
    }
    setState(() => _biometricChecking = true);
    try {
      final ok = await AppLockService.authenticateBiometric(
        context: context,
        isUrdu: _ur,
      );
      if (!mounted) return;
      if (ok) {
        await _saveProfile(biometricEnabled: true);
      } else {
        if (mounted) {
          _message(
            _ur
                ? 'بیومیٹرک تصدیق نہیں ہوئی۔ پِن استعمال کریں۔'
                : 'Biometric verification failed. Use your PIN.',
          );
        }
      }
    } finally {
      if (mounted) setState(() => _biometricChecking = false);
    }
  }

  Future<void> _save() async => await _saveProfile();

  void _message(String value) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(value)));

  String _preferencesWithBusinessConfig() {
    final decoded = jsonDecode(widget.profile.preferencesJson);
    final preferences = decoded is Map<String, dynamic>
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
    preferences['businessType'] = _businessType;
    preferences['customBusinessConfig'] = _businessConfig.toJson(
      businessTitle: _name.text,
    );
    preferences['showProTools'] = ref.read(proModeProvider);
    final qrValue = _paymentQr.text.trim();
    if (qrValue.isEmpty) {
      preferences.remove('paymentQrValue');
    } else {
      preferences['paymentQrValue'] = qrValue;
    }
    return jsonEncode(preferences);
  }

  @override
  Widget build(BuildContext context) {
    final colorText = _brandColor.text.trim();
    final previewColor = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(colorText)
        ? Color(0xff000000 | int.parse(colorText.substring(1), radix: 16))
        : Color(widget.profile.brandColorArgb ?? 0xff047857);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _ur ? 'اپنی دکان کی ترتیب' : 'Set up your shop',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  _ur
                      ? 'آسانی سے اپنی دکان کی معلومات، لوگو اور بل ترتیب دیں۔'
                      : 'Add your shop details, look and billing preferences.',
                ),
                const SizedBox(height: 16),
                BusinessSetupCard(
                  title: _ur ? 'دکان کی بنیادی معلومات' : 'Shop Identity',
                  icon: Icons.storefront_outlined,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth >= 620
                          ? (constraints.maxWidth - 16) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 16,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: width,
                            child: TextFormField(
                              key: const Key('business-name'),
                              controller: _name,
                              maxLength: 160,
                              decoration: InputDecoration(
                                labelText: _ur ? 'دکان کا نام' : 'Shop name',
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? (_ur
                                        ? 'دکان کا نام درج کریں۔'
                                        : 'Enter a shop name.')
                                  : null,
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: TextFormField(
                              controller: _nameUrdu,
                              decoration: InputDecoration(
                                labelText: _ur
                                    ? 'اردو نام · اختیاری'
                                    : 'Urdu name · optional',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: TextFormField(
                              controller: _owner,
                              decoration: InputDecoration(
                                labelText: _ur ? 'مالک کا نام' : 'Owner name',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: TextFormField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                labelText: _ur ? 'فون نمبر' : 'Phone',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: TextFormField(
                              controller: _city,
                              decoration: InputDecoration(
                                labelText: _ur ? 'شہر' : 'City',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: DropdownButtonFormField<String>(
                              key: const Key('business-language'),
                              initialValue: _language,
                              decoration: InputDecoration(
                                labelText: _ur ? 'زبان' : 'Language',
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: 'en',
                                  child: Text(_ur ? 'انگریزی' : 'English'),
                                ),
                                const DropdownMenuItem(
                                  value: 'ur',
                                  child: Text('اردو'),
                                ),
                                const DropdownMenuItem(
                                  value: 'hi',
                                  child: Text('हिन्दी'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _language = value);
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: constraints.maxWidth,
                            child: TextFormField(
                              key: const Key('business-address'),
                              controller: _address,
                              maxLines: 2,
                              decoration: InputDecoration(
                                labelText: _ur ? 'پتہ' : 'Address',
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                BusinessSetupCard(
                  title: _ur ? 'کاروبار کی قسم' : 'Business Type',
                  icon: Icons.auto_awesome_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        key: const Key('settings-business-type'),
                        initialValue: _businessType,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: _ur ? 'کاروبار کی قسم' : 'Business type',
                        ),
                        items: [
                          for (final preset in businessTypePresets)
                            DropdownMenuItem(
                              value: preset.key,
                              child: Row(
                                children: [
                                  Icon(
                                    preset.icon,
                                    size: 20,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      preset.label(_ur),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _businessType = value);
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final unit in businessTypeFor(
                            _businessType,
                          ).units)
                            Chip(label: Text(unit)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _ur
                            ? 'محفوظ کریں تو آئیکن اور پیمانے اس قسم کے مطابق ہو جائیں گے۔'
                            : 'Save to apply this type\'s icons and default units.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                BusinessSetupCard(
                  title: _ur
                      ? 'لوگو، مہر اور رنگ'
                      : 'Live Logo, Official Stamp & Theme',
                  icon: Icons.palette_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnimatedBuilder(
                        animation: Listenable.merge([
                          _name,
                          _nameUrdu,
                          _city,
                          _phone,
                        ]),
                        builder: (context, _) => BusinessBrandingPreview(
                          name: _name.text,
                          city: _city.text,
                          phone: _phone.text,
                          color: previewColor,
                          isUrdu: _ur,
                          logoData: _logo,
                          stampData: _stamp,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _ur ? 'اپنا پسندیدہ رنگ چنیں' : 'Choose a brand color',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      BusinessAccentPicker(
                        selectedTheme: _brandTheme,
                        isUrdu: _ur,
                        onSelected: (selection) => setState(() {
                          _brandTheme = selection.$1;
                          _brandColor.text =
                              '#${selection.$2.toRadixString(16).substring(2)}';
                        }),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _pickImage(true),
                            icon: const Icon(Icons.image_outlined),
                            label: Text(
                              _ur
                                  ? _logo == null
                                        ? 'لوگو منتخب کریں'
                                        : 'لوگو تبدیل کریں'
                                  : _logo == null
                                  ? 'Choose logo'
                                  : 'Change logo',
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _pickImage(false),
                            icon: const Icon(Icons.approval_outlined),
                            label: Text(
                              _ur
                                  ? _stamp == null
                                        ? 'مہر منتخب کریں'
                                        : 'مہر تبدیل کریں'
                                  : _stamp == null
                                  ? 'Choose stamp'
                                  : 'Change stamp',
                            ),
                          ),
                          if (_logo != null)
                            TextButton(
                              onPressed: () => setState(() => _logo = null),
                              child: Text(_ur ? 'لوگو ہٹائیں' : 'Remove logo'),
                            ),
                          if (_stamp != null)
                            TextButton(
                              onPressed: () => setState(() => _stamp = null),
                              child: Text(_ur ? 'مہر ہٹائیں' : 'Remove stamp'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                CustomBusinessConfigEditor(
                  key: const Key('custom-business-config'),
                  initialValue: _businessConfig,
                  isUrdu: _ur,
                  onChanged: (value) => _businessConfig = value,
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: ExpansionTile(
                    title: Text(_ur ? 'مزید اختیارات' : 'More preferences'),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      TextFormField(
                        controller: _tagline,
                        decoration: InputDecoration(
                          labelText: _ur
                              ? 'دukan کا مختصر تعارف · اختیاری'
                              : 'Short shop description · optional',
                        ),
                      ),
                      const SizedBox(height: 16),
                      CurrencySelector(
                        fieldKey: const Key('business-currency'),
                        value: _currencyCode,
                        label: _ur ? 'قیمتوں کی کرنسی' : 'Currency for prices',
                        onChanged: (value) =>
                            setState(() => _currencyCode = value),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('business-timezone'),
                        controller: _timezone,
                        maxLength: 80,
                        decoration: InputDecoration(
                          labelText: _ur
                              ? 'مقامی وقت کا خطہ'
                              : 'Local time zone',
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? _ur
                                  ? 'وقت کا خطہ درج کریں۔'
                                  : 'Enter a time zone.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('business-security-pin'),
                        controller: _pin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        obscureText: true,
                        maxLength: 4,
                        decoration: InputDecoration(
                          labelText: _ur ? 'ایپ لاک پِن' : 'App lock PIN',
                          helperText:
                              BusinessProfileRepository.hasLocalPin(
                                widget.profile,
                              )
                              ? (_ur
                                    ? 'پن تبدیل کرنے کے لیے نیا پن درج کریں۔'
                                    : 'Enter a new PIN to change it.')
                              : (_ur
                                    ? 'لاک کے لیے چار ہندسے درج کریں۔'
                                    : 'Enter four digits to enable the lock.'),
                        ),
                        validator: (value) =>
                            value == null ||
                                value.isEmpty ||
                                RegExp(r'^\d{4}$').hasMatch(value)
                            ? null
                            : (_ur
                                  ? 'چار ہندسوں کا پن درج کریں۔'
                                  : 'Enter exactly four digits.'),
                        onChanged: (_) {
                          if (_removePin) setState(() => _removePin = false);
                        },
                      ),
                      if (BusinessProfileRepository.hasLocalPin(widget.profile))
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () => setState(() {
                              _removePin = !_removePin;
                              _pin.clear();
                            }),
                            icon: Icon(
                              _removePin
                                  ? Icons.lock_outline
                                  : Icons.lock_open_outlined,
                            ),
                            label: Text(
                              _removePin
                                  ? (_ur ? 'پن برقرار رکھیں' : 'Keep lock on')
                                  : (_ur
                                        ? 'لاک بند کریں'
                                        : 'Turn off app lock'),
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        key: const Key('profile-enable-biometric'),
                        title: Text(
                          _ur
                              ? 'ڈیوائس فنگر پرنٹ / فیس لاک سے کھولیں'
                              : 'Unlock with device fingerprint / face lock',
                        ),
                        subtitle: Text(
                          _ur
                              ? 'پِن کے ساتھ ہار्डویئر تصدیق'
                              : 'Biometric unlock with PIN fallback',
                        ),
                        value: BusinessProfileRepository.biometricEnabled(
                          widget.profile,
                        ),
                        onChanged: _saving || _biometricChecking
                            ? null
                            : _toggleBiometric,
                        secondary: _biometricChecking
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.fingerprint),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                BusinessSetupCard(
                  title: _ur
                      ? 'ادائیگی کا کیو آر / راسٹ'
                      : 'Payment QR / RAAST / Till ID',
                  icon: Icons.qr_code_2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const Key('settings-payment-qr'),
                        controller: _paymentQr,
                        maxLength: 300,
                        decoration: InputDecoration(
                          labelText: _ur
                              ? 'راسٹ آئی ڈی، ٹل آئی ڈی یا جاز کیش نمبر'
                              : 'RAAST ID, till ID or JazzCash / EasyPaisa number',
                          helperText: _ur
                              ? 'یہ کیو آر پوس کاؤنٹر اور بلوں پر دکھائی دے گا۔'
                              : 'This QR prints on bills and shows on the POS counter.',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      if (_paymentQr.text.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              PaymentQrView(
                                data: _paymentQr.text.trim(),
                                size: 84,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _ur
                                      ? 'یہ ادائیگی کا کیو آر ہے۔ اسکین کر کے دیکھیں۔'
                                      : 'This is the payment QR. Scan it to test.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  key: const Key('settings-pro-tools'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _ur
                        ? 'تمام پرو ٹولز دکھائیں (سپلائر، خریداری، آڈٹ لاگ)'
                        : 'Show All Pro Tools (Suppliers, Purchases, Audit Log)',
                  ),
                  subtitle: Text(
                    _ur
                        ? 'بند ہونے پر صرف 6 روزمرہ اسکرینیں دکھیں گی۔'
                        : 'Off shows only the 6 everyday screens.',
                  ),
                  value: ref.watch(proModeProvider),
                  onChanged: (value) async {
                    ref.read(proModeProvider.notifier).set(value);
                    await ref
                        .read(businessProfileRepositoryProvider)
                        .setShowProTools(widget.profile.id, value);
                  },
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('business-profile-save'),
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _ur ? 'کاروباری پروفائل محفوظ کریں' : 'Save shop details',
                  ),
                ),
                const SizedBox(height: 24),
                _OwnerAuditSection(isUrdu: _ur),
                const SizedBox(height: 24),
                _RecentActivitySection(isUrdu: _ur),
                const SizedBox(height: 24),
                _BackupDataSafetySection(isUrdu: _ur),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Karobar360 v1.0',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              _ur
                                  ? 'اپنی رائے دیں'
                                  : 'Send Feedback / Share a review',
                            ),
                          ],
                        ),
                        FilledButton.icon(
                          onPressed: _openFeedback,
                          icon: const Icon(Icons.chat_outlined),
                          label: Text(
                            _ur
                                ? 'واٹس ایپ پر رائے دیں'
                                : 'WhatsApp Developer Feedback',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tamper-evident log of every discount, void and return.
class _OwnerAuditSection extends ConsumerWidget {
  const _OwnerAuditSection({required this.isUrdu});

  final bool isUrdu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(ownerAuditLogProvider);
    IconData iconFor(String action) => switch (action) {
      'discount' => Icons.percent,
      'void' => Icons.delete_outline,
      'return' => Icons.assignment_return_outlined,
      _ => Icons.shield_outlined,
    };
    String labelFor(String action) => switch (action) {
      'discount' => isUrdu ? 'رعایت دی گئی' : 'Discount given',
      'void' => isUrdu ? 'بل منسوخ کیا گیا' : 'Bill voided',
      'return' => isUrdu ? 'واپسی درج ہوئی' : 'Return posted',
      _ => isUrdu ? 'مالک کی سرگرمی' : 'Owner activity',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isUrdu ? 'مالک سرگرمی آڈٹ لاگ' : 'Owner Activity Audit Log',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          isUrdu
              ? 'ہر رعایت، منسوخی اور واپسی خفیہ مہر کے ساتھ محفوظ ہوتی ہے۔'
              : 'Every discount, void and return is sealed and logged here.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Card(
          child: events.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(20),
              child: LinearProgressIndicator(),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.all(20),
              child: Text(AppStrings.of(context).errorMessage(error)),
            ),
            data: (rows) => rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      isUrdu
                          ? 'ابھی کوئی مالک سرگرمی نہیں۔'
                          : 'No owner activity yet.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : Column(
                    children: [
                      for (final event in rows.take(20))
                        ListTile(
                          dense: true,
                          leading: Icon(
                            iconFor(event.action),
                            color: event.action == 'discount'
                                ? const Color(0xffF59E0B)
                                : const Color(0xffEF4444),
                          ),
                          title: Text('${labelFor(event.action)} · ${event.entityId}'),
                          subtitle: Text(
                            [
                              _activityDate(event.occurredAt),
                              if (event.reason?.trim().isNotEmpty == true)
                                event.reason!.trim(),
                            ].join(' · '),
                          ),
                          trailing: const Tooltip(
                            message: 'Sealed',
                            child: Icon(Icons.verified_user, size: 16),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _RecentActivitySection extends ConsumerWidget {
  const _RecentActivitySection({required this.isUrdu});

  final bool isUrdu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final database = ref.watch(localDatabaseProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isUrdu ? 'تبدیلیوں کا ریکارڈ' : 'Recent Activity',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        StreamBuilder<List<AuditEvent>>(
          stream:
              (database.select(database.auditEvents)
                    ..orderBy([(event) => OrderingTerm.desc(event.occurredAt)])
                    ..limit(50))
                  .watch(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text(AppStrings.of(context).errorMessage(snapshot.error!));
            }
            if (!snapshot.hasData) {
              return const LinearProgressIndicator();
            }
            final events = snapshot.data!;
            if (events.isEmpty) {
              return Text(
                isUrdu ? 'ابھی کوئی سرگرمی نہیں۔' : 'No activity recorded yet.',
              );
            }
            return Card(
              child: Column(
                children: [
                  for (final event in events)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.history),
                      title: Text(_activityLabel(event, isUrdu)),
                      subtitle: Text(
                        [
                          _activityDate(event.occurredAt),
                          if (event.reason?.trim().isNotEmpty == true)
                            event.reason!.trim(),
                        ].join(' · '),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

String _activityLabel(AuditEvent event, bool isUrdu) {
  if (!isUrdu) {
    final entity = switch (event.entityType) {
      'sales_invoice' => 'Sale',
      'purchase_receipt' => 'Purchase',
      'customer_payment' => 'Customer payment',
      'supplier_payment' => 'Supplier payment',
      'financial_entry' => 'Cashbook entry',
      'backup' => 'Backup',
      _ => 'Record',
    };
    final action = switch (event.action) {
      'posted' => 'saved',
      'reversed' => 'undone',
      'created' => 'created',
      'restored' => 'restored',
      _ => 'updated',
    };
    return '$entity · $action';
  }
  final action = switch (event.action) {
    'posted' => 'درج کیا گیا',
    'reversed' => 'واپس کیا گیا',
    'created' => 'بنایا گیا',
    'restored' => 'بحال کیا گیا',
    _ => 'تبدیلی',
  };
  final type = switch (event.entityType) {
    'sales_invoice' => 'انوائس',
    'purchase_receipt' => 'خریداری',
    'customer_payment' => 'گاہک کی وصولی',
    'supplier_payment' => 'سپلائر کی ادائیگی',
    'financial_entry' => 'مالی اندراج',
    'backup' => 'بیک اپ',
    _ => 'ریکارڈ',
  };
  return '$type · $action';
}

String _activityDate(DateTime value) {
  final date = value.toLocal();
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class _BackupDataSafetySection extends ConsumerStatefulWidget {
  const _BackupDataSafetySection({required this.isUrdu});

  final bool isUrdu;

  @override
  ConsumerState<_BackupDataSafetySection> createState() =>
      _BackupDataSafetySectionState();
}

class _BackupDataSafetySectionState
    extends ConsumerState<_BackupDataSafetySection> {
  DateTime? _lastBackup;
  String? _lastBackupError;
  bool _busy = false;
  String? _integrityStatus; // 'checking' | 'verified' | 'tampered'
  int? _integrityValid;
  int? _integrityTotal;

  bool get _ur => widget.isUrdu;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _lastBackupError = _ur
          ? 'مقامی بیک اپ صرف موبائل یا ڈیسک ٹاپ ایپ میں دستیاب ہے۔'
          : 'Local backups are available in the mobile and desktop apps.';
      return;
    }
    _refreshLastBackup();
    _checkIntegrity();
  }

  Future<void> _refreshLastBackup() async {
    try {
      final time = await LocalBackupService(
        ref.read(localDatabaseProvider),
      ).getLastBackupTime();
      if (mounted) {
        setState(() {
          _lastBackup = time;
          _lastBackupError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _lastBackupError = _ur
              ? 'آخری بیک اپ کی معلومات نہیں مل سکیں۔'
              : 'The last backup time is unavailable.',
        );
      }
    }
  }

  Future<void> _checkIntegrity() async {
    setState(() => _integrityStatus = 'checking');
    try {
      final profile = await ref.read(activeBusinessProfileProvider.future);
      if (!mounted) return;
      if (profile == null) {
        setState(() => _integrityStatus = null);
        return;
      }
      final secret = await ref
          .read(businessProfileRepositoryProvider)
          .ensureDeviceSigningSecret(profile.id);
      final result = await ref
          .read(localDatabaseProvider)
          .verifyTamperSeals(deviceSigningSecret: secret);
      if (!mounted) return;
      setState(() {
        _integrityStatus = result.mismatched.isEmpty ? 'verified' : 'tampered';
        _integrityValid = result.valid;
        _integrityTotal = result.total;
      });
    } catch (_) {
      if (mounted) setState(() => _integrityStatus = null);
    }
  }

  Future<void> _exportBackup() async {
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _ur ? 'بیک اپ کے پاس ورڈ کا تعین کریں' : 'Set Vault Backup Password',
        ),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          decoration: InputDecoration(
            labelText: _ur ? 'پاس ورڈ' : 'Password',
            hintText: _ur
                ? 'کم از کم 8 حروف کا سخت پاس ورڈ'
                : 'At least 8 characters',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_ur ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: passwordController.text.isEmpty
                ? null
                : () => Navigator.of(context).pop(true),
            child: Text(_ur ? 'بیک اپ بنائیں' : 'Create Backup'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final service = LocalBackupService(ref.read(localDatabaseProvider));
    try {
      final vaultPath = await service.createEncryptedExportBackup(
        passwordController.text,
      );
      try {
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile(vaultPath, mimeType: 'application/octet-stream')],
            fileNameOverrides: ['karobar360.k360vault'],
          ),
        );
        if (result.status == ShareResultStatus.unavailable) {
          final saved = await _saveBackupToLocation(vaultPath);
          if (saved && mounted) {
            _message(
              _ur
                  ? 'انکرپٹڈ بیک-ap محفوظ ہو گیا۔'
                  : 'Encrypted backup saved successfully.',
            );
          }
        } else if (result.status == ShareResultStatus.success && mounted) {
          _message(
            _ur
                ? 'انکرپٹڈ بیک-ap شیئر ہو گیا۔'
                : 'Encrypted backup shared successfully.',
          );
        }
      } on UnimplementedError {
        final saved = await _saveBackupToLocation(vaultPath);
        if (saved && mounted) {
          _message(
            _ur
                ? 'انکرپٹڈ بیک-ap محفوظ ہو گیا۔'
                : 'Encrypted backup saved successfully.',
          );
        }
      } finally {
        await service.disposeExportBackup(vaultPath);
      }
      await _refreshLastBackup();
    } catch (_) {
      if (mounted) {
        _message(
          _ur
              ? 'انکرپٹڈ بیک-ap نہیں بن سکا۔'
              : 'Could not create or share the encrypted backup. Check available storage and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _saveBackupToLocation(String backupPath) async {
    final location = await getSaveLocation(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Karobar360 vault', extensions: ['k360vault']),
      ],
      suggestedName: 'karobar360.k360vault',
    );
    if (location == null) return false;
    final targetPath = location.path.toLowerCase().endsWith('.k360vault')
        ? location.path
        : '${location.path}.k360vault';
    await XFile(backupPath).saveTo(targetPath);
    return true;
  }

  Future<void> _restoreBackup() async {
    final selected = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Karobar360 vault backup', extensions: ['k360vault']),
      ],
    );
    if (selected == null || !mounted) return;

    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _ur ? 'انکرپٹڈ بیک-ap بحال کریں' : 'Restore Encrypted Backup',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: _ur ? 'پاس ورڈ' : 'Password',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _ur
                  ? 'موجودہ کاروباری ڈیٹا اس بیک-ap کے ڈیٹا سے بدل جائے گا۔'
                  : 'Current business data will be replaced by the vault backup.',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_ur ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: passwordController.text.isEmpty
                ? null
                : () => Navigator.of(context).pop(true),
            child: Text(_ur ? 'بحال کریں' : 'Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final service = LocalBackupService(ref.read(localDatabaseProvider));
    try {
      await service.restoreEncryptedBackup(
        selected.path,
        passwordController.text,
      );
      ref.invalidate(localDatabaseProvider);
      await _refreshLastBackup();
      _checkIntegrity();
      if (mounted) {
        _message(
          _ur
              ? 'انکرپٹڈ بیک-ap کامیابی سے بحال ہو گیا۔'
              : 'Encrypted backup restored successfully.',
        );
      }
    } catch (error) {
      ref.invalidate(localDatabaseProvider);
      if (mounted) {
        _message(
          _ur
              ? 'انکرپٹڈ بیک-ap بحال نہیں ہو سکا۔'
              : 'Could not restore the encrypted backup. Check that the selected file and password are valid.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      ref.listen(dailySafetyBackupProvider, (previous, next) {
        if (next.hasValue) _refreshLastBackup();
      });
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _ur
                      ? '100 سالہ والٹ بیک اپ اور بحالی'
                      : '100-Year Vault Backup & Restore',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (_lastBackup == null
                            ? const Color(0xffEF4444)
                            : const Color(0xff10B981))
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: (_lastBackup == null
                              ? const Color(0xffEF4444)
                              : const Color(0xff10B981))
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    _lastBackupError ??
                        (_lastBackup == null
                            ? (_ur ? 'آخری بیک اپ: نہیں' : 'Last Backup: never')
                            : '${_ur ? 'آخری بیک اپ' : 'Last Backup'}: '
                                  '${_formattedTime(context, _lastBackup!)}'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _ur
                  ? 'پاس ورڈ سے محفوظ AES-256 والٹ فائل بنائیں۔ اسی فائل سے فون بدلنے پر سب کچھ بحال ہو جاتا ہے۔'
                  : 'Create one password-protected AES-256 vault file. Restore the whole shop on a new phone from the same file.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            const SizedBox(height: 8),
            if (_integrityStatus != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _ur ? 'ڈیٹا کی سلامتی' : 'Data Integrity',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  _integrityStatus == 'checking'
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _integrityStatus == 'verified'
                                  ? Icons.security
                                  : Icons.warning,
                              color: _integrityStatus == 'verified'
                                  ? Colors.green
                                  : Colors.red,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _ur
                                  ? (_integrityStatus == 'verified'
                                        ? 'توثیق شدہ ($_integrityValid / $_integrityTotal)'
                                        : 'تغییر یافتہ ($_integrityValid / $_integrityTotal)')
                                  : (_integrityStatus == 'verified'
                                        ? 'Verified ($_integrityValid / $_integrityTotal)'
                                        : 'Tampered ($_integrityValid / $_integrityTotal)'),
                              style: TextStyle(
                                fontSize: 12,
                                color: _integrityStatus == 'verified'
                                    ? Colors.green
                                    : Colors.red,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: _busy || kIsWeb ? null : _exportBackup,
                  icon: const Icon(Icons.ios_share_outlined),
                  label: Text(
                    _ur ? 'بیک اپ محفوظ کریں' : 'Export & Share Backup',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy || kIsWeb ? null : _restoreBackup,
                  icon: const Icon(Icons.settings_backup_restore_outlined),
                  label: Text(_ur ? 'بیک اپ بحال کریں' : 'Restore Backup'),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }

  String _formattedTime(BuildContext context, DateTime time) {
    final local = time.toLocal();
    final materialLocalizations = MaterialLocalizations.of(context);
    return '${materialLocalizations.formatMediumDate(local)} '
        '${materialLocalizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }
}

class _LocalBusinessAccounts extends ConsumerWidget {
  const _LocalBusinessAccounts({required this.isUrdu});

  final bool isUrdu;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    child: ref
        .watch(businessProfilesProvider)
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => Text(
            isUrdu
                ? 'کاروباری کھاتے لوڈ نہیں ہو سکے۔'
                : 'Could not load business accounts. Please try again.',
          ),
          data: (profiles) {
            final activeId = ref.watch(activeBusinessIdProvider) ?? 'current';
            final selectedId = profiles.any((profile) => profile.id == activeId)
                ? activeId
                : profiles.isEmpty
                ? null
                : profiles.first.id;

            return LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: constraints.maxWidth < 480
                        ? constraints.maxWidth
                        : 340,
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedId,
                      decoration: InputDecoration(
                        labelText: isUrdu
                            ? 'مقامی کاروباری کھاتہ'
                            : 'Local business account',
                      ),
                      items: [
                        for (final profile in profiles)
                          DropdownMenuItem(
                            value: profile.id,
                            child: Text(
                              profile.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) async {
                        if (id == null || id == selectedId) return;
                        final profile = profiles.firstWhere(
                          (item) => item.id == id,
                        );
                        final repository = ref.read(
                          businessProfileRepositoryProvider,
                        );
                        if (BusinessProfileRepository.hasLocalPin(profile)) {
                          final pin = await _requestPin(context, isUrdu);
                          if (pin == null || !context.mounted) return;
                          if (!await repository.verifyPin(profile, pin)) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isUrdu
                                        ? 'پن یا پاس ورڈ درست نہیں۔ کھاتہ تبدیل نہیں ہوا۔'
                                        : 'Incorrect PIN/password. Account was not switched.',
                                  ),
                                ),
                              );
                            }
                            return;
                          }
                        }
                        try {
                          await repository.activate(profile.id);
                          ref
                              .read(activeBusinessIdProvider.notifier)
                              .select(profile.id);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isUrdu
                                      ? 'کھاتہ تبدیل نہیں ہو سکا۔'
                                      : 'Could not switch business account. Please try again.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            BusinessOnboardingScreen(isUrdu: isUrdu),
                      ),
                    ),
                    icon: const Icon(Icons.add_business_outlined),
                    label: Text(isUrdu ? 'کاروبار شامل کریں' : 'Add business'),
                  ),
                ],
              ),
            );
          },
        ),
  );

  Future<String?> _requestPin(BuildContext context, bool isUrdu) async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            isUrdu ? 'مقامی کاروبار کھولیں' : 'Unlock local business',
          ),
          content: TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            onSubmitted: (value) => Navigator.of(context).pop(value),
            decoration: InputDecoration(
              labelText: isUrdu ? 'پن یا پاس ورڈ' : 'PIN/password',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: Text(isUrdu ? 'جاری رکھیں' : 'Continue'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }
}
