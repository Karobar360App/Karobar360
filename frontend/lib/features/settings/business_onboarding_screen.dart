import 'package:file_selector/file_selector.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/business/custom_business_config.dart';
import '../../shared/widgets/business_identity_widgets.dart';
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
  final _currency = TextEditingController(text: 'PKR');
  final _pin = TextEditingController();
  Uint8List? _logo;
  String _theme = 'emerald';
  bool _saving = false;
  CustomBusinessConfig _businessConfig = const CustomBusinessConfig();

  bool get _ur => widget.isUrdu;

  static const _themes = <String, (String, int)>{
    'emerald': ('Royal Emerald', 0xff047857),
    'navy': ('Classic Navy', 0xff172554),
    'gold': ('Imperial Gold', 0xff9a6700),
    'crimson': ('Crimson', 0xff9f1239),
  };

  @override
  void dispose() {
    _name.dispose();
    _nameUrdu.dispose();
    _owner.dispose();
    _phone.dispose();
    _city.dispose();
    _address.dispose();
    _tagline.dispose();
    _currency.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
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
      setState(() => _logo = bytes);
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

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final profileId = await ref
          .read(businessProfileRepositoryProvider)
          .save(
            BusinessProfileDraft(
              name: _name.text,
              nameUrdu: _nameUrdu.text,
              ownerName: _owner.text,
              phone: _phone.text,
              city: _city.text,
              address: _address.text,
              tagline: _tagline.text,
              currencyCode: _currency.text,
              timezone: 'Asia/Karachi',
              language: _ur ? 'ur' : 'en',
              preferencesJson: jsonEncode({
                'customBusinessConfig': _businessConfig.toJson(
                  businessTitle: _name.text,
                ),
              }),
              logoData: _logo,
              stampData: null,
              brandColorArgb: _themes[_theme]!.$2,
              brandTheme: _theme,
              pin: _pin.text,
            ),
          );
      ref.read(activeBusinessIdProvider.notifier).select(profileId);
      if (!widget.isInitial && mounted) Navigator.of(context).pop();
    } on BusinessProfileValidationException catch (error) {
      if (mounted) {
        _message(_ur ? 'کاروباری معلومات محفوظ نہیں ہو سکیں۔' : error.message);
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
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AutoBusinessLogo(
                        name: _name.text,
                        color: Color(_themes[_theme]!.$2),
                        isUrdu: _ur,
                        imageData: _logo,
                        size: 66,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _ur
                                  ? 'اپنا کاروبار شروع کریں'
                                  : 'Set up your business',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            Text(
                              _ur
                                  ? 'کاروباری معلومات اور ریکارڈ اس آلے پر آف لائن محفوظ رہیں گے۔'
                                  : 'Your business profile and records stay offline on this device.',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _field(
                    _name,
                    _ur
                        ? 'کاروبار کا نام (انگریزی)'
                        : 'Business name (English)',
                    key: const Key('business-name'),
                    required: true,
                    maxLength: 160,
                    onChanged: (_) => setState(() {}),
                  ),
                  CustomBusinessConfigEditor(
                    key: const Key('custom-business-config'),
                    initialValue: _businessConfig,
                    isUrdu: _ur,
                    onChanged: (value) => _businessConfig = value,
                  ),
                  const SizedBox(height: 16),
                  _field(
                    _nameUrdu,
                    _ur
                        ? 'کاروبار کا اردو نام · اختیاری'
                        : 'Business name (Urdu) · optional',
                  ),
                  const SizedBox(height: 16),
                  _field(
                    _owner,
                    _ur ? 'مالک کا نام' : 'Owner name',
                    key: const Key('business-owner'),
                    required: true,
                    maxLength: 160,
                  ),
                  const SizedBox(height: 16),
                  _field(
                    _phone,
                    _ur ? 'فون نمبر' : 'Phone number',
                    keyboardType: TextInputType.phone,
                    maxLength: 40,
                  ),
                  const SizedBox(height: 16),
                  _field(_city, _ur ? 'شہر' : 'City'),
                  const SizedBox(height: 16),
                  _field(_address, _ur ? 'پتہ' : 'Address', maxLines: 2),
                  const SizedBox(height: 16),
                  _field(
                    _tagline,
                    _ur ? 'کاروبار کا تعارف · اختیاری' : 'Tagline · optional',
                    maxLength: 160,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          _currency,
                          _ur ? 'کرنسی کا کوڈ' : 'Currency',
                          maxLength: 3,
                          validator: (value) =>
                              value != null &&
                                  RegExp(
                                    r'^[A-Za-z]{3}$',
                                  ).hasMatch(value.trim())
                              ? null
                              : _ur
                              ? 'کرنسی کا تین حرفی کوڈ درج کریں۔'
                              : 'Use a 3-letter currency code.',
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _theme,
                          decoration: InputDecoration(
                            labelText: _ur ? 'برانڈ کا رنگ' : 'Brand accent',
                          ),
                          items: [
                            for (final entry in _themes.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 8,
                                      backgroundColor: Color(entry.value.$2),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _ur
                                          ? _themeName(entry.key)
                                          : entry.value.$1,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) setState(() => _theme = value);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _field(
                    _pin,
                    _ur ? 'حفاظتی پن · اختیاری' : 'Security PIN · optional',
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 4,
                    helperText: _ur
                        ? 'لاک کے لیے چار ہندسے درج کریں۔'
                        : 'Enter four digits to enable app lock.',
                    validator: (value) =>
                        value != null &&
                            value.isNotEmpty &&
                            !RegExp(r'^\d{4}$').hasMatch(value)
                        ? _ur
                              ? 'چار ہندسوں کا پن درج کریں۔'
                              : 'Enter exactly four digits.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _pickLogo,
                    icon: const Icon(Icons.upload_file_outlined),
                    label: Text(
                      _ur
                          ? _logo == null
                                ? 'اپنا لوگو شامل کریں · اختیاری'
                                : 'لوگو تبدیل کریں'
                          : _logo == null
                          ? 'Upload custom logo (optional)'
                          : 'Replace custom logo',
                    ),
                  ),
                  if (_logo != null)
                    TextButton(
                      onPressed: () => setState(() => _logo = null),
                      child: Text(_ur ? 'لوگو ہٹائیں' : 'Remove custom logo'),
                    ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const Key('business-onboarding-save'),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.storefront_outlined),
                    label: Text(
                      _ur
                          ? 'کاروبار محفوظ کریں اور کھولیں'
                          : 'Save and open workspace',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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

  String _themeName(String key) => switch (key) {
    'emerald' => 'زمردی',
    'navy' => 'گہرا نیلا',
    'gold' => 'سنہری',
    'crimson' => 'عنابی',
    _ => 'سبز',
  };
}
