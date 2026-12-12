import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

class DailyBarkatAyahCard extends StatefulWidget {
  const DailyBarkatAyahCard({
    required this.isUrdu,
    required this.showIslamicContent,
    required this.onHide,
    this.onShow,
    this.compact = false,
    super.key,
  });

  final bool isUrdu;
  final bool showIslamicContent;
  final VoidCallback onHide;
  final VoidCallback? onShow;

  /// Short calendar card with the daily ayah on the bottom.
  final bool compact;

  @override
  State<DailyBarkatAyahCard> createState() => _DailyBarkatAyahCardState();
}

class _DailyBarkatAyahCardState extends State<DailyBarkatAyahCard>
    with WidgetsBindingObserver {
  int _previewOffset = 0;
  Timer? _midnightTimer;
  DateTime _displayedDay = DateUtils.dateOnly(DateTime.now());

  int get _dailyIndex {
    final dayOfYear = _displayedDay
        .difference(DateTime(_displayedDay.year))
        .inDays;
    return dayOfYear % _dailyBarkatEntries.length;
  }

  int get _selectedIndex =>
      (_dailyIndex + _previewOffset) % _dailyBarkatEntries.length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    super.dispose();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextDay.difference(now), _refreshForToday);
  }

  void _refreshForToday() {
    if (!mounted) return;
    final today = DateUtils.dateOnly(DateTime.now());
    if (today != _displayedDay) {
      setState(() {
        _displayedDay = today;
        _previewOffset = 0;
      });
    }
    _scheduleMidnightRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshForToday();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) return _buildCompact(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isUrdu = widget.isUrdu;
        final showIslamicContent = widget.showIslamicContent;
        final entry = _dailyBarkatEntries[_selectedIndex];
        final wide = constraints.maxWidth >= 620;
        final calendar = _CalendarPanel(
          date: _displayedDay,
          isUrdu: isUrdu,
          showIslamicContent: showIslamicContent,
        );
        final barkat = _BarkatPanel(
          entry: entry,
          isUrdu: isUrdu,
          onNext: () => setState(
            () => _previewOffset =
                (_previewOffset + 1) % _dailyBarkatEntries.length,
          ),
        );

        return Stack(
          children: [
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: showIslamicContent
                    ? const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xff102f28),
                            Color(0xff174b3a),
                            Color(0xff102f28),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      )
                    : null,
                padding: const EdgeInsets.all(14),
                child: showIslamicContent
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(end: 42),
                        child: wide
                            ? SizedBox(
                                height: 108,
                                child: Row(
                                  children: [
                                    Expanded(flex: 4, child: calendar),
                                    const SizedBox(width: 14),
                                    Container(width: 1, color: Colors.white24),
                                    const SizedBox(width: 14),
                                    Expanded(flex: 8, child: barkat),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  calendar,
                                  const SizedBox(height: 10),
                                  const Divider(
                                    color: Colors.white24,
                                    height: 1,
                                  ),
                                  const SizedBox(height: 8),
                                  barkat,
                                ],
                              ),
                      )
                    : (widget.onShow == null
                          ? calendar
                          : Row(
                              children: [
                                Expanded(child: calendar),
                                const SizedBox(width: 8),
                                FilledButton.tonalIcon(
                                  onPressed: widget.onShow,
                                  icon: const Icon(Icons.visibility_outlined),
                                  label: Text(
                                    isUrdu ? 'آیت دکھائیں' : 'Show Daily Ayah',
                                  ),
                                ),
                              ],
                            )),
              ),
            ),
            if (showIslamicContent)
              PositionedDirectional(
                top: 2,
                end: 2,
                child: IconButton(
                  tooltip: isUrdu ? 'چھپائیں' : 'Hide',
                  onPressed: widget.onHide,
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white70,
                    backgroundColor: Colors.black.withValues(alpha: 0.12),
                  ),
                  icon: const Icon(Icons.visibility_off),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCompact(BuildContext context) {
    final isUrdu = widget.isUrdu;
    final showIslamicContent = widget.showIslamicContent;
    final entry = _dailyBarkatEntries[_selectedIndex];
    final date = _displayedDay;
    final hijri = _toHijri(date);
    final day = isUrdu
        ? _urduWeekdays[date.weekday - 1]
        : _weekdays[date.weekday - 1];
    final gregorian = isUrdu
        ? '${_urduDigits(date.day)} ${_urduGregorianMonths[date.month - 1]} ${_urduDigits(date.year)}'
        : '${date.day} ${_gregorianMonths[date.month - 1]} ${date.year}';
    final hijriDate = isUrdu
        ? '${_urduDigits(hijri.day)} ${_urduHijriMonths[hijri.month - 1]} ${_urduDigits(hijri.year)} ہجری'
        : '${hijri.day} ${_hijriMonths[hijri.month - 1]} ${hijri.year} AH';
    const gold = Color(0xffe6c77a);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xff102f28), Color(0xff174b3a)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 6, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$day, $gregorian',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (showIslamicContent)
                      Text(
                        hijriDate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: isUrdu
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: gold,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: showIslamicContent
                    ? (isUrdu ? 'چھپائیں' : 'Hide ayah')
                    : (isUrdu ? 'دکھائیں' : 'Show ayah'),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
                padding: EdgeInsets.zero,
                onPressed: showIslamicContent ? widget.onHide : widget.onShow,
                icon: Icon(
                  showIslamicContent
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: Colors.white70,
                  size: 19,
                ),
              ),
            ],
          ),
          if (showIslamicContent) ...[
            const SizedBox(height: 8),
            Container(height: 1, color: Colors.white24),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Column(
                      key: ValueKey(entry.arabic),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Directionality(
                          textDirection: TextDirection.rtl,
                          child: Text(
                            entry.arabic,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: Colors.white,
                                  fontFamily: 'NotoNaskhArabic',
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entry.urduTranslation,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.right,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: isUrdu ? 'اگلا' : 'Next',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 30,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(
                    () => _previewOffset =
                        (_previewOffset + 1) % _dailyBarkatEntries.length,
                  ),
                  icon: Icon(
                    isUrdu ? Icons.navigate_before : Icons.navigate_next,
                    color: gold,
                    size: 20,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CalendarPanel extends StatelessWidget {
  const _CalendarPanel({
    required this.date,
    required this.isUrdu,
    required this.showIslamicContent,
  });

  final DateTime date;
  final bool isUrdu;
  final bool showIslamicContent;

  @override
  Widget build(BuildContext context) {
    final hijri = _toHijri(date);
    final day = isUrdu
        ? _urduWeekdays[date.weekday - 1]
        : _weekdays[date.weekday - 1];
    final gregorian = isUrdu
        ? '${_urduDigits(date.day)} ${_urduGregorianMonths[date.month - 1]} ${_urduDigits(date.year)}'
        : '${date.day} ${_gregorianMonths[date.month - 1]} ${date.year}';
    final hijriDate = isUrdu
        ? '${_urduDigits(hijri.day)} ${_urduHijriMonths[hijri.month - 1]} ${_urduDigits(hijri.year)} ہجری'
        : '${hijri.day} ${_hijriMonths[hijri.month - 1]} ${hijri.year} AH';
    final dateColor = showIslamicContent
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          day,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: dateColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          gregorian,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textDirection: isUrdu ? TextDirection.rtl : TextDirection.ltr,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: dateColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        if (showIslamicContent)
          Text(
            hijriDate,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: isUrdu ? TextDirection.rtl : TextDirection.ltr,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xffe6c77a)),
          ),
      ],
    );
  }
}

class _BarkatPanel extends StatelessWidget {
  const _BarkatPanel({
    required this.entry,
    required this.isUrdu,
    required this.onNext,
  });

  final _DailyBarkatEntry entry;
  final bool isUrdu;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xffe6c77a);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome, color: gold, size: 18),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                isUrdu
                    ? 'روزانہ کی برکت، دعا اور اسمائے حسنیٰ'
                    : 'Daily Barkat, Dua & Asma-ul-Husna',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: gold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: isUrdu ? 'اگلا' : 'Next',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              padding: EdgeInsets.zero,
              onPressed: onNext,
              icon: Icon(
                isUrdu ? Icons.navigate_before : Icons.navigate_next,
                color: gold,
                size: 22,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Column(
            key: ValueKey(entry.arabic),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Directionality(
                textDirection: TextDirection.rtl,
                child: SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      entry.arabic,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontFamily: 'NotoNaskhArabic',
                        height: 1.35,
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                entry.urduTranslation,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HijriDate {
  const _HijriDate(this.day, this.month, this.year);

  final int day;
  final int month;
  final int year;
}

/// Weekday and Gregorian date, for example `Friday, 11 Dec 2026`.
String weekdayDateLabel(DateTime date, {required bool isUrdu}) {
  final day = isUrdu
      ? _urduWeekdays[date.weekday - 1]
      : _weekdays[date.weekday - 1];
  final gregorian = isUrdu
      ? '${_urduDigits(date.day)} ${_urduGregorianMonths[date.month - 1]} ${_urduDigits(date.year)}'
      : '${date.day} ${_gregorianMonths[date.month - 1]} ${date.year}';
  return '$day, $gregorian';
}

/// Hijri date, for example `1 Rajab 1448 AH`.
String hijriDateLabel(DateTime date, {required bool isUrdu}) {
  final hijri = _toHijri(date);
  return isUrdu
      ? '${_urduDigits(hijri.day)} ${_urduHijriMonths[hijri.month - 1]} ${_urduDigits(hijri.year)} ہجری'
      : '${hijri.day} ${_hijriMonths[hijri.month - 1]} ${hijri.year} AH';
}

/// Arabic text and Urdu meaning for the daily ayah.
({String arabic, String translation}) dailyAyahFor(DateTime date) {
  final day = DateUtils.dateOnly(date);
  final dayOfYear = day.difference(DateTime(day.year)).inDays;
  final entry = _dailyBarkatEntries[dayOfYear % _dailyBarkatEntries.length];
  return (arabic: entry.arabic, translation: entry.urduTranslation);
}

_HijriDate _toHijri(DateTime date) {
  final adjustment = (14 - date.month) ~/ 12;
  final year = date.year + 4800 - adjustment;
  final month = date.month + (12 * adjustment) - 3;
  final julianDay =
      date.day +
      ((153 * month + 2) ~/ 5) +
      (365 * year) +
      (year ~/ 4) -
      (year ~/ 100) +
      (year ~/ 400) -
      32045;
  final hijriYear = (30 * (julianDay - 1948440) + 10646) ~/ 10631;
  final firstOfYear = _islamicToJulianDay(hijriYear, 1, 1);
  final hijriMonth = math.min(
    12,
    ((julianDay - (29 + firstOfYear)) / 29.5).ceil() + 1,
  );
  final hijriDay =
      julianDay - _islamicToJulianDay(hijriYear, hijriMonth, 1) + 1;
  return _HijriDate(hijriDay, hijriMonth, hijriYear);
}

int _islamicToJulianDay(int year, int month, int day) =>
    day +
    (29.5 * (month - 1)).ceil() +
    (year - 1) * 354 +
    ((3 + 11 * year) ~/ 30) +
    1948440 -
    1;

String _urduDigits(int value) => value
    .toString()
    .replaceAll('0', '۰')
    .replaceAll('1', '۱')
    .replaceAll('2', '۲')
    .replaceAll('3', '۳')
    .replaceAll('4', '۴')
    .replaceAll('5', '۵')
    .replaceAll('6', '۶')
    .replaceAll('7', '۷')
    .replaceAll('8', '۸')
    .replaceAll('9', '۹');

class _DailyBarkatEntry {
  const _DailyBarkatEntry(this.arabic, this.urduTranslation);

  final String arabic;
  final String urduTranslation;
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _urduWeekdays = ['پیر', 'منگل', 'بدھ', 'جمعرات', 'جمعہ', 'ہفتہ', 'اتوار'];

const _gregorianMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _urduGregorianMonths = [
  'جنوری',
  'فروری',
  'مارچ',
  'اپریل',
  'مئی',
  'جون',
  'جولائی',
  'اگست',
  'ستمبر',
  'اکتوبر',
  'نومبر',
  'دسمبر',
];

const _hijriMonths = [
  'Muharram',
  'Safar',
  'Rabi al-Awwal',
  'Rabi al-Thani',
  'Jumada al-Awwal',
  'Jumada al-Thani',
  'Rajab',
  'Shaban',
  'Ramadan',
  'Shawwal',
  'Dhu al-Qadah',
  'Dhu al-Hijjah',
];

const _urduHijriMonths = [
  'محرم',
  'صفر',
  'ربیع الاول',
  'ربیع الثانی',
  'جمادی الاول',
  'جمادی الثانی',
  'رجب',
  'شعبان',
  'رمضان',
  'شوال',
  'ذوالقعدہ',
  'ذوالحجہ',
];

const _dailyBarkatEntries = <_DailyBarkatEntry>[
  _DailyBarkatEntry(
    'رَبِّ زِدْنِي عِلْمًا',
    'اے میرے رب، میرے علم میں اضافہ فرما۔',
  ),
  _DailyBarkatEntry(
    'إِنَّ اللَّهَ هُوَ الرَّزَّاقُ ذُو الْقُوَّةِ الْمَتِينُ',
    'بے شک اللہ ہی قوت والا، مضبوط رزق دینے والا ہے۔',
  ),
  _DailyBarkatEntry(
    'وَمَن يَتَّقِ اللَّهَ يَجْعَل لَّهُ مَخْرَجًا',
    'جو اللہ سے ڈرے، اللہ اس کے لیے نکلنے کا راستہ بنا دیتا ہے۔',
  ),
  _DailyBarkatEntry(
    'إِنَّ مَعَ الْعُسْرِ يُسْرًا',
    'بے شک ہر دشواری کے ساتھ آسانی ہے۔',
  ),
  _DailyBarkatEntry(
    'رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً',
    'اے ہمارے رب، ہمیں دنیا میں بھلائی عطا فرما۔',
  ),
  _DailyBarkatEntry(
    'فَاصْبِرْ إِنَّ وَعْدَ اللَّهِ حَقٌّ',
    'صبر کرو، بے شک اللہ کا وعدہ سچا ہے۔',
  ),
  _DailyBarkatEntry(
    'حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ',
    'ہمارے لیے اللہ کافی ہے، اور وہ بہترین کارساز ہے۔',
  ),
  _DailyBarkatEntry(
    'رَبِّ إِنِّي لِمَا أَنْزَلْتَ إِلَيَّ مِنْ خَيْرٍ فَقِيرٌ',
    'اے میرے رب، تو جو بھلائی بھی مجھ پر اتارے، میں اس کا محتاج ہوں۔',
  ),
  _DailyBarkatEntry(
    'اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا وَرِزْقًا طَيِّبًا وَعَمَلًا مُتَقَبَّلًا',
    'اے اللہ، نفع بخش علم، پاکیزہ رزق اور قبول ہونے والا عمل عطا فرما۔',
  ),
  _DailyBarkatEntry(
    'وَمَا تَوْفِيقِي إِلَّا بِاللَّهِ',
    'میری توفیق صرف اللہ ہی کی مدد سے ہے۔',
  ),
  _DailyBarkatEntry(
    'فَاذْكُرُونِي أَذْكُرْكُمْ',
    'تم مجھے یاد کرو، میں تمہیں یاد رکھوں گا۔',
  ),
  _DailyBarkatEntry(
    'وَاشْكُرُوا لِي وَلَا تَكْفُرُونِ',
    'میرا شکر ادا کرو اور ناشکری نہ کرو۔',
  ),
  _DailyBarkatEntry(
    'إِنَّ اللَّهَ مَعَ الصَّابِرِينَ',
    'بے شک اللہ صبر کرنے والوں کے ساتھ ہے۔',
  ),
  _DailyBarkatEntry(
    'إِنَّ اللَّهَ يُحِبُّ الْمُتَوَكِّلِينَ',
    'بے شک اللہ بھروسا کرنے والوں سے محبت کرتا ہے۔',
  ),
  _DailyBarkatEntry(
    'وَعَلَى اللَّهِ فَتَوَكَّلُوا إِن كُنتُم مُّؤْمِنِينَ',
    'اگر تم ایمان والے ہو تو اللہ ہی پر بھروسا رکھو۔',
  ),
  _DailyBarkatEntry(
    'رَبَّنَا أَفْرِغْ عَلَيْنَا صَبْرًا',
    'اے ہمارے رب، ہم پر صبر انڈیل دے۔',
  ),
  _DailyBarkatEntry(
    'لَا تَقْنَطُوا مِن رَّحْمَةِ اللَّهِ',
    'اللہ کی رحمت سے ناامید نہ ہو۔',
  ),
  _DailyBarkatEntry(
    'وَاللَّهُ خَيْرُ الرَّازِقِينَ',
    'اور اللہ سب سے بہتر رزق دینے والا ہے۔',
  ),
  _DailyBarkatEntry(
    'إِنَّ رَبِّي لَسَمِيعُ الدُّعَاءِ',
    'بے شک میرا رب دعا سننے والا ہے۔',
  ),
  _DailyBarkatEntry(
    'رَبِّ اشْرَحْ لِي صَدْرِي',
    'اے میرے رب، میرا سینہ کھول دے۔',
  ),
  _DailyBarkatEntry(
    'رَبِّ يَسِّرْ وَلَا تُعَسِّرْ',
    'اے میرے رب، آسانی فرما اور دشواری نہ فرما۔',
  ),
  _DailyBarkatEntry(
    'يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ',
    'اے زندہ و قائم رب، تیری رحمت سے مدد چاہتا ہوں۔',
  ),
  _DailyBarkatEntry(
    'اللَّهُمَّ بَارِكْ لَنَا فِيمَا رَزَقْتَنَا',
    'اے اللہ، جو رزق تو نے ہمیں دیا ہے اس میں برکت عطا فرما۔',
  ),
  _DailyBarkatEntry(
    'اللَّهُمَّ اكْفِنِي بِحَلَالِكَ عَنْ حَرَامِكَ',
    'اے اللہ، اپنے حلال کے ذریعے مجھے حرام سے بے نیاز فرما۔',
  ),
  _DailyBarkatEntry(
    'رَبَّنَا تَقَبَّلْ مِنَّا',
    'اے ہمارے رب، ہماری طرف سے قبول فرما۔',
  ),
  _DailyBarkatEntry(
    'إِنَّ اللَّهَ يُحِبُّ الْمُحْسِنِينَ',
    'بے شک اللہ نیکی کرنے والوں سے محبت کرتا ہے۔',
  ),
  _DailyBarkatEntry(
    'وَهُوَ خَيْرُ الرَّازِقِينَ',
    'اور وہ سب سے بہتر رزق دینے والا ہے۔',
  ),
  _DailyBarkatEntry(
    'إِنَّ اللَّهَ بَالِغُ أَمْرِهِ',
    'بے شک اللہ اپنا کام پورا کر کے رہتا ہے۔',
  ),
  _DailyBarkatEntry(
    'وَمَن يَتَوَكَّلْ عَلَى اللَّهِ فَهُوَ حَسْبُهُ',
    'جو اللہ پر بھروسا کرے، اللہ اس کے لیے کافی ہے۔',
  ),
  _DailyBarkatEntry(
    'رَبِّ اغْفِرْ وَارْحَمْ',
    'اے میرے رب، بخش دے اور رحم فرما۔',
  ),
  _DailyBarkatEntry('يَا رَزَّاقُ', 'اے بے شمار رزق دینے والے۔'),
  _DailyBarkatEntry('يَا فَتَّاحُ', 'اے برکت کے دروازے کھولنے والے۔'),
  _DailyBarkatEntry(
    'يَا رَحْمَٰنُ يَا رَحِيمُ',
    'اے بے حد رحم فرمانے والے، اے نہایت مہربان۔',
  ),
  _DailyBarkatEntry('يَا وَهَّابُ', 'اے بے حساب عطا کرنے والے۔'),
  _DailyBarkatEntry('يَا كَرِيمُ', 'اے بہت کرم فرمانے والے۔'),
  _DailyBarkatEntry('يَا لَطِيفُ', 'اے نہایت لطف فرمانے والے۔'),
  _DailyBarkatEntry('يَا غَنِيُّ', 'اے بے نیاز، سب کو بے نیاز کرنے والے۔'),
  _DailyBarkatEntry('يَا وَاسِعُ', 'اے وسیع رحمت اور عطا والے۔'),
  _DailyBarkatEntry('يَا شَكُورُ', 'اے تھوڑی نیکی کی بھی قدر فرمانے والے۔'),
  _DailyBarkatEntry('يَا بَرُّ', 'اے بہت احسان فرمانے والے۔'),
  _DailyBarkatEntry('يَا حَفِيظُ', 'اے حفاظت فرمانے والے۔'),
  _DailyBarkatEntry('يَا وَكِيلُ', 'اے بہترین کارساز۔'),
  _DailyBarkatEntry('يَا هَادِي', 'اے راہ دکھانے والے۔'),
  _DailyBarkatEntry('يَا سَلَامُ', 'اے سلامتی عطا فرمانے والے۔'),
];
