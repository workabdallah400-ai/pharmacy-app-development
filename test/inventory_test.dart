import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/features/inventory/application/inventory_actions.dart';
import 'package:pharmacy_pos/features/inventory/domain/inventory_models.dart';
import 'package:pharmacy_pos/features/inventory/domain/inventory_utils.dart';

void main() {
  group('الباركود EAN-13', () {
    test('حساب رقم التحقق لباركود مصري معروف', () {
      // 622 = بادئة مصر
      // (6+2+0+0+0+0) + 3×(2+1+0+0+0+1) = 8 + 12 = 20 ← رقم التحقق 0
      expect(InventoryUtils.ean13CheckDigit('622100000001'), 0);
      expect(InventoryUtils.isValidEan13('6221000000010'), isTrue);
      expect(InventoryUtils.isValidEan13('6221000000017'), isFalse);
      // 4006381333931 باركود EAN-13 مرجعي شائع
      expect(InventoryUtils.isValidEan13('4006381333931'), isTrue);
      expect(InventoryUtils.isValidEan13('12345'), isFalse);
    });

    test('الباركود الداخلي يبدأ بـ 200 وصالح دائماً', () {
      for (var i = 0; i < 50; i++) {
        final code = InventoryUtils.generateInternalBarcode();
        expect(code, startsWith('200'));
        expect(InventoryUtils.isValidEan13(code), isTrue);
      }
    });
  });

  group('الصلاحية (شهر/سنة)', () {
    test('آخر يوم في الشهر — بما فيها فبراير الكبيسة', () {
      expect(InventoryUtils.endOfMonth(2028, 2), DateTime(2028, 2, 29));
      expect(InventoryUtils.endOfMonth(2027, 2), DateTime(2027, 2, 28));
      expect(InventoryUtils.endOfMonth(2026, 12), DateTime(2026, 12, 31));
    });

    test('تحليل الصيغ المطبوعة على العبوات', () {
      expect(InventoryUtils.parseExpiry('03/2026'), DateTime(2026, 3, 31));
      expect(InventoryUtils.parseExpiry('3-27'), DateTime(2027, 3, 31));
      expect(InventoryUtils.parseExpiry('٠٦/٢٠٢٦'), DateTime(2026, 6, 30));
      expect(InventoryUtils.parseExpiry('13/2026'), isNull);
      expect(InventoryUtils.parseExpiry('abc'), isNull);
    });

    test('تصنيف حالة الصلاحية', () {
      expect(ExpiryStatus.of(-1), ExpiryStatus.expired);
      expect(ExpiryStatus.of(10), ExpiryStatus.critical);
      expect(ExpiryStatus.of(60), ExpiryStatus.near);
      expect(ExpiryStatus.of(200), ExpiryStatus.ok);
      expect(ExpiryStatus.of(100, nearDays: 120), ExpiryStatus.near);
    });
  });

  group('هامش الربح', () {
    test('بنقاط الأساس من سعر البيع', () {
      expect(
        InventoryUtils.marginBasisPoints(cost: 5280, price: 6600),
        2000,
      ); // 20%
      expect(InventoryUtils.marginBasisPoints(cost: 7000, price: 6600), -606);
      expect(InventoryUtils.marginBasisPoints(cost: 100, price: 0), 0);
    });
  });

  group('حالة الرصيد', () {
    InventoryItem item({int qty = 10, int reorder = 4, bool active = true}) =>
        InventoryItem(
          id: 1,
          name: 'صنف',
          unitId: 1,
          unitName: 'علبة',
          subUnitName: 'شريط',
          perUnit: 2,
          sellPricePiasters: 6600,
          sellableQuantity: qty,
          expiredQuantity: 0,
          activeBatches: 1,
          reorderLevel: reorder,
          isActive: active,
        );

    test('متوفر / منخفض / نفد / موقوف', () {
      expect(item().stockLevel, StockLevel.ok);
      expect(item(qty: 4).stockLevel, StockLevel.low);
      expect(item(qty: 0).stockLevel, StockLevel.out);
      expect(item(active: false).stockLevel, StockLevel.inactive);
    });

    test('عرض الكمية بالوحدتين', () {
      expect(item().formatQuantity(7), '3 علبة + 1 شريط');
    });
  });

  group('ProductDraft', () {
    test('بدون وحدة صغرى: العدد = 1 ولا بيع بالتجزئة', () {
      const draft = ProductDraft(
        name: ' شراب ',
        unitId: 7,
        perUnit: 5,
        sellPricePiasters: 7500,
        allowSubUnitSale: true,
      );
      final row = draft.toRow();
      expect(row['name'], 'شراب');
      expect(row['sub_units_per_unit'], 1);
      expect(row['sub_unit_id'], isNull);
      expect(row['allow_sub_unit_sale'], 0);
    });
  });
}
