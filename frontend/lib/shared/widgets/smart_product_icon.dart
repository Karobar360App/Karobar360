import 'package:flutter/material.dart';

class SmartProductIcon extends StatelessWidget {
  const SmartProductIcon({
    required this.name,
    this.category,
    this.iconName,
    this.size = 46,
    super.key,
  });

  final String name;
  final String? category;
  final String? iconName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final match = _iconFor(name, category, iconName);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: match.color.withValues(alpha: 0.13),
      foregroundColor: match.color,
      child: match.showInitial
          ? Text(
              name.trim().isEmpty
                  ? '□'
                  : String.fromCharCode(name.trim().runes.first),
              style: TextStyle(
                fontSize: size * 0.44,
                fontWeight: FontWeight.w700,
              ),
            )
          : Icon(match.icon, size: size * 0.52),
    );
  }

  static Future<String?> showPicker(
    BuildContext context, {
    required String productName,
    required bool isUrdu,
    String? category,
    String? selectedIcon,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _SmartProductIconPicker(
      productName: productName,
      isUrdu: isUrdu,
      category: category,
      selectedIcon: selectedIcon,
    ),
  );
}

class _SmartProductIconPicker extends StatefulWidget {
  const _SmartProductIconPicker({
    required this.productName,
    required this.isUrdu,
    this.category,
    this.selectedIcon,
  });

  final String productName;
  final bool isUrdu;
  final String? category;
  final String? selectedIcon;

  @override
  State<_SmartProductIconPicker> createState() =>
      _SmartProductIconPickerState();
}

