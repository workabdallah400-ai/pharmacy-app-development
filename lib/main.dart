import 'package:flutter/material.dart';

void main() => runApp(const PharmacyApp());

class PharmacyApp extends StatelessWidget {
  const PharmacyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'صيدلية نُور',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Arial',
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff087f78)),
        scaffoldBackgroundColor: const Color(0xfff7faf9),
      ),
      home: const PosScreen(),
    );
  }
}

class Product {
  final String name;
  final String generic;
  final String category;
  final double price;
  final int stock;
  final String expiry;
  final Color color;
  const Product(this.name, this.generic, this.category, this.price, this.stock,
      this.expiry, this.color);
}

const products = [
  Product('بانادول إكسترا', 'باراسيتامول ٥٠٠ مجم', 'مسكنات', 68.5, 24, '٠٣ / ٢٠٢٧', Color(0xffd9f3ed)),
  Product('كونجستال', 'باراسيتامول + مضاد احتقان', 'البرد والإنفلونزا', 42, 8, '١١ / ٢٠٢٦', Color(0xffdcecf8)),
  Product('أوجمنتين ٦٢٥', 'أموكسيسيلين / كلافولانيك', 'مضادات حيوية', 126, 5, '٠٩ / ٢٠٢٦', Color(0xffffedc8)),
  Product('فولتارين إيمولجيل', 'ديكلوفيناك ١٪', 'مسكنات', 89, 31, '٠١ / ٢٠٢٨', Color(0xffeadcf5)),
  Product('فيتامين د٣', 'كوليكالسيفيرول ١٠٠٠ وحدة', 'فيتامينات', 115, 16, '٠٨ / ٢٠٢٧', Color(0xffffe6cf)),
  Product('أوميبرازول', 'أوميبرازول ٢٠ مجم', 'الجهاز الهضمي', 54, 42, '٠٥ / ٢٠٢٨', Color(0xffd8f1eb)),
];

