import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/pos/domain/cart_hold.dart';
import 'package:pharmacy_pos/features/pos/domain/cart_item.dart';
import 'package:pharmacy_pos/features/pos/domain/discount.dart';
import 'package:pharmacy_pos/features/pos/domain/pos_product.dart';

PosProduct product({int id = 7, String name = 'بانادول'}) => PosProduct(
  id: id,
  name: name,
  unitName: 'علبة',
  subUnitName: 'شريط',
  perUnit: 2,
  sellPricePiasters: 6600,
  sellableQuantity: 20,
  allowSubUnitSale: true,
);

void main() {
  group('ترميز سلة معلّقة', () {
    test('يعيد نفس البنود والخصومات بعد الفك', () {
      final items = [
        CartItem(
          product: product(),
          quantity: 2,
          discount: const Discount.amount(500),
        ),
        CartItem(
          product: product(id: 9, name: 'أسبرين'),
          quantity: 3,
          bySubUnit: true,
          discount: const Discount.percent(1000),
        ),
      ];

      final json = encodeCartItems(items);
      final lines = decodeCartItems(json);
      expect(lines, hasLength(2));

      expect(lines[0].productId, 7);
      expect(lines[0].quantity, 2);
      expect(lines[0].bySubUnit, isFalse);
      expect(lines[0].discount.type, DiscountType.amount);
      expect(lines[0].discount.value, 500);

      expect(lines[1].productId, 9);
      expect(lines[1].quantity, 3);
      expect(lines[1].bySubUnit, isTrue);
      expect(lines[1].discount.type, DiscountType.percent);
      expect(lines[1].discount.value, 1000);
    });

    test('سلة فارغة ← JSON فارغ وفك يعيد قائمة فارغة', () {
      final json = encodeCartItems(const []);
      expect(decodeCartItems(json), isEmpty);
    });

    test('المحتوى التالف أو الغريب لا يرمي', () {
      expect(decodeCartItems('ليس JSON'), isEmpty);
      expect(decodeCartItems('{"a":1}'), isEmpty);
      expect(decodeCartItems('[1, 2, "x"]'), isEmpty);
      expect(decodeCartItems('[]'), isEmpty);
    });

    test('نوع خصم غير معروف يُقرأ كمبلغ بصفر', () {
      final lines = decodeCartItems(
        '[{"product_id": 3, "quantity": 1, "by_sub_unit": true, '
        '"discount_type": "???", "discount_value": 200}]',
      );
      expect(lines, hasLength(1));
      expect(lines.single.discount.type, DiscountType.amount);
      expect(lines.single.discount.value, 200);
    });
  });

  group('HeldCart', () {
    test('يقرأ الصف ويكشف بنوده', () {
      final cart = HeldCart.fromRow({
        'id': 4,
        'label': 'فاتورة أحمد',
        'customer_name': 'أحمد',
        'items_json':
            '[{"product_id": 2, "quantity": 1, "by_sub_unit": false, '
            '"discount_type": "amount", "discount_value": 0}]',
        'total_piasters': 6600,
        'item_count': 1,
        'created_at': '2026-01-01 10:00:00',
      });
      expect(cart.id, 4);
      expect(cart.label, 'فاتورة أحمد');
      expect(cart.customerName, 'أحمد');
      expect(cart.totalPiasters, 6600);
      expect(cart.lines, hasLength(1));
      expect(cart.lines.single.productId, 2);
    });

    test('صف ناقص أو JSON تالف لا يرمي', () {
      final cart = HeldCart.fromRow({'id': 1, 'items_json': 'x'});
      expect(cart.lines, isEmpty);
      expect(cart.label, '');
      expect(cart.totalPiasters, 0);
    });
  });
}
