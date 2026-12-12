import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/database_providers.dart';
import '../core/database/local_database.dart';
import '../features/onboarding/welcome_landing_page.dart';
import '../features/settings/business_profile_repository.dart';

class BusinessStartupGate extends ConsumerWidget {
  const BusinessStartupGate({
    required this.isUrdu,
    required this.onToggleLanguage,
    required this.workspaceBuilder,
    super.key,
  });

  final bool isUrdu;
  final VoidCallback onToggleLanguage;
  final Widget Function(LocalBusinessProfileData profile) workspaceBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(dailySafetyBackupProvider, (previous, next) {
      next.whenOrNull(
        error: (_, _) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(
                content: Text(
                  isUrdu
                      ? 'روزانہ بیک اپ نہیں بن سکا۔'
                      : 'Could not create the daily backup. Try again later.',
                ),
              ),
            );
          });
        },
      );
    });

    ref.listen(activeBusinessProfileProvider, (previous, next) {
      next.whenData((profile) {
        if (profile != null &&
            ref.read(activeBusinessIdProvider) != profile.id) {
          ref.read(activeBusinessIdProvider.notifier).select(profile.id);
        }
      });
    });

    return ref
        .watch(activeBusinessProfileProvider)
        .when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  isUrdu
                      ? 'کاروبار کی تفصیل لوڈ نہیں ہو سکی۔ دوبارہ کوشش کریں۔'
                      : 'Could not load business details. Restart the app and try again.',
                ),
              ),
            ),
          ),
          data: (profile) {
            if (profile == null) {
              return WelcomeLandingPage(
                isUrdu: isUrdu,
                onToggleLanguage: onToggleLanguage,
              );
            }
            if (ref.watch(activeBusinessIdProvider) != profile.id) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  ref
                      .read(activeBusinessIdProvider.notifier)
                      .select(profile.id);
                }
              });
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            ref.watch(dailySafetyBackupProvider);
            if (BusinessProfileRepository.hasLocalPin(profile)) {
              return _BusinessPinScreen(
                key: ValueKey(profile.id),
                profile: profile,
                isUrdu: isUrdu,
                onToggleLanguage: onToggleLanguage,
                onVerified: () => markBusinessVerified(profile.id),
                verified: isBusinessVerified(profile.id),
                child: workspaceBuilder(profile),
              );
            }
            return workspaceBuilder(profile);
          },
        );
  }
}

final Set<String> _verifiedProfiles = <String>{};

/// Marks a workspace as unlocked for this app session. Registration calls this
/// so a new shop opens on the dashboard and never shows the PIN screen again.
void markBusinessVerified(String profileId) => _verifiedProfiles.add(profileId);

bool isBusinessVerified(String profileId) =>
    _verifiedProfiles.contains(profileId) ||
    BusinessProfileRepository.isSessionUnlocked(profileId);

class _BusinessPinScreen extends ConsumerStatefulWidget {
  const _BusinessPinScreen({
    required this.profile,
    required this.isUrdu,
    required this.onToggleLanguage,
    required this.onVerified,
    required this.verified,
    required this.child,
    super.key,
  });

  final LocalBusinessProfileData profile;
  final bool isUrdu;
  final VoidCallback onToggleLanguage;
  final VoidCallback onVerified;
  final bool verified;
  final Widget child;

  @override
  ConsumerState<_BusinessPinScreen> createState() => _BusinessPinScreenState();
}

class _BusinessPinScreenState extends ConsumerState<_BusinessPinScreen> {
  final _pin = TextEditingController();
  bool _checking = false;
  bool _unlocked = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final valid = await ref
          .read(businessProfileRepositoryProvider)
          .verifyPin(widget.profile, _pin.text);
      if (!mounted) return;
      if (valid) {
        widget.onVerified();
        setState(() => _unlocked = true);
        return;
      }
      setState(
        () => _error = widget.isUrdu
            ? 'پن یا پاس ورڈ درست نہیں۔ دوبارہ کوشش کریں۔'
            : 'Incorrect PIN/password. Try again.',
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.verified || _unlocked) return widget.child;
    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton(
            onPressed: widget.onToggleLanguage,
            child: Text(widget.isUrdu ? 'انگریزی' : 'اردو'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.profile.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _pin,
                  obscureText: true,
                  onSubmitted: (_) => _unlock(),
                  decoration: InputDecoration(
                    labelText: widget.isUrdu
                        ? 'مقامی پن یا پاس ورڈ'
                        : 'Local PIN/password',
                    errorText: _error,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _checking ? null : _unlock,
                  child: _checking
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          widget.isUrdu ? 'کاروبار کھولیں' : 'Unlock workspace',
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