String egp(double value) => '${value.toStringAsFixed(2)} ج.م';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final search = TextEditingController();
  final Map<Product, int> cart = {products[0]: 2, products[2]: 1};
  String category = 'الكل';
  double discount = 0;

  List<Product> get filtered => products.where((p) {
        final matchesText = '${p.name} ${p.generic}'.contains(search.text);
        return matchesText && (category == 'الكل' || p.category == category);
      }).toList();

  double get subtotal => cart.entries.fold(0, (sum, item) => sum + item.key.price * item.value);
  double get total => (subtotal - discount).clamp(0, double.infinity);

  void add(Product product) {
    if ((cart[product] ?? 0) >= product.stock) return;
    setState(() => cart[product] = (cart[product] ?? 0) + 1);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Row(children: [
          _sidebar(),
          Expanded(child: Column(children: [
            _topBar(),
            Expanded(child: Row(children: [
              Expanded(flex: 7, child: _catalog()),
              SizedBox(width: 370, child: _cart()),
            ])),
          ])),
        ]),
      ),
    );
  }

  Widget _sidebar() => Container(
        width: 245,
        color: const Color(0xff073f3d),
        padding: const EdgeInsets.fromLTRB(18, 28, 18, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Row(children: [
            CircleAvatar(radius: 20, backgroundColor: Color(0xffd8f1eb), child: Text('+', style: TextStyle(fontSize: 25, color: Color(0xff087f78), fontWeight: FontWeight.bold))),
            SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('صيدلية نُور', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)), Text('نظام الإدارة الذكي', style: TextStyle(color: Color(0xffa9c7c2), fontSize: 11))]),
          ]),
          const SizedBox(height: 30),
          _branch(),
          const SizedBox(height: 28),
          const Text('الرئيسية', style: TextStyle(color: Color(0xff88aaa5), fontSize: 12)),
          _nav(Icons.dashboard_outlined, 'لوحة التحكم'),
          _nav(Icons.inventory_2_outlined, 'المخزون', badge: '٣'),
          _nav(Icons.shopping_cart_outlined, 'نقطة البيع', selected: true),
          _nav(Icons.receipt_long_outlined, 'المبيعات والفواتير'),
          const SizedBox(height: 20),
          const Text('الإدارة', style: TextStyle(color: Color(0xff88aaa5), fontSize: 12)),
          _nav(Icons.assignment_outlined, 'التقارير'),
          _nav(Icons.person_outline, 'العملاء'),
          _nav(Icons.settings_outlined, 'الإعدادات'),
          const Spacer(),
          const Divider(color: Color(0xff326762)),
          _nav(Icons.help_outline, 'مركز الدعم'),
          const SizedBox(height: 12),
          const Row(children: [CircleAvatar(radius: 18, backgroundColor: Color(0xffd8f1eb), child: Text('أ', style: TextStyle(color: Color(0xff087f78), fontWeight: FontWeight.bold))), SizedBox(width: 9), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('أحمد محمد', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), Text('كاشير', style: TextStyle(color: Color(0xffa9c7c2), fontSize: 11))])]),
        ]),
      );

  Widget _branch() => Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: const Color(0xff155551), borderRadius: BorderRadius.circular(10)), child: const Row(children: [Icon(Icons.circle, size: 9, color: Color(0xff65d7a4)), SizedBox(width: 8), Expanded(child: Text('الفرع الرئيسي', style: TextStyle(color: Colors.white))), Icon(Icons.keyboard_arrow_down, color: Colors.white70)]));

  Widget _nav(IconData icon, String label, {bool selected = false, String? badge}) => Container(margin: const EdgeInsets.only(top: 7), decoration: BoxDecoration(color: selected ? const Color(0xff217b74) : Colors.transparent, borderRadius: BorderRadius.circular(9)), child: ListTile(dense: true, leading: Icon(icon, color: selected ? Colors.white : const Color(0xffa9c7c2), size: 20), title: Text(label, style: TextStyle(color: selected ? Colors.white : const Color(0xffc5d8d4), fontSize: 13, fontWeight: selected ? FontWeight.bold : FontWeight.normal)), trailing: badge == null ? null : CircleAvatar(radius: 11, backgroundColor: const Color(0xffd6a35b), child: Text(badge, style: const TextStyle(color: Colors.white, fontSize: 10))));

  Widget _topBar() => Container(padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20), decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xffe2eae7)))), child: Row(children: [const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('الأربعاء، ١٥ يناير ٢٠٢٥', style: TextStyle(color: Color(0xff78908b), fontSize: 12)), SizedBox(height: 4), Text('نقطة البيع  •  بيع سريع وآمن', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: Color(0xff173d3a)))]), const Spacer(), IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none)), const CircleAvatar(radius: 18, backgroundColor: Color(0xffd8f1eb), child: Text('أ', style: TextStyle(color: Color(0xff087f78), fontWeight: FontWeight.bold))), const SizedBox(width: 10), const Text('أحمد محمد\nالكاشير الحالي', style: TextStyle(fontSize: 12, height: 1.5))]);

  Widget _catalog() => Padding(padding: const EdgeInsets.all(25), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: search, onChanged: (_) => setState(() {}), decoration: InputDecoration(hintText: 'امسح الباركود أو ابحث عن اسم الدواء...', prefixIcon: const Icon(Icons.qr_code_scanner, color: Color(0xff087f78)), suffixIcon: const Icon(Icons.search), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none))),
        const SizedBox(height: 14),
        Row(children: [const Icon(Icons.circle, size: 9, color: Color(0xff55c88b)), const SizedBox(width: 6), const Text('قارئ الباركود متصل', style: TextStyle(color: Color(0xff56706c), fontSize: 12)), const Spacer(), Text('${filtered.length} أصناف متاحة', style: TextStyle(color: Colors.grey.shade600, fontSize: 12))]),
        const SizedBox(height: 18),
        SizedBox(height: 36, child: ListView(scrollDirection: Axis.horizontal, children: ['الكل', 'مسكنات', 'البرد والإنفلونزا', 'مضادات حيوية', 'فيتامينات', 'الجهاز الهضمي'].map((item) => Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: ChoiceChip(label: Text(item), selected: category == item, onSelected: (_) => setState(() => category = item))).toList())),
        const SizedBox(height: 18),
        Expanded(child: GridView.builder(gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 300, mainAxisExtent: 170, crossAxisSpacing: 14, mainAxisSpacing: 14), itemCount: filtered.length, itemBuilder: (_, i) => _productCard(filtered[i]))),
        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xfffff7e8), borderRadius: BorderRadius.circular(12)), child: const Row(children: [Icon(Icons.warning_amber_rounded, color: Color(0xffc88835)), SizedBox(width: 10), Expanded(child: Text('هناك ٣ أصناف ستنتهي صلاحيتها خلال ٩٠ يومًا.', style: TextStyle(color: Color(0xff735329), fontSize: 12))), Text('عرض التفاصيل ←', style: TextStyle(color: Color(0xff9b6c2b), fontWeight: FontWeight.bold, fontSize: 12))]))
      ]));

  Widget _productCard(Product p) => InkWell(onTap: () => add(p), borderRadius: BorderRadius.circular(14), child: Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xffe3ece9))), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Row(children: [Container(width: 52, height: 52, decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(10)), child: Center(child: Text(p.name.characters.first, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: Color(0xff266c67)))),), const Spacer(), CircleAvatar(radius: 13, backgroundColor: const Color(0xffeff8f5), child: Icon(Icons.add, size: 17, color: const Color(0xff087f78)))]), const SizedBox(height: 10), Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xff173d3a))), const SizedBox(height: 3), Text(p.generic, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)), const Spacer(), Row(children: [Text(egp(p.price), style: const TextStyle(color: Color(0xff087f78), fontWeight: FontWeight.bold)), const Spacer(), Text(p.stock <= 8 ? 'مخزون منخفض' : 'متوفر: ${p.stock}', style: TextStyle(color: p.stock <= 8 ? const Color(0xffc47c2f) : const Color(0xff6e8580), fontSize: 10))])])));

  Widget _cart() => Container(decoration: const BoxDecoration(color: Colors.white, border: Border(left: BorderSide(color: Color(0xffe2eae7)))), padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Row(children: [const Text('الفاتورة الحالية', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xff173d3a))), const Spacer(), TextButton.icon(onPressed: () => setState(cart.clear), icon: const Icon(Icons.delete_outline, size: 16), label: const Text('تفريغ'))]), const Text('رقم الفاتورة #INV-20250115-008', style: TextStyle(fontSize: 11, color: Colors.grey)), const SizedBox(height: 18), Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xfff3f8f6), borderRadius: BorderRadius.circular(10)), child: const Row(children: [Icon(Icons.person_outline, color: Color(0xff087f78)), SizedBox(width: 10), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('العميل', style: TextStyle(color: Colors.grey, fontSize: 11)), Text('عميل نقدي', style: TextStyle(fontWeight: FontWeight.bold))]), Spacer(), Icon(Icons.keyboard_arrow_down)])), const SizedBox(height: 12), Expanded(child: cart.isEmpty ? const Center(child: Text('الفاتورة فارغة')) : ListView(children: cart.entries.map(_cartItem).toList())), const Divider(), _summary(), const SizedBox(height: 12), FilledButton.icon(onPressed: cart.isEmpty ? null : () {}, icon: const Icon(Icons.account_balance_wallet_outlined), label: const Padding(padding: EdgeInsets.all(13), child: Text('الدفع وتأكيد الفاتورة', style: TextStyle(fontWeight: FontWeight.bold))), style: FilledButton.styleFrom(backgroundColor: const Color(0xff087f78), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))))]));

  Widget _cartItem(MapEntry<Product, int> entry) { final p = entry.key; final qty = entry.value; return Container(margin: const EdgeInsets.only(bottom: 13), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Container(width: 42, height: 42, decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(8)), child: Center(child: Text(p.name.characters.first, style: const TextStyle(fontWeight: FontWeight.bold)))), const SizedBox(width: 9), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)), Text(egp(p.price), style: const TextStyle(color: Colors.grey, fontSize: 10)), Row(children: [IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: () => setState(() => qty > 1 ? cart[p] = qty - 1 : cart.remove(p)), icon: const Icon(Icons.remove_circle_outline, size: 17)), Text('$qty', style: const TextStyle(fontWeight: FontWeight.bold)), IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: () => add(p), icon: const Icon(Icons.add_circle_outline, size: 17))])])), Text(egp(p.price * qty), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11))])); }

  Widget _summary() => Column(children: [Row(children: [const Text('المجموع الفرعي'), const Spacer(), Text(egp(subtotal), style: const TextStyle(fontWeight: FontWeight.bold))]), const SizedBox(height: 8), Row(children: [const Text('الخصم'), TextButton(onPressed: () => setState(() => discount = discount == 0 ? 10 : 0), child: Text(discount == 0 ? 'إضافة خصم +' : 'إزالة الخصم')), const Spacer(), Text('- ${egp(discount)}', style: const TextStyle(color: Color(0xffc47c2f)))]), const Divider(), Row(children: [const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), const Spacer(), Text(egp(total), style: const TextStyle(color: Color(0xff087f78), fontWeight: FontWeight.bold, fontSize: 20))])]);
}
