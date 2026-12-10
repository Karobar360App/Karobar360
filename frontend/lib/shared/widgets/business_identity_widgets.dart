import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/database/local_database.dart';

Map<String, dynamic> businessProfileDetails(LocalBusinessProfileData profile) {
  final decoded = jsonDecode(profile.preferencesJson);
  return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
}

Color businessBrandColor(LocalBusinessProfileData profile) =>
    Color(profile.brandColorArgb ?? 0xff047857);

class AutoBusinessLogo extends StatelessWidget {
  const AutoBusinessLogo({
    required this.name,
    required this.color,
    this.isUrdu = false,
    this.imageData,
    this.size = 58,
    super.key,
  });

  final String name;
  final Color color;
  final bool isUrdu;
  final Uint8List? imageData;
  final double size;

  String get _monogram {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final initials = words
        .take(2)
        .map((word) => String.fromCharCode(word.runes.first));
    final value = initials.join().toUpperCase();
    return value.isEmpty ? (isUrdu ? 'ک' : 'B') : value;
  }

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * 0.1),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size * 0.24),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.8),
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: 0.24),
          blurRadius: 12,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white.withValues(alpha: 0.48)),
        borderRadius: BorderRadius.circular(size * 0.16),
      ),
      child: Center(
        child: imageData == null
            ? Text(
                _monogram,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                ),
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(size * 0.13),
                child: Image.memory(
                  imageData!,
                  width: size * 0.72,
                  height: size * 0.72,
                  fit: BoxFit.cover,
                ),
              ),
      ),
    ),
  );
}

class VipBusinessHeader extends StatelessWidget {
  const VipBusinessHeader({
    required this.profile,
    this.isUrdu = false,
    this.compact = false,
    super.key,
  });

  final LocalBusinessProfileData profile;
  final bool isUrdu;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final details = businessProfileDetails(profile);
    final name = isUrdu && details['nameUrdu'] is String
        ? details['nameUrdu'] as String
        : profile.name;
    final tagline = details['tagline'] is String
        ? details['tagline'] as String
        : null;
    final color = businessBrandColor(profile);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AutoBusinessLogo(
          name: profile.name,
          color: color,
          isUrdu: isUrdu,
          imageData: profile.logoData,
          size: compact ? 40 : 58,
        ),
        SizedBox(width: compact ? 10 : 14),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    (compact
                            ? Theme.of(context).textTheme.titleMedium
                            : Theme.of(context).textTheme.titleLarge)
                        ?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.35,
                        ),
              ),
              if (!compact && tagline != null && tagline.isNotEmpty)
                Text(
                  tagline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class AutoBusinessStamp extends StatelessWidget {
  const AutoBusinessStamp({
    required this.profile,
    this.statusText = 'OFFICIAL STAMP',
    this.rectangular = false,
    super.key,
  });

  final LocalBusinessProfileData profile;
  final String statusText;
  final bool rectangular;

  @override
  Widget build(BuildContext context) {
    final details = businessProfileDetails(profile);
    final city = details['city'] is String
        ? details['city'] as String
        : profile.address ?? '';
    final phone = details['phone'] is String ? details['phone'] as String : '';
    final color = businessBrandColor(profile);
    final isUrdu = Localizations.localeOf(context).languageCode == 'ur';
    final displayedStatus = isUrdu && statusText == 'OFFICIAL STAMP'
        ? 'سرکاری مہر'
        : statusText;

    return Transform.rotate(
      angle: -0.035,
      child: Container(
        constraints: BoxConstraints(
          minWidth: rectangular ? 210 : 150,
          maxWidth: rectangular ? 300 : 180,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.035),
          border: Border.all(color: color.withValues(alpha: 0.78), width: 2),
          borderRadius: BorderRadius.circular(rectangular ? 7 : 100),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              profile.name.toUpperCase(),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              ),
            ),
            if (city.isNotEmpty || phone.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                [city, phone].where((value) => value.isNotEmpty).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontSize: 8),
              ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Container(height: 1, color: color.withValues(alpha: 0.45)),
            ),
            Text(
              displayedStatus.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
