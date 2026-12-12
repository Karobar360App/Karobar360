import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/database_providers.dart';
import '../settings/business_onboarding_screen.dart';
import '../../features/settings/business_profile_repository.dart';

/// The VIP welcome landing page shown before a business workspace is
/// registered. Shopkeepers either register a new business or unlock an
/// existing local workspace.
class WelcomeLandingPage extends ConsumerWidget {
  const WelcomeLandingPage({
    required this.isUrdu,
    required this.onToggleLanguage,
    super.key,
  });

  final bool isUrdu;
  final VoidCallback onToggleLanguage;

  static const Color _emerald = Color(0xFF10B981);
  static const Color _gold = Color(0xFFF59E0B);
  static const Color _ivory = Color(0xFF0B111E);
  static const Color _ink = Color(0xFFF1F5F9);
  static const Color _muted = Color(0xFF94A3B8);

  String get _registerLabel =>
      isUrdu ? 'اپنا کاروبار رجسٹر کریں' : 'Register Your Business';

  String get _unlockLabel =>
      isUrdu ? 'موجودہ کاروبار کھولیں' : 'Unlock Existing Business';

  String get _installLabel =>
      isUrdu ? 'فون پر انسٹال کریں' : 'Install on Phone';

  String get _installSubtitle =>
      isUrdu ? '(پلے سٹور یا APK ہشدار بغیر)' : '(No Play Store / APK Warning)';

  String get _headline => isUrdu
      ? 'Karobar360 · مکمل آف لائن کاروبار اور اکاؤنٹنگ سوٹ'
      : 'Karobar360 — Complete Offline Business & Accounting Suite';

  String get _subhead => isUrdu
      ? 'اپنی دکان مکمل آف لائن چلائیں · فروخت، ادھار کھاتہ اور مہر کی بلیں'
      : 'Run your shop entirely offline: sales, udhaar, inventory and stamped invoices.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(businessProfilesProvider);
    final hasExisting = profiles.hasValue && profiles.value!.isNotEmpty;

    return Material(
      color: _ivory,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 560;
            return Scaffold(
              backgroundColor: _ivory,
              body: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: narrow ? double.infinity : 720,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.topEnd,
                          child: TextButton.icon(
                            onPressed: onToggleLanguage,
                            icon: const Icon(Icons.translate, size: 18),
                            label: Text(isUrdu ? 'English' : 'اردو'),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            color: _emerald,
                            shape: BoxShape.circle,
                            border: Border.all(color: _gold, width: 3),
                            boxShadow: const [],
                          ),
                          child: const Center(
                            child: Text(
                              'K360',
                              style: TextStyle(
                                color: Color(0xffD4AF37),
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Karobar360',
                          style: TextStyle(
                            color: _emerald,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _headline,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _subhead,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: _muted, height: 1.5),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 40),
                        _TrustHighlight(
                          icon: Icons.security,
                          label: isUrdu
                              ? '۱۰۰٪ آف لائن اور نجی'
                              : '100% Offline & Private',
                        ),
                        const SizedBox(height: 16),
                        _TrustHighlight(
                          icon: Icons.fingerprint,
                          label: isUrdu
                              ? 'فنگر پرنٹ، فیس لاک اور پاس ورڈ سے محفوظ'
                              : 'Fingerprint, Face Lock & Password Protected',
                        ),
                        const SizedBox(height: 16),
                        _TrustHighlight(
                          icon: Icons.point_of_sale,
                          label: isUrdu
                              ? '۳ سیکنڈ کی کیش پی آو ایس، ادھار کھاتہ اور مہر پی ڈی ایف'
                              : '3-Second Cash POS, Udhaar Khata & Stamp PDFs',
                        ),
                        const SizedBox(height: 40),
                        FilledButton.icon(
                          key: const Key('welcome-register-business'),
                          onPressed: () =>
                              // Push, do not replace: the startup gate stays
                              // under this route, so a successful save can
                              // return straight to the new dashboard.
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => BusinessOnboardingScreen(
                                    isUrdu: isUrdu,
                                    isInitial: true,
                                  ),
                                ),
                              ),
                          style: FilledButton.styleFrom(
                            backgroundColor: _emerald,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: const Icon(Icons.storefront_outlined),
                          label: Text(
                            _registerLabel,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (hasExisting) ...[
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            key: const Key('welcome-unlock-existing'),
                            onPressed: () {
                              final profile = profiles.value!.first;
                              ref
                                  .read(activeBusinessIdProvider.notifier)
                                  .select(profile.id);
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _emerald,
                              side: const BorderSide(color: _emerald),
                              minimumSize: const Size.fromHeight(52),
                            ),
                            icon: const Icon(Icons.lock_open_outlined),
                            label: Text(
                              _unlockLabel,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          key: const Key('welcome-install-on-phone'),
                          onPressed: () => _showInstallGuide(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _emerald,
                            side: const BorderSide(color: _emerald),
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: const Icon(Icons.download_for_offline_outlined),
                          label: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _installLabel,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _installSubtitle,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 36),
                        Text(
                          isUrdu
                              ? '۱۰۰٪ آف لائن اور نجی · آپ کا ڈیٹا صرف اسی ڈیوائس پر رہتا ہے'
                              : '100% offline and private. Your data stays on this device.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: _muted, height: 1.4),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showInstallGuide(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          isUrdu
              ? 'کاربور360 فون پر انسٹال کریں'
              : 'Install Karobar360 on Phone',
        ),
        content: SingleChildScrollView(
          child: ListBody(
            children: [
              _installStep(
                context: context,
                icon: Icons.android,
                label: isUrdu
                    ? 'اینڈروئیڈ (کرم): مینو ⋮ دبائیں → "ہوم اسکرین پر شامل کریں" یا "ایپ انسٹال کریں"۔ ایک ٹیک — پلے سٹور کی ضرورت نہیں۔'
                    : 'Android (Chrome): Tap ⋮ → "Add to Home Screen" / "Install App". One tap — no Play Store.',
              ),
              const SizedBox(height: 10),
              _installStep(
                context: context,
                icon: Icons.apple,
                label: isUrdu
                    ? 'آئی فون (سافاری): شیئر (↑) دبائیں → "ہوم اسکرین پر شامل کریں"۔'
                    : 'iPhone (Safari): Tap Share (↑) → "Add to Home Screen".',
              ),
              const SizedBox(height: 18),
              Text(
                isUrdu ? 'مستقیم ڈاؤن لوڈز' : 'Direct downloads',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 6),
              _downloadLink(
                label: isUrdu ? 'ونڈوز ڈیسک ٹاپ زیپ' : 'Windows Desktop ZIP',
                url: 'https://karobar360.app/windows',
              ),
              _downloadLink(
                label: isUrdu ? 'اینڈروئیڈ APK' : 'Android APK',
                url: 'https://karobar360.app/android',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _installStep({
    required BuildContext context,
    required IconData icon,
    required String label,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _emerald, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: _ink, height: 1.4),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _downloadLink({required String label, required String url}) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.link, size: 18),
      title: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Text(
        url,
        style: const TextStyle(fontSize: 12, color: Colors.blue),
      ),
      onTap: () async {
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
    );
  }
}

class _TrustHighlight extends StatelessWidget {
  const _TrustHighlight({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF10B981);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFFF1F5F9),
            ),
            softWrap: true,
          ),
        ),
      ],
    );
  }
}
