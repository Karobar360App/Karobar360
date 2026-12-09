import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import 'business_profile_repository.dart';

class BusinessProfilePage extends ConsumerWidget {
  const BusinessProfilePage({required this.isUrdu, super.key});
  final bool isUrdu;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(businessProfileProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (profile) => profile == null
            ? const Center(child: Text('Business profile is unavailable.'))
            : _BusinessProfileForm(
                key: ValueKey(profile.updatedAt),
                profile: profile,
                isUrdu: isUrdu,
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
  late final _address = TextEditingController(
    text: widget.profile.address ?? '',
  );
  late final _currency = TextEditingController(
    text: widget.profile.currencyCode,
  );
  late final _timezone = TextEditingController(text: widget.profile.timezone);
  late final _preferences = TextEditingController(
    text: widget.profile.preferencesJson,
  );
  late final _brandColor = TextEditingController(
    text: widget.profile.brandColorArgb == null
        ? ''
        : '#${widget.profile.brandColorArgb!.toRadixString(16).padLeft(8, '0').substring(2)}',
  );
  late String _language = widget.profile.language;
  Uint8List? _logo;
  Uint8List? _stamp;
  bool _saving = false;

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
    _address.dispose();
    _currency.dispose();
    _timezone.dispose();
    _preferences.dispose();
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
          _ur ? '1 MB tak tasveer chunein.' : 'Choose an image up to 1 MB.',
        );
        return;
      }
      setState(() => logo ? _logo = bytes : _stamp = bytes);
    } catch (error) {
      if (mounted) {
        _message(
          '${_ur ? 'Tasveer nahi khul saki' : 'Could not open image'}: $error',
        );
      }
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final colorText = _brandColor.text.trim();
      await ref
          .read(businessProfileRepositoryProvider)
          .save(
            BusinessProfileDraft(
              name: _name.text,
              address: _address.text,
              currencyCode: _currency.text,
              timezone: _timezone.text,
              language: _language,
              preferencesJson: _preferences.text,
              logoData: _logo,
              stampData: _stamp,
              brandColorArgb: colorText.isEmpty
                  ? null
                  : 0xff000000 | int.parse(colorText.substring(1), radix: 16),
            ),
          );
      if (mounted) {
        _message(
          _ur
              ? 'Karobar ki maloomat mehfooz ho gayi.'
              : 'Business profile saved on this device.',
        );
      }
    } on BusinessProfileValidationException catch (error) {
      if (mounted) _message(error.message);
    } on FormatException {
      if (mounted) {
        _message(
          _ur
              ? 'Rang #RRGGBB ki soorat mein likhein.'
              : 'Enter the color as #RRGGBB.',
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
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _ur ? 'Apna karobar tayyar karein' : 'Set up your business',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                _ur
                    ? 'Yeh tafseelat offline workspace mein mehfooz hain. Online membership ke liye server sign-in zaroori hai.'
                    : 'These details are saved in this offline workspace. Hosted memberships require authenticated server access.',
              ),
              const SizedBox(height: 20),
              TextFormField(
                key: const Key('business-name'),
                controller: _name,
                maxLength: 160,
                decoration: InputDecoration(
                  labelText: _ur ? 'Karobar ka naam' : 'Business name',
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? (_ur
                          ? 'Karobar ka naam likhein.'
                          : 'Enter a business name.')
                    : null,
              ),
              TextFormField(
                key: const Key('business-address'),
                controller: _address,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: _ur ? 'Pata' : 'Address',
                ),
              ),
              Wrap(
                spacing: 16,
                children: [
                  SizedBox(
                    width: 230,
                    child: TextFormField(
                      key: const Key('business-currency'),
                      controller: _currency,
                      maxLength: 3,
                      decoration: InputDecoration(
                        labelText: _ur ? 'Maal ki currency' : 'Currency code',
                      ),
                      validator: (v) =>
                          v != null &&
                              RegExp(r'^[A-Za-z]{3}$').hasMatch(v.trim())
                          ? null
                          : 'Use a 3-letter code.',
                    ),
                  ),
                  SizedBox(
                    width: 300,
                    child: TextFormField(
                      key: const Key('business-timezone'),
                      controller: _timezone,
                      maxLength: 80,
                      decoration: InputDecoration(
                        labelText: _ur ? 'Waqti ilaqa' : 'Time zone',
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Enter a time zone.'
                          : null,
                    ),
                  ),
                ],
              ),
              DropdownButtonFormField<String>(
                key: const Key('business-language'),
                initialValue: _language,
                decoration: InputDecoration(
                  labelText: _ur ? 'Zaban' : 'Business language',
                ),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'ur', child: Text('Urdu')),
                  DropdownMenuItem(
                    value: 'roman_ur',
                    child: Text('Roman Urdu'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _language = v);
                },
              ),
              TextFormField(
                key: const Key('business-brand-color'),
                controller: _brandColor,
                maxLength: 7,
                decoration: InputDecoration(
                  labelText: _ur
                      ? 'Brand rang (#RRGGBB)'
                      : 'Brand color (#RRGGBB)',
                ),
                validator: (v) =>
                    v == null ||
                        v.isEmpty ||
                        RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v)
                    ? null
                    : 'Use #RRGGBB.',
              ),
              TextFormField(
                key: const Key('business-preferences'),
                controller: _preferences,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: _ur
                      ? 'Workspace ki tarteeb (JSON)'
                      : 'Workspace preferences (JSON object)',
                  helperText: _ur
                      ? 'Invoice aur print ki tarteeb.'
                      : 'Invoice and print preferences.',
                ),
                validator: (v) {
                  try {
                    final value = jsonDecode(v ?? '{}');
                    return value is Map<String, dynamic> &&
                            utf8.encode(v ?? '{}').length <= 8192
                        ? null
                        : 'Enter a JSON object up to 8 KB.';
                  } on FormatException {
                    return 'Enter valid JSON.';
                  }
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  _ImageInput(
                    title: _ur ? 'Karobar ka logo' : 'Business logo',
                    image: _logo,
                    onChoose: () => _pickImage(true),
                    onClear: () => setState(() => _logo = null),
                  ),
                  _ImageInput(
                    title: _ur ? 'Mohar' : 'Stamp',
                    image: _stamp,
                    onChoose: () => _pickImage(false),
                    onClear: () => setState(() => _stamp = null),
                  ),
                ],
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
                  _ur
                      ? 'Karobar ki profile mehfooz karein'
                      : 'Save business profile',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ImageInput extends StatelessWidget {
  const _ImageInput({
    required this.title,
    required this.image,
    required this.onChoose,
    required this.onClear,
  });
  final String title;
  final Uint8List? image;
  final VoidCallback onChoose;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 300,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            SizedBox(
              height: 100,
              width: double.infinity,
              child: image == null
                  ? const Icon(Icons.image_outlined)
                  : Image.memory(image!, fit: BoxFit.contain),
            ),
            Wrap(
              children: [
                TextButton.icon(
                  onPressed: onChoose,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Choose image'),
                ),
                if (image != null)
                  TextButton(onPressed: onClear, child: const Text('Remove')),
              ],
            ),
            const Text('PNG/JPEG · max 1 MB'),
          ],
        ),
      ),
    ),
  );
}
