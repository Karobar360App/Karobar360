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
import '../../core/business/custom_business_config.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/localization/app_strings.dart';
import '../../shared/widgets/business_identity_widgets.dart';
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
  late final _currency = TextEditingController(
    text: widget.profile.currencyCode,
  );
  late final _timezone = TextEditingController(text: widget.profile.timezone);
  final _pin = TextEditingController();
  late final _brandColor = TextEditingController(
    text: widget.profile.brandColorArgb == null
        ? ''
        : '#${widget.profile.brandColorArgb!.toRadixString(16).padLeft(8, '0').substring(2)}',
  );
  late String _language = widget.profile.language == 'ur' ? 'ur' : 'en';
  late String _brandTheme =
      businessProfileDetails(widget.profile)['brandTheme'] as String? ??
      'emerald';
  Uint8List? _logo;
  Uint8List? _stamp;
  bool _saving = false;
  bool _removePin = false;
  late CustomBusinessConfig _businessConfig =
      CustomBusinessConfig.fromPreferences(widget.profile.preferencesJson);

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
    _currency.dispose();
    _timezone.dispose();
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
              nameUrdu: _nameUrdu.text,
              ownerName: _owner.text,
              phone: _phone.text,
              city: _city.text,
              tagline: _tagline.text,
              address: _address.text,
              currencyCode: _currency.text,
              timezone: _timezone.text,
              language: _language,
              preferencesJson: _preferencesWithBusinessConfig(),
              pin: _pin.text.isEmpty ? null : _pin.text,
              clearPin: _removePin,
              logoData: _logo,
              stampData: _stamp,
              brandColorArgb: colorText.isEmpty
                  ? null
                  : 0xff000000 | int.parse(colorText.substring(1), radix: 16),
              brandTheme: _brandTheme,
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
  }

  void _message(String value) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(value)));

  String _preferencesWithBusinessConfig() {
    final decoded = jsonDecode(widget.profile.preferencesJson);
    final preferences = decoded is Map<String, dynamic>
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
    preferences['customBusinessConfig'] = _businessConfig.toJson(
      businessTitle: _name.text,
    );
    return jsonEncode(preferences);
  }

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
                _ur ? 'اپنا کاروبار ترتیب دیں' : 'Set up your business',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                _ur
                    ? 'کاروبار کی معلومات اور ریکارڈ اس آلے پر آف لائن محفوظ رہیں گے۔'
                    : 'These details and records are saved offline on this device.',
              ),
              const SizedBox(height: 20),
              TextFormField(
                key: const Key('business-name'),
                controller: _name,
                maxLength: 160,
                decoration: InputDecoration(
                  labelText: _ur ? 'کاروبار کا نام' : 'Business name',
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? (_ur
                          ? 'کاروبار کا نام درج کریں۔'
                          : 'Enter a business name.')
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameUrdu,
                decoration: InputDecoration(
                  labelText: _ur
                      ? 'کاروبار کا اردو نام'
                      : 'Business name (Urdu)',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _owner,
                decoration: InputDecoration(
                  labelText: _ur ? 'مالک کا نام' : 'Owner name',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: _ur ? 'فون نمبر' : 'Phone number',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _city,
                decoration: InputDecoration(labelText: _ur ? 'شہر' : 'City'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('business-address'),
                controller: _address,
                maxLines: 2,
                decoration: InputDecoration(labelText: _ur ? 'پتہ' : 'Address'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _tagline,
                decoration: InputDecoration(
                  labelText: _ur ? 'کاروبار کا تعارف' : 'Tagline',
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
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: 230,
                    child: TextFormField(
                      key: const Key('business-currency'),
                      controller: _currency,
                      maxLength: 3,
                      decoration: InputDecoration(
                        labelText: _ur ? 'کرنسی' : 'Currency code',
                      ),
                      validator: (v) =>
                          v != null &&
                              RegExp(r'^[A-Za-z]{3}$').hasMatch(v.trim())
                          ? null
                          : _ur
                          ? 'تین حرفی کرنسی کوڈ درج کریں۔'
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
                        labelText: _ur ? 'وقت کا خطہ' : 'Time zone',
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? _ur
                                ? 'وقت کا خطہ درج کریں۔'
                                : 'Enter a time zone.'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: const Key('business-language'),
                initialValue: _language,
                decoration: InputDecoration(
                  labelText: _ur ? 'کاروباری زبان' : 'Business language',
                ),
                items: [
                  DropdownMenuItem(
                    value: 'en',
                    child: Text(_ur ? 'انگریزی' : 'English'),
                  ),
                  DropdownMenuItem(
                    value: 'ur',
                    child: Text(_ur ? 'اردو' : 'Urdu'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _language = v);
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('business-brand-color'),
                controller: _brandColor,
                maxLength: 7,
                decoration: InputDecoration(
                  labelText: _ur ? 'برانڈ کا رنگ' : 'Brand color (#RRGGBB)',
                ),
                validator: (v) =>
                    v == null ||
                        v.isEmpty ||
                        RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v)
                    ? null
                    : _ur
                    ? 'درست رنگ کا کوڈ درج کریں۔'
                    : 'Use #RRGGBB.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _brandTheme,
                decoration: InputDecoration(
                  labelText: _ur ? 'برانڈ کا رنگ' : 'Brand accent',
                ),
                items: [
                  DropdownMenuItem(
                    value: 'emerald',
                    child: Text(_ur ? 'زمردی' : 'Royal Emerald'),
                  ),
                  DropdownMenuItem(
                    value: 'navy',
                    child: Text(_ur ? 'گہرا نیلا' : 'Classic Navy'),
                  ),
                  DropdownMenuItem(
                    value: 'gold',
                    child: Text(_ur ? 'سنہری' : 'Imperial Gold'),
                  ),
                  DropdownMenuItem(
                    value: 'crimson',
                    child: Text(_ur ? 'عنابی' : 'Crimson'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _brandTheme = value;
                      final color = switch (value) {
                        'navy' => 0xff172554,
                        'gold' => 0xff9a6700,
                        'crimson' => 0xff9f1239,
                        _ => 0xff047857,
                      };
                      _brandColor.text =
                          '#${color.toRadixString(16).substring(2)}';
                    });
                  }
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('business-security-pin'),
                controller: _pin,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                obscureText: true,
                maxLength: 4,
                decoration: InputDecoration(
                  labelText: _ur ? 'حفاظتی پن' : 'Security PIN',
                  helperText:
                      BusinessProfileRepository.hasLocalPin(widget.profile)
                      ? (_ur
                            ? 'پن فعال ہے۔ نیا پن درج کر کے تبدیل کریں۔'
                            : 'PIN is enabled. Enter a new PIN to change it.')
                      : (_ur
                            ? 'لاک کے لیے چار ہندسے درج کریں۔'
                            : 'Enter four digits to enable app lock.'),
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
                          ? (_ur ? 'پن برقرار رکھیں' : 'Keep PIN enabled')
                          : (_ur ? 'پن غیر فعال کریں' : 'Disable PIN'),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  _ImageInput(
                    title: _ur ? 'کاروبار کا لوگو' : 'Business logo',
                    image: _logo,
                    isUrdu: _ur,
                    onChoose: () => _pickImage(true),
                    onClear: () => setState(() => _logo = null),
                  ),
                  _ImageInput(
                    title: _ur ? 'مہر' : 'Stamp',
                    image: _stamp,
                    isUrdu: _ur,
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
                  _ur ? 'کاروباری پروفائل محفوظ کریں' : 'Save business profile',
                ),
              ),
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

  Future<void> _exportBackup() async {
    setState(() => _busy = true);
    final service = LocalBackupService(ref.read(localDatabaseProvider));
    try {
      final backupPath = await service.createExportBackup();
      try {
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile(backupPath, mimeType: 'application/octet-stream')],
            fileNameOverrides: ['karobar360.k360backup'],
          ),
        );
        if (result.status == ShareResultStatus.unavailable) {
          final saved = await _saveBackupToLocation(backupPath);
          if (saved && mounted) {
            _message(
              _ur ? 'بیک اپ محفوظ ہو گیا۔' : 'Backup saved successfully.',
            );
          }
        } else if (result.status == ShareResultStatus.success && mounted) {
          _message(_ur ? 'بیک اپ شیئر ہو گیا۔' : 'Backup shared successfully.');
        }
      } on UnimplementedError {
        final saved = await _saveBackupToLocation(backupPath);
        if (saved && mounted) {
          _message(_ur ? 'بیک اپ محفوظ ہو گیا۔' : 'Backup saved successfully.');
        }
      } finally {
        await service.disposeExportBackup(backupPath);
      }
      await _refreshLastBackup();
    } catch (_) {
      if (mounted) {
        _message(
          _ur
              ? 'بیک اپ نہیں بن سکا۔'
              : 'Could not create or share the backup. Check available storage and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _saveBackupToLocation(String backupPath) async {
    final location = await getSaveLocation(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Karobar360 backup', extensions: ['k360backup']),
      ],
      suggestedName: 'karobar360.k360backup',
    );
    if (location == null) return false;
    final targetPath = location.path.toLowerCase().endsWith('.k360backup')
        ? location.path
        : '${location.path}.k360backup';
    await XFile(backupPath).saveTo(targetPath);
    return true;
  }

  Future<void> _restoreBackup() async {
    final selected = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Karobar360 backup', extensions: ['k360backup']),
      ],
    );
    if (selected == null || !mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_ur ? 'بیک اپ بحال کریں؟' : 'Restore this backup?'),
        content: Text(
          _ur
              ? 'موجودہ کاروباری ڈیٹا اس بیک اپ کے ڈیٹا سے بدل جائے گا۔ پہلے چیک سم کی تصدیق ہوگی۔'
              : 'Current business data will be replaced. The backup checksum will be verified first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_ur ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_ur ? 'بحال کریں' : 'Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final service = LocalBackupService(ref.read(localDatabaseProvider));
    try {
      await service.restoreBackup(selected.path);
      ref.invalidate(localDatabaseProvider);
      await _refreshLastBackup();
      if (mounted) {
        _message(
          _ur
              ? 'بیک اپ کامیابی سے بحال ہو گیا۔'
              : 'Backup restored successfully.',
        );
      }
    } catch (error) {
      ref.invalidate(localDatabaseProvider);
      if (mounted) {
        _message(
          _ur
              ? 'بیک اپ بحال نہیں ہو سکا۔'
              : 'Could not restore the backup. Check that the selected file is valid.',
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
            Text(
              _ur ? 'بیک اپ اور ڈیٹا کی حفاظت' : 'Backup & Data Safety',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              _ur ? 'آخری بیک اپ کا وقت' : 'Last Backup Time',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              _lastBackupError ??
                  (_lastBackup == null
                      ? (_ur ? 'ابھی تک کوئی بیک اپ نہیں' : 'No backup yet')
                      : _formattedTime(context, _lastBackup!)),
            ),
            const SizedBox(height: 16),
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

class _ImageInput extends StatelessWidget {
  const _ImageInput({
    required this.title,
    required this.image,
    required this.isUrdu,
    required this.onChoose,
    required this.onClear,
  });
  final String title;
  final Uint8List? image;
  final bool isUrdu;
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
                  label: Text(isUrdu ? 'تصویر منتخب کریں' : 'Choose image'),
                ),
                if (image != null)
                  TextButton(
                    onPressed: onClear,
                    child: Text(isUrdu ? 'ہٹائیں' : 'Remove'),
                  ),
              ],
            ),
            Text(
              isUrdu
                  ? 'تصویر · زیادہ سے زیادہ ۱ ایم بی'
                  : 'PNG/JPEG · max 1 MB',
            ),
          ],
        ),
      ),
    ),
  );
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
