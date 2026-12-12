import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class UdhaarContactActions extends StatelessWidget {
  const UdhaarContactActions({
    required this.name,
    required this.phone,
    required this.balancePaisa,
    required this.dueDate,
    required this.businessName,
    required this.isUrdu,
    this.isPayable = false,
    super.key,
  });

  final String name;
  final String? phone;
  final int balancePaisa;
  final DateTime? dueDate;
  final String businessName;
  final bool isUrdu;
  final bool isPayable;

  String _money() {
    final rupees = (balancePaisa.abs() ~/ 100).toString();
    final paisa = (balancePaisa.abs() % 100).toString().padLeft(2, '0');
    return '$rupees.$paisa';
  }

  String _date() {
    if (dueDate == null) return isUrdu ? 'تاریخ مقرر نہیں' : 'date not set';
    final localDate = dueDate!.toLocal();
    return '${localDate.day.toString().padLeft(2, '0')}/'
        '${localDate.month.toString().padLeft(2, '0')}/${localDate.year}';
  }

  String _whatsAppMessage() {
    final shop = businessName.trim().isEmpty
        ? (isUrdu ? 'دکان' : 'our shop')
        : businessName.trim();
    if (isUrdu) {
      return isPayable
          ? 'السلام علیکم $name صاحب، $shop کی طرف آپ کی ${_money()} روپے ادائیگی باقی ہے۔ ادائیگی کی تاریخ ${_date()} ہے۔ براہِ کرم رابطہ فرمائیں۔ شکریہ۔'
          : 'السلام علیکم $name صاحب، آپ کے ذمے ${_money()} روپے باقی ہیں۔ ادائیگی کی تاریخ ${_date()} ہے۔ براہِ کرم سہولت کے مطابق ادائیگی فرما دیں۔ شکریہ۔ $shop';
    }
    return isPayable
        ? 'Hello $name, $shop has an outstanding payment of Rs. ${_money()} due on ${_date()}. Please contact us to coordinate. Thank you.'
        : 'Hello $name, a balance of Rs. ${_money()} is outstanding, due on ${_date()}. Please arrange payment at your convenience. Thank you. $shop';
  }

  Future<void> _call(BuildContext context) async {
    final number = phone?.trim() ?? '';
    if (number.isEmpty) return;
    await _launchExternal(context, Uri(scheme: 'tel', path: number));
  }

  Future<void> _sms(BuildContext context) async {
    final number = phone?.trim() ?? '';
    if (number.isEmpty) return;
    await _launchExternal(
      context,
      Uri(
        scheme: 'sms',
        path: number,
        queryParameters: {'body': _whatsAppMessage()},
      ),
    );
  }

  Future<void> _whatsApp(BuildContext context) async {
    var number = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (number.startsWith('00')) number = number.substring(2);
    if (number.startsWith('0')) number = '92${number.substring(1)}';
    if (number.length == 10 && number.startsWith('3')) {
      number = '92$number';
    }
    if (number.isEmpty) return;
    final uri = Uri.https('wa.me', '/$number', {'text': _whatsAppMessage()});
    await _launchExternal(context, uri);
  }

  Future<void> _launchExternal(BuildContext context, Uri uri) async {
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) _showLaunchError(context);
    } on PlatformException {
      if (context.mounted) _showLaunchError(context);
    } on MissingPluginException {
      if (context.mounted) _showLaunchError(context);
    }
  }

  void _showLaunchError(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isUrdu
              ? 'رابطہ ایپ نہیں کھل سکی۔'
              : 'Could not open the contact app.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      OutlinedButton.icon(
        onPressed: (phone?.trim().isNotEmpty ?? false)
            ? () => _call(context)
            : null,
        icon: const Icon(Icons.call_outlined),
        label: Text(isUrdu ? 'کال کریں' : 'Call'),
      ),
      FilledButton.tonalIcon(
        onPressed: (phone?.trim().isNotEmpty ?? false)
            ? () => _sms(context)
            : null,
        icon: const Icon(Icons.sms_outlined),
        label: Text(isUrdu ? 'ایس ایم ایس' : 'SMS'),
      ),
      FilledButton.tonalIcon(
        onPressed: (phone?.trim().isNotEmpty ?? false)
            ? () => _whatsApp(context)
            : null,
        icon: const Icon(Icons.chat_outlined),
        label: Text(isUrdu ? 'واٹس ایپ یاددہانی' : 'WhatsApp reminder'),
      ),
    ],
  );
}
