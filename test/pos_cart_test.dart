import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/database/database_helper.dart';
import 'package:pharmacy_pos/features/pos/application/cart_notifier.dart';
import 'package:pharmacy_pos/features/pos/domain/cart_item.dart';
import 'package:pharmacy_pos/features/pos/domain/discount.dart';
import 'package:pharmacy_pos/features/pos/domain/pos_product.dart';

/// بانادول: العلبة = 2 شريط بسعر 66 ج.م ، الرصيد 10 شرائط
const panadol = PosProduct(
  id: 1,
  name: 'بانادول اكسترا',
  unitName: 'علبة',
  subUnitName: 'شريط',
  perUnit: 2,
  sellPricePiasters: 6600,
  allowSubUnitSale: true,
  sellableQuantity: 10,
);

void main() {
  group('Discount', () {
    test('النسبة تُحسب بنقاط الأساس وتُقرّب لأقرب قرش', () {
      expect(const Discount.percent(1000).applyTo(6600), 660); // 10%
      expect(const Discount.percent(1250).applyTo(999), 125); // 12.5% من 9.99
    });

    test('الخصم لا يتجاوز المبلغ الأصلي', () {
      expect(const Discount.amount(10000).applyTo(6600), 6600);
      expect(const Discount.percent(15000).applyTo(6600), 6600);
      expect(const Discount.none().applyTo(6600), 0);
    });
  });

  group('CartItem / CartState', () {
    test('سعر الشريط = سعر العلبة ÷ عدد الشرائط', () {
      const item = CartItem(product: panadol, quantity: 3, bySubUnit: true);
      expect(item.unitPricePiasters, 3300);
      expect(item.subQuantity, 3);
      expect(item.grossPiasters, 9900);
    });

    test('ترتيب الخصومات: الأصناف أولاً ثم الفاتورة', () {
      const state = CartState(
        items: [
          CartItem(
            product: panadol,
            quantity: 2,
            discount: Discount.amount(1200),
          ), // 132 − 12
        ],
        invoiceDiscount: Discount.percent(1000), // 10% من 120
      );
      expect(state.subtotalPiasters, 13200);
      expect(state.itemsDiscountPiasters, 1200);
      expect(state.invoiceDiscountPiasters, 1200);
      expect(state.totalPiasters, 10800);
    });
  });

  group('splitProportionally (توزيع على التشغيلات)', () {
    test('مجموع الأجزاء يساوي المبلغ بالضبط', () {
      final parts = DatabaseHelper.splitProportionally(1000, [1, 1, 1]);
      expect(parts, [333, 333, 334]);
      expect(parts.reduce((a, b) => a + b), 1000);
    });

    test('أوزان صفرية أو مبلغ صفري', () {
      expect(DatabaseHelper.splitProportionally(0, [3, 2]), [0, 0]);
      expect(DatabaseHelper.splitProportionally(500, []), isEmpty);
    });
  });

  group('CartNotifier', () {
    late ProviderContainer container;
    late CartNotifier cart;

    setUp(() {
      container = ProviderContainer();
      cart = container.read(cartProvider.notifier);
    });
    tearDown(() => container.dispose());

    test('إضافة نفس الصنف تزيد الكمية', () {
      expect(cart.addProduct(panadol), isNull);
      expect(cart.addProduct(panadol), isNull);
      final state = container.read(cartProvider);
      expect(state.items.single.quantity, 2);
      expect(state.totalPiasters, 13200);
    });

    test('منع تجاوز الرصيد مع احتساب سطري العلبة والشريط معاً', () {
      expect(cart.addProduct(panadol, quantity: 4), isNull); // 8 شرائط
      expect(
        cart.addProduct(panadol, bySubUnit: true, quantity: 2),
        isNull,
      ); // 10
      expect(cart.addProduct(panadol, bySubUnit: true), isNotNull); // 11 > 10
    });

    test('التحويل من علبة إلى شريط يحوّل الكمية', () {
      cart.addProduct(panadol, quantity: 2);
      final key = container.read(cartProvider).items.single.key;
      expect(cart.toggleUnit(key), isNull);
      final item = container.read(cartProvider).items.single;
      expect(item.bySubUnit, isTrue);
      expect(item.quantity, 4);
    });

    test('الكمية صفر تحذف الصنف', () {
      cart.addProduct(panadol);
      final key = container.read(cartProvider).items.single.key;
      cart.setQuantity(key, 0);
      expect(container.read(cartProvider).isEmpty, isTrue);
    });
  });
}
