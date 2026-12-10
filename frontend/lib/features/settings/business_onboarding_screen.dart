import 'package:file_selector/file_selector.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_providers.dart';
import '../../core/business/custom_business_config.dart';
import '../../shared/widgets/business_setup_cards.dart';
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
  Uint8List? _stamp;
  String _theme = 'emerald';
  String _language = 'en';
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
    _currency.dispose();
    _pin.dispose();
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
              language: _language,
              preferencesJson: jsonEncode({
                'customBusinessConfig': _businessConfig.toJson(
                  businessTitle: _name.text,
                ),
              }),
              logoData: _logo,
              stampData: _stamp,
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
                              child: _field(
                                _name,
                                _ur ? 'دکان کا نام' : 'Shop name',
                                key: const Key('business-name'),
                                required: true,
                                maxLength: 160,
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            SizedBox(
                              width: width,
                              child: _field(
                                _nameUrdu,
                                _ur
                                    ? 'اردو نام · اختیاری'
                                    : 'Urdu name · optional',
                                onChanged: (_) => setState(() {}),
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
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            SizedBox(
                              width: width,
                              child: _field(
                                _city,
                                _ur ? 'شہر' : 'City',
                                onChanged: (_) => setState(() {}),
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
                        BusinessBrandingPreview(
                          name: _name.text,
                          city: _city.text,
                          phone: _phone.text,
                          color: Color(_themes[_theme]!.$2),
                          isUrdu: _ur,
                          logoData: _logo,
                          stampData: _stamp,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _ur
                              ? 'اپنا پسندیدہ رنگ چنیں'
                              : 'Choose a brand color',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        BusinessAccentPicker(
                          selectedTheme: _theme,
                          isUrdu: _ur,
                          onSelected: (selection) =>
                              setState(() => _theme = selection.$1),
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
                                child: Text(
                                  _ur ? 'لوگو ہٹائیں' : 'Remove logo',
                                ),
                              ),
                            if (_stamp != null)
                              TextButton(
                                onPressed: () => setState(() => _stamp = null),
                                child: Text(
                                  _ur ? 'مہر ہٹائیں' : 'Remove stamp',
                                ),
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
                        _field(
                          _tagline,
                          _ur
                              ? 'دکان کا مختصر تعارف · اختیاری'
                              : 'Short shop description · optional',
                          maxLength: 160,
                        ),
                        TextFormField(
                          key: const Key('business-currency'),
                          controller: _currency,
                          maxLength: 3,
                          decoration: InputDecoration(
                            labelText: _ur
                                ? 'قیمتوں کی کرنسی'
                                : 'Currency for prices',
                          ),
                          validator: (value) =>
                              value != null &&
                                  RegExp(
                                    r'^[A-Za-z]{3}$',
                                  ).hasMatch(value.trim())
                              ? null
                              : _ur
                              ? 'تین حرفی کوڈ درج کریں۔'
                              : 'Use a 3-letter code.',
                        ),
                        _field(
                          _pin,
                          _ur
                              ? 'ایپ لاک پن · اختیاری'
                              : 'App lock PIN · optional',
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          maxLength: 4,
                          helperText: _ur
                              ? 'لاک کے لیے چار ہندسے درج کریں۔'
                              : 'Enter four digits to enable the lock.',
                          validator: (value) =>
                              value != null &&
                                  value.isNotEmpty &&
                                  !RegExp(r'^\d{4}$').hasMatch(value)
                              ? _ur
                                    ? 'چار ہندسوں کا پن درج کریں۔'
                                    : 'Enter exactly four digits.'
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const Key('business-onboarding-save'),
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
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
}