class _SmartProductIconPickerState extends State<_SmartProductIconPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final results = _choices.where((choice) {
      return query.isEmpty ||
          choice.searchTerms.contains(query) ||
          choice.searchTerms.split(' ').any((term) => term.startsWith(query));
    }).toList();

    return AlertDialog(
      title: Text(
        widget.isUrdu ? 'سامان کی علامت منتخب کریں' : 'Choose product icon',
      ),
      content: SizedBox(
        width: 460,
        height: 440,
        child: Column(
          children: [
            Row(
              children: [
                SmartProductIcon(
                  name: widget.productName,
                  category: widget.category,
                  size: 38,
                ),
                const SizedBox(width: 8),
                Text(widget.isUrdu ? 'تجویز کردہ علامت' : 'Suggested icon'),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.isUrdu
                    ? 'علامت تلاش کریں: دودھ، تھیلا، فون، بوتل، اوزار'
                    : 'Search icons: milk, bag, phone, bottle, tool…',
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Text(
                        widget.isUrdu
                            ? 'کوئی علامت نہیں ملی'
                            : 'No matching icons',
                      ),
                    )
                  : GridView.builder(
                      itemCount: results.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            childAspectRatio: 1.15,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemBuilder: (context, index) {
                        final choice = results[index];
                        final selected = widget.selectedIcon == choice.name;
                        return Tooltip(
                          message: _choiceLabel(choice.name, widget.isUrdu),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.pop(context, choice.name),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: selected
                                    ? Theme.of(
                                        context,
                                      ).colorScheme.secondaryContainer
                                    : Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerHighest,
                                border: selected
                                    ? Border.all(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                choice.icon,
                                size: 30,
                                color: _palette[choice.categoryColor],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.isUrdu ? 'منسوخ' : 'Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: Text(
            widget.isUrdu ? 'خودکار علامت استعمال کریں' : 'Use automatic icon',
          ),
        ),
      ],
    );
  }
}

_IconMatch _iconFor(String name, String? category, String? iconName) {
  final custom = _choices
      .where((choice) => choice.name == iconName)
      .firstOrNull;
  if (custom != null) {
    return _IconMatch(custom.icon, _palette[custom.categoryColor]!);
  }

  final words = '${category ?? ''} $name'.toLowerCase();
  for (final rule in _rules) {
    if (rule.keywords.any(words.contains)) {
      return _IconMatch(rule.icon, _palette[rule.colorKey]!);
    }
  }
  return _IconMatch(Icons.inventory_2_outlined, _palette['neutral']!, true);
}

class _IconMatch {
  const _IconMatch(this.icon, this.color, [this.showInitial = false]);
  final IconData icon;
  final Color color;
  final bool showInitial;
}

String _choiceLabel(String name, bool isUrdu) {
  if (!isUrdu) return name;
  return switch (name) {
    'milk' => 'دودھ',
    'grain' => 'اناج',
    'oil' => 'تیل',
    'tea' => 'چائے',
    'medicine' => 'دوا',
    'phone' => 'فون',
    'computer' => 'کمپیوٹر',
    'clothing' => 'لباس',
    'hardware' => 'اوزار',
    'grocery' => 'کریانہ',
    'bakery' => 'بیکری',
    'meat' => 'گوشت',
    'produce' => 'پھل اور سبزیاں',
    'stationery' => 'لکھنے پڑھنے کا سامان',
    'auto' => 'گاڑی کے پرزے',
    'box' => 'ڈبہ',
    'cart' => 'خریداری کی ٹوکری',
    'home' => 'گھریلو سامان',
    'cleaning' => 'صفائی کا سامان',
    'baby' => 'بچوں کا سامان',
    'pet' => 'جانوروں کا سامان',
    'sports' => 'کھیل کا سامان',
    'gift' => 'تحفہ',
    'initial' => 'دوسری قسم',
    _ => 'سامان',
  };
}

class _IconChoice {
  const _IconChoice(this.name, this.icon, this.searchTerms, this.categoryColor);
  final String name;
  final IconData icon;
  final String searchTerms;
  final String categoryColor;
}

const _palette = <String, Color>{
  'dairy': Color(0xff2878b5),
  'grocery': Color(0xff4b8c55),
  'grain': Color(0xffb7791f),
  'oil': Color(0xffa87913),
  'tea': Color(0xff8a5638),
  'medicine': Color(0xffc24158),
  'electronics': Color(0xff6253a5),
  'clothing': Color(0xffb14d8a),
  'hardware': Color(0xff59636e),
  'bakery': Color(0xffba702f),
  'meat': Color(0xffb54745),
  'produce': Color(0xff48875a),
  'stationery': Color(0xff347e9f),
  'auto': Color(0xff49627d),
  'neutral': Color(0xff64748b),
};

final _rules = <({List<String> keywords, IconData icon, String colorKey})>[
  (
    keywords: [
      'milk',
      'doodh',
      'دودھ',
      'dairy',
      'ڈیری',
      'yogurt',
      'دہی',
      'lassi',
      'لسی',
    ],
    icon: Icons.water_drop_outlined,
    colorKey: 'dairy',
  ),
  (
    keywords: [
      'sugar',
      'cheeni',
      'چینی',
      'rice',
      'chawal',
      'چاول',
      'atta',
      'آٹا',
      'flour',
      'grain',
      'اناج',
    ],
    icon: Icons.grain,
    colorKey: 'grain',
  ),
  (
    keywords: ['oil', 'ghee', 'تیل', 'گھی', 'bottle'],
    icon: Icons.oil_barrel_outlined,
    colorKey: 'oil',
  ),
  (
    keywords: ['tea', 'chai', 'چائے', 'چای', 'coffee', 'کافی'],
    icon: Icons.coffee_outlined,
    colorKey: 'tea',
  ),
  (
    keywords: [
      'medicine',
      'dawai',
      'دوا',
      'دَوائی',
      'pharmacy',
      'tablet',
      'capsule',
    ],
    icon: Icons.medical_services_outlined,
    colorKey: 'medicine',
  ),
  (
    keywords: [
      'mobile',
      'phone',
      'electronics',
      'electronic',
      'موبائل',
      'فون',
      'چارجر',
      'computer',
      'laptop',
    ],
    icon: Icons.phone_android_outlined,
    colorKey: 'electronics',
  ),
  (
    keywords: [
      'cloth',
      'kapra',
      'کپڑا',
      'clothing',
      'fabric',
      'garment',
      'لباس',
    ],
    icon: Icons.checkroom_outlined,
    colorKey: 'clothing',
  ),
  (
    keywords: [
      'cement',
      'hardware',
      'tools',
      'tool',
      'سیمنٹ',
      'ہارڈویئر',
      'ہارڈ وئیر',
      'paint',
      'پینٹ',
    ],
    icon: Icons.handyman_outlined,
    colorKey: 'hardware',
  ),
  (
    keywords: [
      'grocery',
      'groceries',
      'kirana',
      'کریانہ',
      'general store',
      'bag',
      'shopping',
    ],
    icon: Icons.shopping_basket_outlined,
    colorKey: 'grocery',
  ),
  (
    keywords: [
      'bakery',
      'bread',
      'roti',
      'نان',
      'روٹی',
      'cake',
      'کیک',
      'biscuit',
      'بسکٹ',
    ],
    icon: Icons.bakery_dining_outlined,
    colorKey: 'bakery',
  ),
  (
    keywords: ['meat', 'chicken', 'گوشت', 'مرغی', 'beef', 'مٹن'],
    icon: Icons.set_meal_outlined,
    colorKey: 'meat',
  ),
  (
    keywords: [
      'fruit',
      'vegetable',
      'veg',
      'sabzi',
      'سبزی',
      'fruit',
      'پھل',
      'سبزیاں',
    ],
    icon: Icons.eco_outlined,
    colorKey: 'produce',
  ),
  (
    keywords: [
      'stationery',
      'pen',
      'notebook',
      'کتاب',
      'قلم',
      'school',
      'paper',
    ],
    icon: Icons.edit_note_outlined,
    colorKey: 'stationery',
  ),
  (
    keywords: [
      'auto parts',
      'car parts',
      'spare parts',
      'automotive',
      'گاڑی کے پرزے',
      'آٹو پارٹس',
      'tyre',
      'tire',
    ],
    icon: Icons.tire_repair,
    colorKey: 'auto',
  ),
];

const _choices = <_IconChoice>[
  _IconChoice(
    'milk',
    Icons.water_drop_outlined,
    'milk doodh dairy bottle دودھ',
    'dairy',
  ),
  _IconChoice(
    'grain',
    Icons.grain,
    'rice chawal sugar atta flour grain چاول چینی آٹا',
    'grain',
  ),
  _IconChoice(
    'oil',
    Icons.oil_barrel_outlined,
    'oil ghee bottle cooking تیل گھی',
    'oil',
  ),
  _IconChoice('tea', Icons.coffee_outlined, 'tea chai coffee چائے کافی', 'tea'),
  _IconChoice(
    'medicine',
    Icons.medical_services_outlined,
    'medicine dawai pharmacy دوا',
    'medicine',
  ),
  _IconChoice(
    'phone',
    Icons.phone_android_outlined,
    'phone mobile electronics charger فون موبائل',
    'electronics',
  ),
  _IconChoice(
    'computer',
    Icons.computer_outlined,
    'computer laptop electronics',
    'electronics',
  ),
  _IconChoice(
    'clothing',
    Icons.checkroom_outlined,
    'clothes cloth kapra fabric کپڑا',
    'clothing',
  ),
  _IconChoice(
    'hardware',
    Icons.handyman_outlined,
    'tool tools hardware cement hammer ہتھوڑا',
    'hardware',
  ),
  _IconChoice(
    'grocery',
    Icons.shopping_basket_outlined,
    'grocery bag shopping kirana کریانہ',
    'grocery',
  ),
  _IconChoice(
    'bakery',
    Icons.bakery_dining_outlined,
    'bakery bread cake biscuit روٹی کیک',
    'bakery',
  ),
  _IconChoice(
    'meat',
    Icons.set_meal_outlined,
    'meat chicken fish گوشت مرغی مچھلی',
    'meat',
  ),
  _IconChoice(
    'produce',
    Icons.eco_outlined,
    'fruit vegetable veg sabzi پھل سبزی',
    'produce',
  ),
  _IconChoice(
    'stationery',
    Icons.edit_note_outlined,
    'stationery pen pencil book قلم کتاب',
    'stationery',
  ),
  _IconChoice(
    'auto',
    Icons.tire_repair,
    'auto parts car tyre tire گاڑی پرزے',
    'auto',
  ),
  _IconChoice(
    'box',
    Icons.inventory_2_outlined,
    'box product package carton ڈبہ سامان',
    'neutral',
  ),
  _IconChoice(
    'cart',
    Icons.shopping_cart_outlined,
    'cart basket store shopping',
    'grocery',
  ),
  _IconChoice(
    'home',
    Icons.home_outlined,
    'home household house گھر',
    'neutral',
  ),
  _IconChoice(
    'cleaning',
    Icons.cleaning_services_outlined,
    'cleaning soap detergent صفائی صابن',
    'neutral',
  ),
  _IconChoice(
    'baby',
    Icons.child_friendly_outlined,
    'baby child بچوں',
    'neutral',
  ),
  _IconChoice('pet', Icons.pets_outlined, 'pet animal جانور', 'neutral'),
  _IconChoice(
    'sports',
    Icons.sports_soccer_outlined,
    'sports ball کھیل',
    'neutral',
  ),
  _IconChoice('gift', Icons.redeem_outlined, 'gift present تحفہ', 'neutral'),
  _IconChoice(
    'initial',
    Icons.category_outlined,
    'other category initial box',
    'neutral',
  ),
];
