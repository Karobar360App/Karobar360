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
  _IconChoice(
    'pos',
    Icons.point_of_sale_outlined,
    'cash counter shop نقد دکان',
    'grocery',
  ),
  _IconChoice(
    'price-tag',
    Icons.local_offer_outlined,
    'price tag offer discount رعایت قیمت',
    'grocery',
  ),
  _IconChoice(
    'loyalty',
    Icons.loyalty_outlined,
    'loyalty reward customer وفاداری',
    'grocery',
  ),
  _IconChoice(
    'price-check',
    Icons.price_check_outlined,
    'price check rate قیمت ریٹ',
    'grocery',
  ),
  _IconChoice(
    'discount',
    Icons.discount_outlined,
    'discount sale رعایت سیل',
    'grocery',
  ),
  _IconChoice(
    'smartphone',
    Icons.smartphone,
    'smartphone mobile phone موبائل فون',
    'electronics',
  ),
  _IconChoice(
    'tablet',
    Icons.tablet_mac,
    'tablet ipad device ٹیبلیٹ',
    'electronics',
  ),
  _IconChoice(
    'laptop',
    Icons.laptop_mac,
    'laptop computer notebook لیپ ٹاپ',
    'electronics',
  ),
  _IconChoice(
    'desktop',
    Icons.desktop_windows_outlined,
    'desktop pc computer کمپیوٹر',
    'electronics',
  ),
  _IconChoice(
    'memory',
    Icons.memory_outlined,
    'memory chip ram electronics میموری',
    'electronics',
  ),
  _IconChoice(
    'cable',
    Icons.cable_outlined,
    'cable wire charger تار کیبل',
    'electronics',
  ),
  _IconChoice(
    'power',
    Icons.power_outlined,
    'power adapter plug بجلی اڈاپٹر',
    'electronics',
  ),
  _IconChoice(
    'battery',
    Icons.battery_charging_full_outlined,
    'battery cell charging بیٹری چارج',
    'electronics',
  ),
  _IconChoice(
    'headphones',
    Icons.headphones_outlined,
    'headphones headset audio ہیڈفون',
    'electronics',
  ),
  _IconChoice(
    'speaker',
    Icons.speaker_outlined,
    'speaker sound audio اسپیکر',
    'electronics',
  ),
  _IconChoice(
    'router',
    Icons.router_outlined,
    'router internet wifi روٹر انٹرنیٹ',
    'electronics',
  ),
  _IconChoice(
    'wifi',
    Icons.wifi_outlined,
    'wifi internet network وائی فائی',
    'electronics',
  ),
  _IconChoice(
    'toolbox',
    Icons.build_outlined,
    'tool toolbox repair اوزار مرمت',
    'hardware',
  ),
  _IconChoice(
    'repair',
    Icons.build_circle_outlined,
    'repair fixing mechanic مرمت مکینک',
    'hardware',
  ),
  _IconChoice(
    'construction',
    Icons.construction,
    'construction building tools تعمیر',
    'hardware',
  ),
  _IconChoice(
    'plumbing',
    Icons.plumbing,
    'plumbing pipe water پلمبنگ پائپ',
    'hardware',
  ),
  _IconChoice(
    'scissors',
    Icons.content_cut,
    'scissors tailoring cut سلائی قینچی',
    'clothing',
  ),
  _IconChoice(
    'salon',
    Icons.spa,
    'salon spa beauty hair سیلون خوبصورتی',
    'clothing',
  ),
  _IconChoice('face', Icons.face, 'face makeup beauty چہرہ میک اپ', 'clothing'),
  _IconChoice(
    'wellness',
    Icons.self_improvement,
    'wellness yoga service خدمات',
    'clothing',
  ),
  _IconChoice(
    'chair',
    Icons.chair_alt,
    'chair furniture salon کرسی فرنیچر',
    'neutral',
  ),
  _IconChoice(
    'dry-cleaning',
    Icons.dry_cleaning,
    'dry cleaning laundry دھلائی',
    'clothing',
  ),
  _IconChoice(
    'fashion',
    Icons.style,
    'fashion style garments فیشن لباس',
    'clothing',
  ),
  _IconChoice('iron', Icons.iron, 'iron press tailoring استری', 'clothing'),
  _IconChoice(
    'laundry',
    Icons.local_laundry_service,
    'laundry washing دھوبی کپڑے',
    'clothing',
  ),
  _IconChoice(
    'pills',
    Icons.medication,
    'pills medicine tablet دوا گولی',
    'medicine',
  ),
  _IconChoice(
    'vaccine',
    Icons.vaccines,
    'vaccine injection pharmacy ویکسین ٹیکہ',
    'medicine',
  ),
  _IconChoice(
    'healing',
    Icons.healing,
    'medical health clinic علاج صحت',
    'medicine',
  ),
  _IconChoice(
    'heart-monitor',
    Icons.monitor_heart,
    'heart monitor clinic دل مانیٹر',
    'medicine',
  ),
  _IconChoice(
    'hospital',
    Icons.local_hospital,
    'hospital clinic doctor ہسپتال ڈاکٹر',
    'medicine',
  ),
  _IconChoice(
    'health',
    Icons.health_and_safety,
    'health safety clinic صحت حفاظت',
    'medicine',
  ),
  _IconChoice(
    'emergency',
    Icons.emergency,
    'emergency first aid طبی امداد',
    'medicine',
  ),
  _IconChoice(
    'restaurant',
    Icons.restaurant,
    'restaurant food kitchen کھانا ریسٹورنٹ',
    'bakery',
  ),
  _IconChoice(
    'lunch',
    Icons.lunch_dining,
    'lunch meal food دوپہر کا کھانا',
    'bakery',
  ),
  _IconChoice('pizza', Icons.local_pizza, 'pizza food پیزا', 'bakery'),
  _IconChoice('cafe', Icons.local_cafe, 'cafe coffee tea کیفے کافی', 'tea'),
  _IconChoice('rice-bowl', Icons.rice_bowl, 'rice meal chawal چاول', 'grain'),
  _IconChoice(
    'noodles',
    Icons.ramen_dining,
    'noodles ramen کھانا نوڈلز',
    'bakery',
  ),
  _IconChoice('egg', Icons.egg, 'egg poultry انڈا مرغی', 'dairy'),
  _IconChoice(
    'kitchen',
    Icons.kitchen,
    'kitchen cooking باورچی خانہ',
    'neutral',
  ),
  _IconChoice('soup', Icons.soup_kitchen, 'soup meal food سوپ', 'bakery'),
  _IconChoice(
    'fast-food',
    Icons.fastfood,
    'fast food burger فاسٹ فوڈ',
    'bakery',
  ),
  _IconChoice(
    'ice-cream',
    Icons.icecream,
    'ice cream dessert آئس کریم',
    'bakery',
  ),
  _IconChoice('cake', Icons.cake, 'cake bakery dessert کیک بیکری', 'bakery'),
  _IconChoice(
    'drink',
    Icons.local_drink,
    'drink juice beverage مشروب جوس',
    'dairy',
  ),
  _IconChoice(
    'car-repair',
    Icons.car_repair,
    'car repair garage گاڑی مرمت',
    'auto',
  ),
  _IconChoice('car', Icons.directions_car, 'car auto vehicle گاڑی کار', 'auto'),
  _IconChoice(
    'motorcycle',
    Icons.two_wheeler,
    'motorcycle bike موٹر سائیکل بائیک',
    'auto',
  ),
  _IconChoice(
    'fuel',
    Icons.local_gas_station,
    'fuel petrol diesel پٹرول ڈیزل',
    'auto',
  ),
  _IconChoice(
    'electric-car',
    Icons.electric_car,
    'electric vehicle car برقی گاڑی',
    'auto',
  ),
  _IconChoice(
    'diamond',
    Icons.diamond,
    'diamond jewellery gold زیور ہیرا سونا',
    'grain',
  ),
  _IconChoice(
    'watch',
    Icons.watch,
    'watch time wristwatch گھڑی',
    'electronics',
  ),
  _IconChoice(
    'manufacturing',
    Icons.precision_manufacturing,
    'manufacturing factory صنعت',
    'hardware',
  ),
  _IconChoice(
    'factory',
    Icons.factory,
    'factory industry iron فیکٹری لوہا',
    'hardware',
  ),
  _IconChoice(
    'engineering',
    Icons.engineering,
    'engineering mechanic انجینئرنگ',
    'hardware',
  ),
  _IconChoice(
    'architecture',
    Icons.architecture,
    'architecture design نقشہ ڈیزائن',
    'hardware',
  ),
  _IconChoice(
    'paint',
    Icons.format_paint,
    'paint color brush رنگ پینٹ',
    'hardware',
  ),
  _IconChoice(
    'electrical',
    Icons.electrical_services,
    'electrical electrician بجلی الیکٹریشن',
    'electronics',
  ),
  _IconChoice(
    'bulb',
    Icons.lightbulb_outline,
    'light bulb lamp بلب روشنی',
    'electronics',
  ),
  _IconChoice(
    'solar',
    Icons.solar_power,
    'solar panel energy شمسی سولر',
    'electronics',
  ),
  _IconChoice('window', Icons.window, 'window glass شیشہ کھڑکی', 'hardware'),
  _IconChoice('fence', Icons.fence, 'fence boundary iron باڑ لوہا', 'hardware'),
  _IconChoice(
    'roofing',
    Icons.roofing,
    'roof construction چھت تعمیر',
    'hardware',
  ),
  _IconChoice('grass', Icons.grass, 'grass garden lawn گھاس باغ', 'produce'),
  _IconChoice(
    'yard',
    Icons.yard,
    'garden plants gardening باغ پودے',
    'produce',
  ),
  _IconChoice('park', Icons.park, 'tree plants gardening درخت پودے', 'produce'),
  _IconChoice(
    'agriculture',
    Icons.agriculture,
    'agriculture farm farming زراعت کھیتی',
    'produce',
  ),
  _IconChoice('bed', Icons.bed, 'bed furniture mattress بستر گدا', 'neutral'),
  _IconChoice('desk', Icons.desk, 'desk office furniture میز', 'neutral'),
  _IconChoice(
    'dining-table',
    Icons.table_restaurant,
    'table dining furniture میز',
    'neutral',
  ),
  _IconChoice(
    'shopping-bag',
    Icons.shopping_bag,
    'shopping bag retail تھیلا خریداری',
    'grocery',
  ),
  _IconChoice(
    'luggage',
    Icons.luggage,
    'luggage suitcase travel سامان',
    'neutral',
  ),
  _IconChoice(
    'backpack',
    Icons.backpack,
    'backpack school bag بستہ بیگ',
    'stationery',
  ),
  _IconChoice(
    'school',
    Icons.school,
    'school education stationery اسکول تعلیم',
    'stationery',
  ),
  _IconChoice(
    'book',
    Icons.menu_book,
    'book books stationery کتابیں',
    'stationery',
  ),
  _IconChoice(
    'printer',
    Icons.print,
    'printer printing receipt پرنٹر چھپائی',
    'stationery',
  ),
  _IconChoice(
    'shipping',
    Icons.local_shipping,
    'shipping truck delivery ٹرک ترسیل',
    'auto',
  ),
  _IconChoice(
    'delivery',
    Icons.delivery_dining,
    'delivery courier food ترسیل ڈلیوری',
    'auto',
  ),
  _IconChoice(
    'flight',
    Icons.flight,
    'flight airplane travel جہاز سفر',
    'auto',
  ),
  _IconChoice('train', Icons.train, 'train railway travel ریل گاڑی', 'auto'),
  _IconChoice(
    'boat',
    Icons.directions_boat,
    'boat marine ship کشتی جہاز',
    'auto',
  ),
  _IconChoice(
    'carpenter',
    Icons.carpenter,
    'carpenter wood furniture بڑھئی لکڑی',
    'hardware',
  ),
  _IconChoice('brush', Icons.brush, 'brush paint art برش رنگ', 'hardware'),
  _IconChoice(
    'palette',
    Icons.palette,
    'palette art color آرٹ رنگ',
    'clothing',
  ),
  _IconChoice(
    'camera',
    Icons.camera_alt,
    'camera photo photography کیمرہ تصویر',
    'electronics',
  ),
  _IconChoice(
    'music',
    Icons.music_note,
    'music instrument audio موسیقی',
    'electronics',
  ),
  _IconChoice(
    'fitness',
    Icons.fitness_center,
    'fitness gym sports ورزش جم',
    'neutral',
  ),
  _IconChoice(
    'theater',
    Icons.theater_comedy,
    'theater entertainment service تھیٹر',
    'neutral',
  ),
  _IconChoice(
    'hotel',
    Icons.hotel,
    'hotel lodging hospitality ہوٹل قیام',
    'neutral',
  ),
  _IconChoice(
    'soap',
    Icons.soap,
    'soap cleaning detergent صابن صفائی',
    'neutral',
  ),
  _IconChoice(
    'sanitizer',
    Icons.sanitizer,
    'sanitizer hygiene صفائی جراثیم کش',
    'medicine',
  ),
  _IconChoice('toys', Icons.toys, 'toys children kids کھلونے بچے', 'neutral'),
  _IconChoice(
    'celebration',
    Icons.celebration,
    'celebration party decoration تقریب',
    'neutral',
  ),
  _IconChoice(
    'gift-card',
    Icons.card_giftcard,
    'gift card present تحفہ کارڈ',
    'neutral',
  ),
  _IconChoice(
    'currency',
    Icons.currency_exchange,
    'currency exchange money کرنسی تبادلہ',
    'grocery',
  ),
  _IconChoice(
    'payments',
    Icons.payments,
    'payments cash money ادائیگی نقد',
    'grocery',
  ),
  _IconChoice(
    'bank',
    Icons.account_balance,
    'bank finance account بینک کھاتہ',
    'grocery',
  ),
  _IconChoice(
    'receipt',
    Icons.receipt,
    'receipt bill invoice رسید بل',
    'grocery',
  ),
  _IconChoice(
    'account',
    Icons.account_box,
    'account customer profile اکاؤنٹ گاہک',
    'neutral',
  ),
  _IconChoice(
    'person',
    Icons.person,
    'person customer contact شخص گاہک',
    'neutral',
  ),
  _IconChoice(
    'business',
    Icons.business,
    'business office company کاروبار کمپنی',
    'neutral',
  ),
  _IconChoice(
    'badge',
    Icons.badge,
    'badge identification staff شناخت',
    'neutral',
  ),
  _IconChoice(
    'security',
    Icons.security,
    'security protection lock حفاظت',
    'neutral',
  ),
  _IconChoice(
    'calendar',
    Icons.calendar_month,
    'calendar date schedule کیلنڈر تاریخ',
    'neutral',
  ),
  _IconChoice(
    'event',
    Icons.event,
    'event booking appointment تقریب بکنگ',
    'neutral',
  ),
  _IconChoice(
    'history',
    Icons.history,
    'history activity سجل ریکارڈ',
    'neutral',
  ),
  _IconChoice(
    'service',
    Icons.all_inclusive,
    'service session unlimited خدمات سروس',
    'neutral',
  ),
  _IconChoice(
    'design',
    Icons.design_services,
    'design service tailoring ڈیزائن خدمات',
    'clothing',
  ),
  _IconChoice(
    'documents',
    Icons.content_paste,
    'documents form paperwork کاغذات فارم',
    'stationery',
  ),
  _IconChoice(
    'science',
    Icons.science,
    'science laboratory chemicals سائنس لیبارٹری',
    'medicine',
  ),
  _IconChoice(
    'biotech',
    Icons.biotech,
    'biotech laboratory clinic بائیوٹیک',
    'medicine',
  ),
  _IconChoice(
    'blood',
    Icons.bloodtype,
    'blood laboratory clinic خون',
    'medicine',
  ),
  _IconChoice('hearing', Icons.hearing, 'hearing audio aid سماعت', 'medicine'),
  _IconChoice(
    'visibility',
    Icons.visibility,
    'vision eye optics نظر آنکھ',
    'medicine',
  ),
  _IconChoice(
    'telephone',
    Icons.ring_volume,
    'telephone call phone ٹیلی فون',
    'electronics',
  ),
  _IconChoice(
    'gesture',
    Icons.gesture,
    'gesture tailoring craft دستکاری',
    'clothing',
  ),
  _IconChoice(
    'blender',
    Icons.blender,
    'blender kitchen appliance بلینڈر',
    'neutral',
  ),
  _IconChoice(
    'microwave',
    Icons.microwave,
    'microwave kitchen appliance مائیکروویو',
    'neutral',
  ),
  _IconChoice(
    'coffee-maker',
    Icons.coffee_maker,
    'coffee maker machine کافی مشین',
    'tea',
  ),
  _IconChoice(
    'flowers',
    Icons.local_florist,
    'flowers florist plants پھول گل فروش',
    'produce',
  ),
];
