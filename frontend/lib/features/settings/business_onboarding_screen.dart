import 'package:file_selector/file_selector.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business_type.dart';
import '../../core/database/database_providers.dart';
import '../../core/security/app_lock_service.dart';
import '../../core/business/custom_business_config.dart';
import '../products/product_repository.dart';
import '../../shared/widgets/business_setup_cards.dart';
import '../../core/config/currency.dart';
import '../../shared/widgets/currency_selector.dart';
import 'business_profile_repository.dart';

class BusinessOnboardingScreen extends ConsumerStatefulWidget {
  const BusinessOnboardingScreen({
    required this.isUrdu,
    this.isInitial = false,
    super.key,
  });

  final bool isUrdu;
  final bool isInitial;

  @override
  ConsumerState<BusinessOnboardingScreen> createState() =>
      _BusinessOnboardingScreenState();
}

class _BusinessOnboardingScreenState
    extends ConsumerState<BusinessOnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _nameUrdu = TextEditingController();
  final _owner = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  final _tagline = TextEditingController();
  String _currencyCode = shopCurrencies.first.code;
  final _timezone = TextEditingController(text: 'Asia/Karachi');
  final _pin = TextEditingController();
  final _confirmPin = TextEditingController();
  Uint8List? _logo;
  Uint8List? _stamp;
  String _theme = 'emerald';
  String _language = 'en';
  bool _saving = false;
  bool _obscurePin = true;
  bool _useBiometric = false;
  bool _biometricChecking = false;
  bool _showOfficialStamp = true;
  bool _showUrduNameOnReceipts = true;
  bool _lowStockAlerts = true;
  String _businessType = defaultBusinessTypeKey;
  bool _seedStarters = true;
  final CustomBusinessConfig _businessConfig = const CustomBusinessConfig();

  bool get _ur => widget.isUrdu;

  static const _themes = <String, (String, int)>{
    'emerald': ('Royal Green', 0xff047857),
    'navy': ('Classic Blue', 0xff172554),
    'gold': ('Warm Gold', 0xff9a6700),
    'crimson': ('Ruby Red', 0xff9f1239),
  };

  @override
  void initState() {
    super.initState();
    _language = _ur ? 'ur' : 'en';
  }

  @override
  void dispose() {
    _name.dispose();
    _nameUrdu.dispose();
    _owner.dispose();
    _phone.dispose();
    _city.dispose();
    _address.dispose();
    _tagline.dispose();
    _timezone.dispose();
    _pin.dispose();
    _confirmPin.dispose();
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
      setState(() {
        if (logo) {
          _logo = bytes;
        } else {
          _stamp = bytes;
        }
      });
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

  /// Opts the workspace in or out of device biometric unlock.
  /// Turning it on requires a one-time hardware biometric verification.
  Future<void> _toggleBiometric(bool value) async {
    if (!value) {
      setState(() => _useBiometric = false);
      return;
    }
    final pin = _pin.text.trim();
    if (pin.isEmpty || !RegExp(r'^\d{4}$').hasMatch(pin)) {
      if (mounted) {
        _message(
          _ur
              ? 'پہلے چار ہندسے کا پن بنائیں۔'
              : 'Create a four-digit PIN first.',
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
        setState(() => _useBiometric = true);
      } else {
        setState(() => _useBiometric = false);
        _message(
          _ur
              ? 'بیومیٹرک تصدیق نہیں ہوئی۔ پِن استعمال کریں۔'
              : 'Biometric verification failed. Use your PIN.',
        );
      }
    } finally {
      if (mounted) setState(() => _biometricChecking = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final pin = _pin.text.trim();
    if (pin.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(pin)) {
      _message(
        _ur ? 'پِن چار ہندسے کا ہونا چاہیے۔' : 'PIN must be four digits.',
      );
      return;
    }
    if (pin.isNotEmpty && pin != _confirmPin.text.trim()) {
      _message(
        _ur
            ? 'پِن کی تصدیق میل نہیں کھاتی۔'
            : 'PIN confirmation does not match.',
      );
      return;
    }
    if (_useBiometric && pin.isEmpty) {
      _message(
        _ur
            ? 'بیومیٹرک کے لیے پِن ضروری ہے۔'
            : 'PIN is required for biometric unlock.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final repository = ref.read(businessProfileRepositoryProvider);
      final profileId = await repository.save(
        BusinessProfileDraft(
          name: _name.text,
          nameUrdu: _nameUrdu.text,
          ownerName: _owner.text,
          phone: _phone.text,
          city: _city.text,
          address: _address.text,
          tagline: _tagline.text,
          currencyCode: _currencyCode,
          timezone: _timezone.text,
          language: _language,
          preferencesJson: jsonEncode({
            'businessType': _businessType,
            'customBusinessConfig': _businessConfig.toJson(
              businessTitle: _name.text,
            ),
            'billingPreferences': {
              'showOfficialStamp': _showOfficialStamp,
              'showUrduNameOnReceipts': _showUrduNameOnReceipts,
              'lowStockAlerts': _lowStockAlerts,
            },
          }),
          logoData: _logo,
          stampData: _stamp,
          brandColorArgb: _themes[_theme]!.$2,
          brandTheme: _theme,
          pin: pin.isEmpty ? null : pin,
          biometricEnabled: _useBiometric,
        ),
      );
      // Unlock this workspace for the current session, then switch every
      // provider at once so the dashboard opens without a reload.
      BusinessProfileRepository.markSessionUnlocked(profileId);
      ref.read(activeBusinessIdProvider.notifier).select(profileId);
      ref.invalidate(businessProfilesProvider);
      ref.invalidate(activeBusinessProfileProvider);
      if (_seedStarters) {
        // Give the new shop rich visual tiles on its first screen. Seeding
        // never blocks the dashboard: a failure is only logged.
        try {
          await ref
              .read(productRepositoryProvider)
              .seedStarterProducts(businessTypeFor(_businessType).starters);
        } catch (error, stackTrace) {
          debugPrint('Starter seeding skipped: $error\n$stackTrace');
        }
      }
      if (mounted) {
        if (widget.isInitial) {
          // The onboarding route sits above the startup gate. Go back to the
          // gate, which now shows the brand new dashboard.
          Navigator.of(context).popUntil((route) => route.isFirst);
        } else {
          Navigator.of(context).pop();
        }
      }
    } on BusinessProfileValidationException catch (error) {
      if (mounted) {
        _message(_ur ? 'کاروباری معلومات محفوظ نہیں ہو سکیں۔' : error.message);
      }
    } catch (error, stackTrace) {
      // Never leave the Register button spinning: log the cause and tell the
      // shopkeeper that the shop could not be saved.
      debugPrint('Business registration failed: $error\n$stackTrace');
      if (mounted) {
        _message(
          _ur
              ? 'کاروبار محفوظ نہیں ہو سکا۔ دوبارہ کوشش کریں۔'
              : 'The business could not be saved. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.isInitial
        ? null
        : AppBar(title: Text(_ur ? 'نیا کاروبار' : 'Add local business')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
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
                  const SizedBox(height: 24),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 850;
                      final details = _detailsColumn(context);
                      final preview = _brandingCard(context);
                      if (!wide) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            preview,
                            const SizedBox(height: 20),
                            details,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: details),
                          const SizedBox(width: 28),
                          Expanded(flex: 2, child: preview),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// One setup card with generous 24 px inner padding.
  Widget _setupCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    ),
  );

  Widget _detailsColumn(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _businessTypeCard(context),
      const SizedBox(height: 24),
      _shopDetailsCard(context),
      const SizedBox(height: 24),
      _billingPreferencesCard(context),
      const SizedBox(height: 20),
      _securityCard(context),
      const SizedBox(height: 20),
      _morePreferencesCard(context),
      const SizedBox(height: 20),
      _saveButton(),
    ],
  );

  Widget _businessTypeCard(BuildContext context) => _setupCard(
    title: _ur ? 'کاروبار کی قسم' : 'Business Type',
    icon: Icons.auto_awesome_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _ur
              ? 'اپنی قسم چنیں۔ ہم سامان کے آئیکن، پیمانے اور چند نمونہ اشیاء خود تیار کریں گے۔'
              : 'Choose your type. We tailor product icons, units and a few starter items for you.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          key: const Key('business-type'),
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
                      color: Theme.of(context).colorScheme.primary,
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
            if (value != null) setState(() => _businessType = value);
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final unit in businessTypeFor(_businessType).units)
              Chip(label: Text(unit)),
          ],
        ),
        SwitchListTile(
          key: const Key('business-type-seed-starters'),
          contentPadding: EdgeInsets.zero,
          value: _seedStarters,
          onChanged: (value) => setState(() => _seedStarters = value),
          title: Text(
            _ur
                ? 'نمونہ اشیاء شامل کریں (بعد میں حذف کر سکتے ہیں)'
                : 'Add starter sample items (you can delete them later)',
          ),
        ),
      ],
    ),
  );

  Widget _shopDetailsCard(BuildContext context) => _setupCard(
    title: _ur ? 'دکان کی معلومات' : 'Shop Details',
    icon: Icons.storefront_outlined,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth >= 520
            ? (constraints.maxWidth - 16) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 16,
          runSpacing: 18,
          children: [
            SizedBox(
              width: width,
              child: _field(
                _name,
                _ur ? 'دکان کا نام' : 'Shop name',
                key: const Key('business-name'),
                required: true,
                maxLength: 160,
              ),
            ),
            SizedBox(
              width: width,
              child: _field(
                _nameUrdu,
                _ur ? 'اردو نام · اختیاری' : 'Urdu name · optional',
              ),
            ),
            SizedBox(
              width: width,
              child: _field(
                _owner,
                _ur ? 'مالک کا نام' : 'Owner name',
                key: const Key('business-owner'),
                required: true,
                maxLength: 160,
              ),
            ),
            SizedBox(
              width: width,
              child: _field(
                _phone,
                _ur ? 'فون نمبر' : 'Phone',
                keyboardType: TextInputType.phone,
                maxLength: 40,
              ),
            ),
            SizedBox(width: width, child: _field(_city, _ur ? 'شہر' : 'City')),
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
                  const DropdownMenuItem(value: 'ur', child: Text('اردو')),
                  const DropdownMenuItem(value: 'hi', child: Text('हिन्दी')),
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
              child: _field(
                _address,
                _ur ? 'پتہ' : 'Address',
                key: const Key('business-address'),
                maxLines: 2,
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _billingPreferencesCard(BuildContext context) => _setupCard(
    title: _ur ? 'رسید اور بل کی ترجیحات' : 'Receipt & Billing Preferences',
    icon: Icons.receipt_long_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('pref-show-official-stamp'),
          contentPadding: EdgeInsets.zero,
          value: _showOfficialStamp,
          onChanged: (value) => setState(() => _showOfficialStamp = value),
          title: Text(
            _ur ? 'بل پر سرکاری مہر دکھائیں' : 'Show Official Stamp on Bills',
          ),
          subtitle: Text(
            _ur
                ? 'آپ کی مہر ہر بل پر لگے گی۔'
                : 'Your stamp will appear on every bill.',
          ),
        ),
        SwitchListTile(
          key: const Key('pref-show-urdu-name'),
          contentPadding: EdgeInsets.zero,
          value: _showUrduNameOnReceipts,
          onChanged: (value) => setState(() => _showUrduNameOnReceipts = value),
          title: Text(
            _ur
                ? 'رسید پر اردو میں دکان کا نام دکھائیں'
                : 'Show Urdu Shop Name on Receipts',
          ),
          subtitle: Text(
            _ur
                ? 'رسید پر اردو نام بھی چھپے گا۔'
                : 'The Urdu name will also print on receipts.',
          ),
        ),
        SwitchListTile(
          key: const Key('pref-low-stock-alerts'),
          contentPadding: EdgeInsets.zero,
          value: _lowStockAlerts,
          onChanged: (value) => setState(() => _lowStockAlerts = value),
          title: Text(
            _ur ? 'کم اسٹاک کی اطلاع دیں' : 'Enable Low-Stock Alerts',
          ),
          subtitle: Text(
            _ur
                ? 'سامان کم ہونے پر خبر دیں۔'
                : 'Get a notice when stock runs low.',
          ),
        ),
      ],
    ),
  );

  Widget _brandingCard(BuildContext context) => _setupCard(
    title: _ur
        ? 'لوگو، مہر اور برانڈ رنگ'
        : 'Live Logo, Official Stamp & Brand Color',
    icon: Icons.palette_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          child: ListenableBuilder(
            listenable: Listenable.merge([_name, _nameUrdu, _city, _phone]),
            builder: (context, _) => BusinessBrandingPreview(
              name: _name.text,
              city: _city.text,
              phone: _phone.text,
              color: Color(_themes[_theme]!.$2),
              isUrdu: _ur,
              logoData: _logo,
              stampData: _stamp,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _ur
              ? 'جب آپ نام لکھتے یا رنگ چنتے ہیں تو یہ جھلک فوراً بدلتی ہے۔'
              : 'This preview updates as you type the shop name or pick a color.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Text(
          _ur ? 'اپنا پسندیدہ رنگ چنیں' : 'Choose a brand color',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        BusinessAccentPicker(
          selectedTheme: _theme,
          isUrdu: _ur,
          onSelected: (selection) => setState(() => _theme = selection.$1),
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
  );

  Widget _securityCard(BuildContext context) => _setupCard(
    title: _ur ? 'ایپ لاک اور بائیومیٹرک انلاک' : 'App Lock & Biometric Unlock',
    icon: Icons.lock_outline,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth >= 520
                ? (constraints.maxWidth - 16) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: width,
                  child: TextFormField(
                    key: const Key('security-create-pin'),
                    controller: _pin,
                    maxLength: 4,
                    obscureText: _obscurePin,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: _ur ? 'مالک کا پن بنائیں' : 'Create owner PIN',
                      helperText: _ur
                          ? 'چار ہندسے کا پِن بنائیں۔'
                          : 'Four digits to lock this workspace.',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePin ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () => setState(() {
                          _obscurePin = !_obscurePin;
                        }),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        if (_useBiometric) {
                          return _ur
                              ? 'بیومیٹرک کے لیے پِن درکار ہے۔'
                              : 'PIN is required for biometric unlock.';
                        }
                        return null;
                      }
                      if (!RegExp(r'^\d{4}$').hasMatch(value)) {
                        return _ur
                            ? 'چار ہندسے کا پِن درج کریں۔'
                            : 'Enter exactly four digits.';
                      }
                      return null;
                    },
                  ),
                ),
                SizedBox(
                  width: width,
                  child: TextFormField(
                    key: const Key('security-confirm-pin'),
                    controller: _confirmPin,
                    maxLength: 4,
                    obscureText: _obscurePin,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: _ur ? 'پِن کی تصدیق کریں' : 'Confirm PIN',
                      helperText: _ur
                          ? 'ہی اوپر پن جیسا ہی لکھیں۔'
                          : 'Type the same PIN again.',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePin ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () => setState(() {
                          _obscurePin = !_obscurePin;
                        }),
                      ),
                    ),
                    validator: (value) {
                      // A PIN is optional, so an empty confirm field is fine
                      // when the owner left the PIN empty too.
                      if (_pin.text.trim().isEmpty && !_useBiometric) {
                        return null;
                      }
                      if (value == null || value.isEmpty) {
                        return _ur
                            ? 'پِن کی تصدیق ضروری ہے۔'
                            : 'Confirm the PIN.';
                      }
                      if (value != _pin.text.trim()) {
                        return _ur
                            ? 'پِن میل نہیں کھاتا۔'
                            : 'PIN does not match.';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          key: const Key('security-enable-biometric'),
          title: Text(
            _ur
                ? 'ڈیوائس فنگر پرنٹ / فیس لاک سے کھولیں'
                : 'Unlock with device fingerprint / face lock',
          ),
          subtitle: Text(
            _ur
                ? 'ایک بار بیومیٹرک تصدیق درکار ہے'
                : 'One-time biometric verification required',
          ),
          value: _useBiometric,
          onChanged: _biometricChecking || _pin.text.trim().isEmpty
              ? null
              : _toggleBiometric,
          secondary: _biometricChecking
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.fingerprint),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        if (_useBiometric)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 56),
            child: Chip(
              label: Text(
                _ur ? 'بیومیٹرک انلاک فعال' : 'Biometric unlock enabled',
              ),
              backgroundColor: const Color(0xff047857).withValues(alpha: 0.10),
              labelStyle: const TextStyle(
                color: Color(0xff047857),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    ),
  );

  Widget _morePreferencesCard(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ExpansionTile(
      title: Text(_ur ? 'مزید اختیارات' : 'More preferences'),
      childrenPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        TextFormField(
          controller: _tagline,
          decoration: InputDecoration(
            labelText: _ur
                ? 'دکان کا مختصر تعارف · اختیاری'
                : 'Short shop description · optional',
          ),
          maxLength: 160,
        ),
        const SizedBox(height: 16),
        CurrencySelector(
          fieldKey: const Key('business-currency'),
          value: _currencyCode,
          label: _ur ? 'قیمتوں کی کرنسی' : 'Currency for prices',
          onChanged: (value) => setState(() => _currencyCode = value),
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const Key('business-timezone'),
          controller: _timezone,
          maxLength: 80,
          decoration: InputDecoration(
            labelText: _ur ? 'مقامی وقت کا خطہ' : 'Local time zone',
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? _ur
                    ? 'وقت کا خطہ درج کریں۔'
                    : 'Enter a time zone.'
              : null,
        ),
      ],
    ),
  );

  Widget _saveButton() => FilledButton.icon(
    key: const Key('business-onboarding-save'),
    onPressed: _saving ? null : _save,
    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
    icon: _saving
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.storefront_outlined),
    label: Text(
      _ur ? 'محفوظ کریں اور ڈیش بورڈ کھولیں' : 'Save & Open Dashboard',
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    Key? key,
    bool required = false,
    int? maxLength,
    int maxLines = 1,
    bool obscureText = false,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? helperText,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
  }) => TextFormField(
    key: key,
    controller: controller,
    maxLength: maxLength,
    maxLines: obscureText ? 1 : maxLines,
    obscureText: obscureText,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    onChanged: onChanged,
    decoration: InputDecoration(labelText: label, helperText: helperText),
    validator:
        validator ??
        (required
            ? (value) => value == null || value.trim().isEmpty
                  ? _ur
                        ? 'یہ خانہ پُر کرنا ضروری ہے۔'
                        : 'This field is required.'
                  : null
            : null),
  );
}
